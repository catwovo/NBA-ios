import Foundation
import os

enum ESPNServiceError: LocalizedError {
    case invalidURL
    case httpStatus(Int)
    case emptyData

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            "API 地址无效，请检查设置中的服务器地址。"
        case .httpStatus(let code):
            "服务器返回异常状态码：HTTP \(code)"
        case .emptyData:
            "未获取到比赛数据。"
        }
    }
}

struct ESPNService: Sendable {
    let baseURLString: String
    let proxyToken: String?

    private static let logger = Logger(subsystem: "com.tin.nba.courtglass", category: "ESPNService")
    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 20
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    // MARK: - Cache Keys

    static func localDayKey(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = "yyyyMMdd"
        return "scoreboard_\(formatter.string(from: date))"
    }

    // MARK: - Cache Readers

    func cachedScoreboard(for date: Date) async -> [NBAGame]? {
        await NBACacheStore.shared.load([NBAGame].self, key: Self.localDayKey(for: date))
    }

    func cachedGameSummary(gameID: String) async -> GameSummary? {
        await NBACacheStore.shared.load(GameSummary.self, key: "summary_\(gameID)")
    }

    func cachedStandings() async -> [ConferenceStandings]? {
        await NBACacheStore.shared.load([ConferenceStandings].self, key: "standings")
    }

    func cachedTeams() async -> [NBATeam]? {
        await NBACacheStore.shared.load([NBATeam].self, key: "teams")
    }

    func cachedTeamRoster(teamID: String) async -> [NBAPlayer]? {
        await NBACacheStore.shared.load([NBAPlayer].self, key: "roster_\(teamID)")
    }

    // MARK: - Public Endpoints

    func fetchScoreboard(for date: Date) async throws -> [NBAGame] {
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: date)
        let prevDay = cal.date(byAdding: .day, value: -1, to: dayStart) ?? dayStart

        let etFormatter = DateFormatter()
        etFormatter.calendar = Calendar(identifier: .gregorian)
        etFormatter.timeZone = TimeZone(identifier: "America/New_York") ?? .current
        etFormatter.dateFormat = "yyyyMMdd"

        // 本地日期（如北京时间）的 NBA 赛程通常横跨美东前一天与当天，并发拉取后按本地日历精准过滤
        let prevStr = etFormatter.string(from: prevDay)
        let currStr = etFormatter.string(from: dayStart)

        let combined: [NBAGame]
        if prevStr == currStr {
            combined = try await fetchScoreboardRaw(dateString: currStr)
        } else {
            async let prevGames = fetchScoreboardRaw(dateString: prevStr)
            async let currGames = fetchScoreboardRaw(dateString: currStr)
            let (p, c) = try await (prevGames, currGames)
            var seen = Set<String>()
            var merged: [NBAGame] = []
            for g in p + c where seen.insert(g.id).inserted {
                merged.append(g)
            }
            combined = merged
        }

        let filtered = combined.filter { game in
            guard let start = game.startDate else { return true }
            return cal.isDate(start, inSameDayAs: dayStart)
        }
        .sorted { ($0.startDate ?? .distantFuture) < ($1.startDate ?? .distantFuture) }

        await NBACacheStore.shared.save(filtered, key: Self.localDayKey(for: date))
        return filtered
    }

    private func fetchScoreboardRaw(dateString: String) async throws -> [NBAGame] {
        let dto: ScoreboardDTO = try await request(
            path: "/scoreboard",
            queryItems: [URLQueryItem(name: "dates", value: dateString)]
        )
        return (dto.events ?? []).compactMap(Self.mapEventToGame)
    }

    func fetchGameSummary(gameID: String, fallbackGame: NBAGame) async throws -> GameSummary {
        let dto: SummaryDTO = try await request(
            path: "/summary",
            queryItems: [URLQueryItem(name: "event", value: gameID)]
        )

        let updatedGame = Self.mapSummaryHeaderToGame(dto.header, fallback: fallbackGame)
        let teamStats = Self.mapTeamStats(dto.boxscore?.teams ?? [], homeID: updatedGame.homeTeam.id)
        let (awayPlayers, homePlayers) = Self.mapPlayers(
            dto.boxscore?.players ?? [],
            awayID: updatedGame.awayTeam.id,
            homeID: updatedGame.homeTeam.id
        )

        let summary = GameSummary(
            game: updatedGame,
            teamStats: teamStats,
            awayPlayers: awayPlayers,
            homePlayers: homePlayers
        )
        await NBACacheStore.shared.save(summary, key: "summary_\(gameID)")
        return summary
    }

    func fetchStandings() async throws -> [ConferenceStandings] {
        let dto: StandingsDTO = try await request(path: "/standings")
        let children = dto.children ?? []

        let result = children.map { conf in
            let isEast = (conf.name ?? "").localizedCaseInsensitiveContains("east")
            let rawEntries = conf.standings?.entries ?? []

            let mapped: [StandingEntry] = rawEntries.enumerated().map { idx, item in
                let stats = item.stats ?? []
                func statValue(_ names: [String]) -> String {
                    for name in names {
                        if let found = stats.first(where: { $0.name == name || $0.abbreviation == name }) {
                            if let display = found.displayValue, !display.isEmpty {
                                return display
                            }
                            if let num = found.value {
                                return String(Int(num.rounded()))
                            }
                        }
                    }
                    return "-"
                }

                let wins = Int(Double(statValue(["wins", "W"])) ?? 0)
                let losses = Int(Double(statValue(["losses", "L"])) ?? 0)
                let rankNum = Int(Double(statValue(["playoffSeed", "rank"])) ?? Double(idx + 1))

                return StandingEntry(
                    id: item.team?.id ?? "\(idx)",
                    rank: rankNum,
                    teamID: item.team?.id ?? "",
                    abbreviation: item.team?.abbreviation ?? "NBA",
                    displayName: item.team?.displayName ?? item.team?.shortDisplayName ?? "Team",
                    logoURL: URL(string: item.team?.logos?.first?.href ?? ""),
                    wins: wins,
                    losses: losses,
                    winPercent: statValue(["winPercent", "PCT"]),
                    gamesBehind: statValue(["gamesBehind", "GB"]),
                    streak: statValue(["streak", "STRK"]),
                    lastTen: statValue(["Last Ten Games", "L10"])
                )
            }
            .sorted { lhs, rhs in
                if lhs.rank != rhs.rank { return lhs.rank < rhs.rank }
                return lhs.wins > rhs.wins
            }

            return ConferenceStandings(
                id: conf.id ?? (isEast ? "east" : "west"),
                isEastern: isEast,
                entries: mapped
            )
        }
        .sorted { $0.isEastern && !$1.isEastern }

        await NBACacheStore.shared.save(result, key: "standings")
        return result
    }

    func fetchTeams() async throws -> [NBATeam] {
        let dto: TeamsListDTO = try await request(path: "/teams")
        let rawTeams = dto.sports?.first?.leagues?.first?.teams ?? []
        let teams = rawTeams.compactMap { wrapper -> NBATeam? in
            guard let t = wrapper.team, let id = t.id else { return nil }
            return NBATeam(
                id: id,
                abbreviation: t.abbreviation ?? "",
                displayName: t.displayName ?? t.shortDisplayName ?? "",
                location: t.location ?? "",
                logoURL: URL(string: t.logos?.first?.href ?? ""),
                colorHex: t.color ?? "F1732E"
            )
        }
        .sorted { $0.abbreviation < $1.abbreviation }

        await NBACacheStore.shared.save(teams, key: "teams")
        return teams
    }

    func fetchTeamRoster(teamID: String) async throws -> [NBAPlayer] {
        let dto: RosterDTO = try await request(path: "/teams/\(teamID)/roster")
        let athletes = dto.athletes ?? []
        let players = athletes.compactMap { a -> NBAPlayer? in
            guard let id = a.id, let name = a.fullName else { return nil }
            return NBAPlayer(
                id: id,
                fullName: name,
                jersey: a.jersey ?? "-",
                position: a.position?.abbreviation ?? "-",
                displayHeight: a.displayHeight ?? "-",
                displayWeight: a.displayWeight ?? "-",
                age: a.age,
                headshotURL: URL(string: a.headshot?.href ?? "")
            )
        }
        await NBACacheStore.shared.save(players, key: "roster_\(teamID)")
        return players
    }

    func checkHealth() async throws -> Bool {
        let games = try await fetchScoreboard(for: Date())
        return games.count >= 0
    }

    // MARK: - Core HTTP

    private func request<T: Decodable>(
        path: String,
        queryItems: [URLQueryItem] = []
    ) async throws -> T {
        var cleanedBase = baseURLString.hasSuffix("/") ? String(baseURLString.dropLast()) : baseURLString
        if path == "/standings", cleanedBase.contains("/apis/site/v2/") {
            cleanedBase = cleanedBase.replacingOccurrences(of: "/apis/site/v2/", with: "/apis/v2/")
        }
        guard var components = URLComponents(string: cleanedBase + path) else {
            throw ESPNServiceError.invalidURL
        }
        if !queryItems.isEmpty {
            components.queryItems = queryItems
        }
        guard let url = components.url else {
            throw ESPNServiceError.invalidURL
        }

        var req = URLRequest(url: url, timeoutInterval: 15)
        req.httpMethod = "GET"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue(
            "Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X) AppleWebKit/605.1.15",
            forHTTPHeaderField: "User-Agent"
        )
        if let proxyToken, !proxyToken.isEmpty {
            req.setValue(proxyToken, forHTTPHeaderField: "X-Proxy-Token")
        }

        let (data, response) = try await Self.session.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            Self.logger.error("HTTP \(http.statusCode) for \(url.absoluteString, privacy: .public)")
            throw ESPNServiceError.httpStatus(http.statusCode)
        }

        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            Self.logger.error("Decode failed: \(error.localizedDescription, privacy: .public)")
            throw error
        }
    }

    // MARK: - Mapping Helpers

    private static func parseISODate(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: raw) { return d }
        iso.formatOptions = [.withInternetDateTime]
        return iso.date(from: raw)
    }

    private static func mapStatus(_ state: String?) -> GameStatusKind {
        switch state?.lowercased() {
        case "in": .live
        case "post": .final
        default: .scheduled
        }
    }

    private static func mapEventToGame(_ event: EventDTO) -> NBAGame? {
        guard let id = event.id, let comp = event.competitions?.first else { return nil }
        let competitors = comp.competitors ?? []
        guard
            let homeDTO = competitors.first(where: { $0.homeAway == "home" }) ?? competitors.first,
            let awayDTO = competitors.first(where: { $0.homeAway == "away" }) ?? competitors.last
        else { return nil }

        return NBAGame(
            id: id,
            startDate: parseISODate(comp.date ?? event.date),
            statusKind: mapStatus(comp.status?.type?.state ?? event.status?.type?.state),
            statusDetail: comp.status?.type?.shortDetail ?? event.status?.type?.shortDetail ?? "",
            period: comp.status?.period ?? event.status?.period ?? 0,
            displayClock: comp.status?.displayClock ?? event.status?.displayClock ?? "",
            homeTeam: mapTeamSide(homeDTO),
            awayTeam: mapTeamSide(awayDTO),
            venue: comp.venue?.fullName ?? ""
        )
    }

    private static func mapSummaryHeaderToGame(_ header: SummaryHeaderDTO?, fallback: NBAGame) -> NBAGame {
        guard let comp = header?.competitions?.first else { return fallback }
        let competitors = comp.competitors ?? []
        guard
            let homeDTO = competitors.first(where: { $0.homeAway == "home" }),
            let awayDTO = competitors.first(where: { $0.homeAway == "away" })
        else { return fallback }

        return NBAGame(
            id: fallback.id,
            startDate: parseISODate(comp.date) ?? fallback.startDate,
            statusKind: mapStatus(comp.status?.type?.state),
            statusDetail: comp.status?.type?.shortDetail ?? fallback.statusDetail,
            period: comp.status?.period ?? fallback.period,
            displayClock: comp.status?.displayClock ?? fallback.displayClock,
            homeTeam: mapTeamSide(homeDTO),
            awayTeam: mapTeamSide(awayDTO),
            venue: fallback.venue
        )
    }

    private static func mapTeamSide(_ dto: CompetitorDTO) -> GameTeamSide {
        let logoString = dto.team?.logo ?? dto.team?.logos?.first?.href ?? ""
        let record = dto.records?.first(where: { $0.type == "total" })?.summary
            ?? dto.records?.first?.summary
            ?? ""
        let lines = (dto.linescores ?? []).map { item in
            if let d = item.displayValue, !d.isEmpty { return d }
            if let v = item.value { return String(Int(v.rounded())) }
            return "-"
        }
        return GameTeamSide(
            id: dto.team?.id ?? dto.id ?? "",
            abbreviation: dto.team?.abbreviation ?? "NBA",
            displayName: dto.team?.shortDisplayName ?? dto.team?.displayName ?? "Team",
            logoURL: URL(string: logoString),
            score: dto.score ?? "-",
            record: record,
            isWinner: dto.winner ?? false,
            lineScores: lines
        )
    }

    private static func mapTeamStats(_ teams: [BoxscoreTeamDTO], homeID: String) -> [TeamStatComparison] {
        guard teams.count >= 2 else { return [] }
        let home = teams.first(where: { $0.team?.id == homeID }) ?? teams[1]
        let away = teams.first(where: { $0.team?.id != home.team?.id }) ?? teams[0]

        let definitions: [(key: String, zh: String, en: String)] = [
            ("fieldGoalPct", "投篮命中率", "FG%"),
            ("threePointFieldGoalPct", "三分命中率", "3P%"),
            ("freeThrowPct", "罚球命中率", "FT%"),
            ("totalRebounds", "总篮板", "Rebounds"),
            ("assists", "助攻", "Assists"),
            ("steals", "抢断", "Steals"),
            ("blocks", "盖帽", "Blocks"),
            ("turnovers", "失误", "Turnovers"),
        ]

        return definitions.compactMap { def in
            let awayVal = away.statistics?.first(where: { $0.name == def.key })?.displayValue
            let homeVal = home.statistics?.first(where: { $0.name == def.key })?.displayValue
            guard awayVal != nil || homeVal != nil else { return nil }
            return TeamStatComparison(
                id: def.key,
                zhLabel: def.zh,
                enLabel: def.en,
                awayValue: awayVal ?? "-",
                homeValue: homeVal ?? "-"
            )
        }
    }

    private static func mapPlayers(
        _ groups: [BoxscorePlayerGroupDTO],
        awayID: String,
        homeID: String
    ) -> ([PlayerBoxScore], [PlayerBoxScore]) {
        func extract(for teamID: String) -> [PlayerBoxScore] {
            guard let group = groups.first(where: { $0.team?.id == teamID }),
                  let statBlock = group.statistics?.first
            else { return [] }

            let keys = statBlock.keys ?? []
            let athletes = statBlock.athletes ?? []

            func value(in stats: [String], keys targetKeys: [String]) -> String {
                for tk in targetKeys {
                    if let idx = keys.firstIndex(where: { $0.caseInsensitiveCompare(tk) == .orderedSame }),
                       idx < stats.count {
                        return stats[idx]
                    }
                }
                return "-"
            }

            return athletes.compactMap { row in
                guard let a = row.athlete, let id = a.id else { return nil }
                let stats = row.stats ?? []
                return PlayerBoxScore(
                    id: id,
                    name: a.displayName ?? "Player",
                    shortName: a.shortName ?? a.displayName ?? "Player",
                    jersey: a.jersey ?? "",
                    position: a.position?.abbreviation ?? "",
                    headshotURL: URL(string: a.headshot?.href ?? ""),
                    isStarter: row.starter ?? false,
                    didNotPlay: row.didNotPlay ?? stats.isEmpty,
                    minutes: value(in: stats, keys: ["MIN"]),
                    points: value(in: stats, keys: ["PTS"]),
                    rebounds: value(in: stats, keys: ["REB"]),
                    assists: value(in: stats, keys: ["AST"]),
                    steals: value(in: stats, keys: ["STL"]),
                    blocks: value(in: stats, keys: ["BLK"]),
                    fg: value(in: stats, keys: ["FG"]),
                    threePt: value(in: stats, keys: ["3PT"]),
                    ft: value(in: stats, keys: ["FT"]),
                    plusMinus: value(in: stats, keys: ["+/-"])
                )
            }
        }

        return (extract(for: awayID), extract(for: homeID))
    }
}

// MARK: - Tolerant ESPN JSON DTOs

private struct ScoreboardDTO: Decodable {
    let events: [EventDTO]?
}

private struct EventDTO: Decodable {
    let id: String?
    let date: String?
    let status: StatusDTO?
    let competitions: [CompetitionDTO]?
}

private struct CompetitionDTO: Decodable {
    let date: String?
    let status: StatusDTO?
    let competitors: [CompetitorDTO]?
    let venue: VenueDTO?
}

private struct VenueDTO: Decodable {
    let fullName: String?
}

private struct StatusDTO: Decodable {
    let displayClock: String?
    let period: Int?
    let type: StatusTypeDTO?
}

private struct StatusTypeDTO: Decodable {
    let state: String?
    let shortDetail: String?
}

private struct CompetitorDTO: Decodable {
    let id: String?
    let homeAway: String?
    let score: String?
    let winner: Bool?
    let team: TeamBriefDTO?
    let records: [RecordDTO]?
    let linescores: [LineScoreDTO]?
}

private struct TeamBriefDTO: Decodable {
    let id: String?
    let abbreviation: String?
    let displayName: String?
    let shortDisplayName: String?
    let location: String?
    let color: String?
    let logo: String?
    let logos: [HrefDTO]?
}

private struct HrefDTO: Decodable {
    let href: String?
}

private struct RecordDTO: Decodable {
    let type: String?
    let summary: String?
}

private struct LineScoreDTO: Decodable {
    let value: Double?
    let displayValue: String?
}

private struct SummaryDTO: Decodable {
    let header: SummaryHeaderDTO?
    let boxscore: BoxscoreDTO?
}

private struct SummaryHeaderDTO: Decodable {
    let competitions: [CompetitionDTO]?
}

private struct BoxscoreDTO: Decodable {
    let teams: [BoxscoreTeamDTO]?
    let players: [BoxscorePlayerGroupDTO]?
}

private struct BoxscoreTeamDTO: Decodable {
    let team: TeamBriefDTO?
    let statistics: [NamedStatDTO]?
}

private struct NamedStatDTO: Decodable {
    let name: String?
    let displayValue: String?
}

private struct BoxscorePlayerGroupDTO: Decodable {
    let team: TeamBriefDTO?
    let statistics: [PlayerStatBlockDTO]?
}

private struct PlayerStatBlockDTO: Decodable {
    let keys: [String]?
    let athletes: [PlayerStatRowDTO]?
}

private struct PlayerStatRowDTO: Decodable {
    let starter: Bool?
    let didNotPlay: Bool?
    let athlete: AthleteDTO?
    let stats: [String]?
}

private struct AthleteDTO: Decodable {
    let id: String?
    let displayName: String?
    let shortName: String?
    let fullName: String?
    let jersey: String?
    let displayHeight: String?
    let displayWeight: String?
    let age: Int?
    let position: PositionDTO?
    let headshot: HrefDTO?
}

private struct PositionDTO: Decodable {
    let abbreviation: String?
}

private struct StandingsDTO: Decodable {
    let children: [ConferenceDTO]?
}

private struct ConferenceDTO: Decodable {
    let id: String?
    let name: String?
    let standings: StandingsEntriesDTO?
}

private struct StandingsEntriesDTO: Decodable {
    let entries: [StandingEntryDTO]?
}

private struct StandingEntryDTO: Decodable {
    let team: TeamBriefDTO?
    let stats: [StandingStatDTO]?
}

private struct StandingStatDTO: Decodable {
    let name: String?
    let abbreviation: String?
    let value: Double?
    let displayValue: String?
}

private struct TeamsListDTO: Decodable {
    let sports: [SportDTO]?
}

private struct SportDTO: Decodable {
    let leagues: [LeagueDTO]?
}

private struct LeagueDTO: Decodable {
    let teams: [TeamWrapperDTO]?
}

private struct TeamWrapperDTO: Decodable {
    let team: TeamBriefDTO?
}

private struct RosterDTO: Decodable {
    let athletes: [AthleteDTO]?
}
