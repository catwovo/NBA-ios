import Foundation

enum LoadState<Value: Sendable>: Sendable {
    case idle
    case loading
    case loaded(Value)
    case failed(String)
}

enum GameStatusKind: String, Codable, Sendable, Hashable {
    case scheduled
    case live
    case final
}

struct GameTeamSide: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let abbreviation: String
    let displayName: String
    let logoURL: URL?
    let score: String
    let record: String
    let isWinner: Bool
    let lineScores: [String]
}

struct NBAGame: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let startDate: Date?
    let statusKind: GameStatusKind
    let statusDetail: String
    let period: Int
    let displayClock: String
    let homeTeam: GameTeamSide
    let awayTeam: GameTeamSide
    let venue: String

    var isLive: Bool { statusKind == .live }

    func localizedStatus(language: AppLanguage) -> String {
        switch statusKind {
        case .live:
            if period > 0 {
                let q = period <= 4 ? "Q\(period)" : "OT\(period - 4)"
                return displayClock.isEmpty ? q : "\(q) \(displayClock)"
            }
            return language == .zh ? "进行中" : (statusDetail.isEmpty ? "Live" : statusDetail)
        case .final:
            if period > 4 {
                let ot = period - 4
                return language == .zh ? "已结束 (\(ot)OT)" : "Final/\(ot)OT"
            }
            return language == .zh ? "已结束" : "Final"
        case .scheduled:
            guard let startDate else {
                return statusDetail
            }
            let formatter = DateFormatter()
            formatter.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
            formatter.dateFormat = "HH:mm"
            return formatter.string(from: startDate)
        }
    }
}

struct TeamStatComparison: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let zhLabel: String
    let enLabel: String
    let awayValue: String
    let homeValue: String

    func label(for language: AppLanguage) -> String {
        language == .zh ? zhLabel : enLabel
    }
}

struct PlayerBoxScore: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let name: String
    let shortName: String
    let jersey: String
    let position: String
    let headshotURL: URL?
    let isStarter: Bool
    let didNotPlay: Bool
    let minutes: String
    let points: String
    let rebounds: String
    let assists: String
    let steals: String
    let blocks: String
    let fg: String
    let threePt: String
    let ft: String
    let plusMinus: String
}

struct GameSummary: Codable, Sendable {
    let game: NBAGame
    let teamStats: [TeamStatComparison]
    let awayPlayers: [PlayerBoxScore]
    let homePlayers: [PlayerBoxScore]
}

struct StandingEntry: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let rank: Int
    let teamID: String
    let abbreviation: String
    let displayName: String
    let logoURL: URL?
    let wins: Int
    let losses: Int
    let winPercent: String
    let gamesBehind: String
    let streak: String
    let lastTen: String
}

struct ConferenceStandings: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let isEastern: Bool
    let entries: [StandingEntry]

    func title(for language: AppLanguage) -> String {
        if isEastern {
            return language == .zh ? "东部联盟" : "Eastern Conference"
        }
        return language == .zh ? "西部联盟" : "Western Conference"
    }
}

struct NBATeam: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let abbreviation: String
    let displayName: String
    let location: String
    let logoURL: URL?
    let colorHex: String
}

struct NBAPlayer: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let fullName: String
    let jersey: String
    let position: String
    let displayHeight: String
    let displayWeight: String
    let age: Int?
    let headshotURL: URL?
}
