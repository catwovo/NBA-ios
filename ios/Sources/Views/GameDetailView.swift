import SwiftUI

struct GameDetailView: View {
    @Environment(AppSettings.self) private var settings
    let initialGame: NBAGame

    private enum DetailSegment: Int, CaseIterable, Identifiable {
        case away = 0
        case home = 1
        case teamStats = 2
        var id: Int { rawValue }
    }

    @State private var selectedSegment: DetailSegment = .away
    @State private var state: LoadState<GameSummary> = .idle

    private var activeGame: NBAGame {
        if case .loaded(let summary) = state {
            return summary.game
        }
        return initialGame
    }

    var body: some View {
        ZStack {
            CourtBackdrop()

            ScrollView {
                VStack(spacing: 16) {
                    scoreHeaderCard
                    segmentPicker
                    detailBody
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .refreshable {
                await loadSummary(silent: true)
            }
        }
        .navigationTitle(settings.t("比赛详情", "Game Detail"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: initialGame.id) {
            await loadSummary(silent: false)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(20))
                if activeGame.isLive {
                    await loadSummary(silent: true)
                }
            }
        }
    }

    private var scoreHeaderCard: some View {
        VStack(spacing: 14) {
            Text(activeGame.localizedStatus(language: settings.language))
                .font(.caption.weight(.semibold))
                .foregroundStyle(activeGame.isLive ? .red : .secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .liquidGlassPill(tint: activeGame.isLive ? .red.opacity(0.22) : nil, interactive: false)

            HStack(alignment: .center) {
                sideColumn(activeGame.awayTeam, label: settings.t("客队", "AWAY"))
                Spacer()
                HStack(spacing: 12) {
                    Text(activeGame.statusKind == .scheduled ? "-" : activeGame.awayTeam.score)
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text(":")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(activeGame.statusKind == .scheduled ? "-" : activeGame.homeTeam.score)
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }
                Spacer()
                sideColumn(activeGame.homeTeam, label: settings.t("主队", "HOME"))
            }

            if !activeGame.awayTeam.lineScores.isEmpty || !activeGame.homeTeam.lineScores.isEmpty {
                quarterScoresGrid
            }
        }
        .padding(18)
        .liquidGlassCard(cornerRadius: 26)
    }

    private func sideColumn(_ side: GameTeamSide, label: String) -> some View {
        VStack(spacing: 6) {
            TeamLogoView(url: side.logoURL, abbreviation: side.abbreviation, size: 46)
            Text(settings.teamDisplayName(abbreviation: side.abbreviation, fallbackEnglish: side.displayName))
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            Text(side.record.isEmpty ? label : side.record)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(width: 90)
    }

    private var quarterScoresGrid: some View {
        let count = max(activeGame.awayTeam.lineScores.count, activeGame.homeTeam.lineScores.count)
        return VStack(spacing: 6) {
            Divider().opacity(0.35)
            HStack {
                Text(settings.t("球队", "TEAM"))
                    .frame(width: 56, alignment: .leading)
                ForEach(0..<count, id: \.self) { idx in
                    Text(idx < 4 ? "Q\(idx + 1)" : "OT\(idx - 3)")
                        .frame(maxWidth: .infinity)
                }
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)

            quarterRow(side: activeGame.awayTeam, count: count)
            quarterRow(side: activeGame.homeTeam, count: count)
        }
    }

    private func quarterRow(side: GameTeamSide, count: Int) -> some View {
        HStack {
            Text(side.abbreviation)
                .font(.caption.weight(.semibold))
                .frame(width: 56, alignment: .leading)
            ForEach(0..<count, id: \.self) { idx in
                let val = idx < side.lineScores.count ? side.lineScores[idx] : "-"
                Text(val)
                    .font(.caption.monospacedDigit())
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var segmentPicker: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                segmentButton(
                    .away,
                    title: settings.teamDisplayName(
                        abbreviation: activeGame.awayTeam.abbreviation,
                        fallbackEnglish: activeGame.awayTeam.abbreviation
                    )
                )
                segmentButton(
                    .home,
                    title: settings.teamDisplayName(
                        abbreviation: activeGame.homeTeam.abbreviation,
                        fallbackEnglish: activeGame.homeTeam.abbreviation
                    )
                )
                segmentButton(.teamStats, title: settings.t("球队统计", "Team Stats"))
            }
        }
    }

    private func segmentButton(_ segment: DetailSegment, title: String) -> some View {
        let isSelected = selectedSegment == segment
        return Button {
            withAnimation(.snappy) {
                selectedSegment = segment
            }
        } label: {
            Text(title)
                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? .primary : .secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
        }
        .liquidGlassPill(tint: isSelected ? .orange.opacity(0.28) : nil)
    }

    @ViewBuilder
    private var detailBody: some View {
        switch state {
        case .idle, .loading:
            ProgressView(settings.t("正在加载技术统计...", "Loading box score..."))
                .padding(.top, 40)

        case .failed(let msg):
            VStack(spacing: 12) {
                Text(msg)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button(settings.t("重试", "Retry")) {
                    Task { await loadSummary(silent: false) }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .liquidGlassPill(tint: .orange.opacity(0.25))
            }
            .padding(20)
            .frame(maxWidth: .infinity)
            .liquidGlassCard()

        case .loaded(let summary):
            switch selectedSegment {
            case .away:
                BoxScoreTableView(players: summary.awayPlayers)
            case .home:
                BoxScoreTableView(players: summary.homePlayers)
            case .teamStats:
                TeamStatsComparisonCard(
                    stats: summary.teamStats,
                    awayName: settings.teamDisplayName(
                        abbreviation: summary.game.awayTeam.abbreviation,
                        fallbackEnglish: summary.game.awayTeam.abbreviation
                    ),
                    homeName: settings.teamDisplayName(
                        abbreviation: summary.game.homeTeam.abbreviation,
                        fallbackEnglish: summary.game.homeTeam.abbreviation
                    )
                )
            }
        }
    }

    private func loadSummary(silent: Bool) async {
        let service = settings.activeService
        var hasCached = false
        if !silent, let cached = await service.cachedGameSummary(gameID: initialGame.id) {
            state = .loaded(cached)
            hasCached = true
        } else if !silent {
            state = .loading
        }

        do {
            let summary = try await service.fetchGameSummary(
                gameID: initialGame.id,
                fallbackGame: initialGame
            )
            state = .loaded(summary)
        } catch is CancellationError {
            return
        } catch {
            if !silent && !hasCached { state = .failed(error.localizedDescription) }
        }
    }
}

private struct BoxScoreTableView: View {
    @Environment(AppSettings.self) private var settings
    let players: [PlayerBoxScore]

    var body: some View {
        if players.isEmpty {
            Text(settings.t("比赛尚未开始或暂无球员统计", "Player box score is not available yet"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(24)
                .frame(maxWidth: .infinity)
                .liquidGlassCard()
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 8) {
                    headerRow
                    Divider().opacity(0.35)
                    ForEach(players) { player in
                        playerRow(player)
                        Divider().opacity(0.18)
                    }
                }
                .padding(14)
            }
            .liquidGlassCard(cornerRadius: 22)
        }
    }

    private var headerRow: some View {
        HStack(spacing: 10) {
            Text(settings.t("球员", "PLAYER"))
                .frame(width: 132, alignment: .leading)
            statCell(settings.t("时间", "MIN"), width: 38)
            statCell(settings.t("得分", "PTS"), width: 38)
            statCell(settings.t("篮板", "REB"), width: 38)
            statCell(settings.t("助攻", "AST"), width: 38)
            statCell(settings.t("投篮", "FG"), width: 52)
            statCell(settings.t("三分", "3PT"), width: 48)
            statCell(settings.t("抢断", "STL"), width: 36)
            statCell(settings.t("盖帽", "BLK"), width: 36)
            statCell("+/-", width: 40)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondary)
    }

    private func playerRow(_ p: PlayerBoxScore) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Text(p.isStarter ? "★" : " ")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .frame(width: 10)
                VStack(alignment: .leading, spacing: 1) {
                    Text(p.shortName)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Text([p.jersey.isEmpty ? nil : "#\(p.jersey)", p.position.isEmpty ? nil : p.position]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 132, alignment: .leading)

            if p.didNotPlay {
                Text(settings.t("未出场 (DNP)", "DNP"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                statCell(p.minutes, width: 38)
                statCell(p.points, width: 38, bold: true)
                statCell(p.rebounds, width: 38)
                statCell(p.assists, width: 38)
                statCell(p.fg, width: 52)
                statCell(p.threePt, width: 48)
                statCell(p.steals, width: 36)
                statCell(p.blocks, width: 36)
                statCell(p.plusMinus, width: 40)
            }
        }
        .font(.caption.monospacedDigit())
    }

    private func statCell(_ text: String, width: CGFloat, bold: Bool = false) -> some View {
        Text(text)
            .fontWeight(bold ? .bold : .regular)
            .frame(width: width, alignment: .trailing)
    }
}

private struct TeamStatsComparisonCard: View {
    @Environment(AppSettings.self) private var settings
    let stats: [TeamStatComparison]
    let awayName: String
    let homeName: String

    var body: some View {
        if stats.isEmpty {
            Text(settings.t("暂无球队技术统计", "Team statistics unavailable"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(24)
                .frame(maxWidth: .infinity)
                .liquidGlassCard()
        } else {
            VStack(spacing: 12) {
                HStack {
                    Text(awayName).font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(homeName).font(.subheadline.weight(.semibold))
                }
                Divider().opacity(0.35)

                ForEach(stats) { stat in
                    HStack {
                        Text(stat.awayValue)
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .frame(width: 64, alignment: .leading)
                        Spacer()
                        Text(stat.label(for: settings.language))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(stat.homeValue)
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .frame(width: 64, alignment: .trailing)
                    }
                    Divider().opacity(0.18)
                }
            }
            .padding(16)
            .liquidGlassCard(cornerRadius: 22)
        }
    }
}
