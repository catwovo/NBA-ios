import SwiftUI

struct ScoreboardView: View {
    @Environment(AppSettings.self) private var settings

    @State private var selectedDate = Date()
    @State private var showDatePicker = false
    @State private var isScrolled = false
    @State private var state: LoadState<[NBAGame]> = .idle

    private var favoriteTodayGames: [NBAGame] {
        guard case .loaded(let games) = state else { return [] }
        return sortGamesWithFavorites(games).filter {
            settings.isFavorite(teamID: $0.homeTeam.id) || settings.isFavorite(teamID: $0.awayTeam.id)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                CourtBackdrop()

                ScrollView {
                    contentSection
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 16)
                }
                .onScrollGeometryChange(for: Bool.self) { geo in
                    geo.contentOffset.y > 36
                } action: { _, newValue in
                    if isScrolled != newValue {
                        withAnimation(.snappy(duration: 0.25)) {
                            isScrolled = newValue
                        }
                    }
                }
                .safeAreaInset(edge: .top, spacing: 0) {
                    pinnedTopHeader
                }
                .refreshable {
                    await loadGames(silent: true)
                }
            }
            .navigationTitle(settings.t("NBA 赛程", "NBA Games"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        selectedDate = Date()
                    } label: {
                        Text(settings.t("今天", "Today"))
                            .font(.subheadline.weight(.semibold))
                    }
                }
            }
            .sheet(isPresented: $showDatePicker) {
                NavigationStack {
                    DatePicker(
                        settings.t("选择比赛日期", "Select Date"),
                        selection: $selectedDate,
                        displayedComponents: .date
                    )
                    .datePickerStyle(.graphical)
                    .padding()
                    .navigationTitle(settings.t("选择日期", "Pick Date"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(settings.t("完成", "Done")) {
                                showDatePicker = false
                            }
                        }
                    }
                }
                .presentationDetents([.medium])
            }
            .task(id: taskTriggerID) {
                await loadGames(silent: false)
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(25))
                    if case .loaded(let games) = state, games.contains(where: \.isLive) {
                        await loadGames(silent: true)
                    }
                }
            }
        }
    }

    private var taskTriggerID: String {
        let day = Calendar.current.startOfDay(for: selectedDate).timeIntervalSince1970
        return "\(day)-\(settings.effectiveBaseURLString)-\(settings.useCloudflareProxy)"
    }

    private var pinnedTopHeader: some View {
        VStack(spacing: 8) {
            dateBar

            if isScrolled, !favoriteTodayGames.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    GlassEffectContainer(spacing: 8) {
                        HStack(spacing: 8) {
                            ForEach(favoriteTodayGames) { game in
                                NavigationLink {
                                    GameDetailView(initialGame: game)
                                } label: {
                                    CompactFavoriteGamePill(game: game)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 10)
    }

    private var dateBar: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 10) {
                Button {
                    shiftDate(by: -1)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 40, height: 40)
                }
                .liquidGlassPill()

                Button {
                    showDatePicker = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "calendar")
                            .font(.subheadline)
                        Text(formattedDateTitle)
                            .font(.subheadline.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                }
                .liquidGlassPill()

                Button {
                    shiftDate(by: 1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 40, height: 40)
                }
                .liquidGlassPill()
            }
        }
    }

    @ViewBuilder
    private var contentSection: some View {
        switch state {
        case .idle, .loading:
            ProgressView(settings.t("正在加载赛程...", "Loading games..."))
                .padding(.top, 80)

        case .failed(let message):
            VStack(spacing: 14) {
                Image(systemName: "wifi.exclamationmark")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text(message)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Button(settings.t("重试", "Retry")) {
                    Task { await loadGames(silent: false) }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .liquidGlassPill(tint: .orange.opacity(0.25))
            }
            .padding(24)
            .frame(maxWidth: .infinity)
            .liquidGlassCard()
            .padding(.top, 24)

        case .loaded(let games):
            let sorted = sortGamesWithFavorites(games)
            if sorted.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "calendar.badge.exclamationmark")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text(settings.t("当天暂无 NBA 比赛", "No NBA games scheduled"))
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
                .padding(32)
                .frame(maxWidth: .infinity)
                .liquidGlassCard()
                .padding(.top, 24)
            } else {
                LazyVStack(spacing: 14) {
                    ForEach(sorted) { game in
                        NavigationLink {
                            GameDetailView(initialGame: game)
                        } label: {
                            GameCardView(game: game)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var formattedDateTitle: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: settings.language == .zh ? "zh_CN" : "en_US")
        formatter.dateFormat = settings.language == .zh ? "M月d日 EEEE" : "EEE, MMM d"
        return formatter.string(from: selectedDate)
    }

    private func shiftDate(by days: Int) {
        if let next = Calendar.current.date(byAdding: .day, value: days, to: selectedDate) {
            withAnimation(.snappy) {
                selectedDate = next
            }
        }
    }

    private func sortGamesWithFavorites(_ games: [NBAGame]) -> [NBAGame] {
        games.sorted { lhs, rhs in
            let lhsFav = settings.isFavorite(teamID: lhs.homeTeam.id) || settings.isFavorite(teamID: lhs.awayTeam.id)
            let rhsFav = settings.isFavorite(teamID: rhs.homeTeam.id) || settings.isFavorite(teamID: rhs.awayTeam.id)
            if lhsFav != rhsFav { return lhsFav }
            if lhs.isLive != rhs.isLive { return lhs.isLive }
            return (lhs.startDate ?? .distantFuture) < (rhs.startDate ?? .distantFuture)
        }
    }

    private func loadGames(silent: Bool) async {
        let service = settings.activeService
        var hasCached = false
        if !silent, let cached = await service.cachedScoreboard(for: selectedDate) {
            state = .loaded(cached)
            hasCached = true
        } else if !silent {
            state = .loading
        }

        do {
            let games = try await service.fetchScoreboard(for: selectedDate)
            state = .loaded(games)
        } catch is CancellationError {
            return
        } catch {
            if !silent && !hasCached {
                state = .failed(error.localizedDescription)
            }
        }
    }
}

private struct GameCardView: View {
    @Environment(AppSettings.self) private var settings
    let game: NBAGame

    var body: some View {
        let hasFav = settings.isFavorite(teamID: game.homeTeam.id)
            || settings.isFavorite(teamID: game.awayTeam.id)

        VStack(spacing: 14) {
            HStack {
                HStack(spacing: 6) {
                    if game.isLive {
                        Circle()
                            .fill(.red)
                            .frame(width: 7, height: 7)
                    }
                    Text(game.localizedStatus(language: settings.language))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(game.isLive ? .red : .secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .liquidGlassPill(tint: game.isLive ? .red.opacity(0.22) : nil, interactive: false)

                Spacer()

                if hasFav {
                    Image(systemName: "star.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                if !game.venue.isEmpty {
                    Text(game.venue)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }

            VStack(spacing: 10) {
                teamRow(side: game.awayTeam, isHome: false)
                Divider().opacity(0.35)
                teamRow(side: game.homeTeam, isHome: true)
            }
        }
        .padding(16)
        .liquidGlassCard(
            cornerRadius: 24,
            tint: hasFav ? .orange.opacity(0.10) : nil,
            interactive: true
        )
    }

    private func teamRow(side: GameTeamSide, isHome: Bool) -> some View {
        HStack(spacing: 12) {
            TeamLogoView(url: side.logoURL, abbreviation: side.abbreviation, size: 36)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(settings.teamDisplayName(abbreviation: side.abbreviation, fallbackEnglish: side.displayName))
                        .font(.headline)
                        .foregroundStyle(.primary)

                    Text(isHome ? settings.t("主", "H") : settings.t("客", "A"))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(.quaternary.opacity(0.6), in: Capsule())
                }

                if !side.record.isEmpty {
                    Text(side.record)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Text(game.statusKind == .scheduled ? "-" : side.score)
                .font(.system(size: 26, weight: side.isWinner ? .bold : .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(
                    game.statusKind == .final && !side.isWinner ? .secondary : .primary
                )
        }
    }
}

private struct CompactFavoriteGamePill: View {
    @Environment(AppSettings.self) private var settings
    let game: NBAGame

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "star.fill")
                .font(.caption2)
                .foregroundStyle(.orange)

            HStack(spacing: 4) {
                TeamLogoView(url: game.awayTeam.logoURL, abbreviation: game.awayTeam.abbreviation, size: 18)
                Text(settings.teamDisplayName(abbreviation: game.awayTeam.abbreviation, fallbackEnglish: game.awayTeam.abbreviation))
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }

            Text(
                game.statusKind == .scheduled
                    ? "vs"
                    : "\(game.awayTeam.score)-\(game.homeTeam.score)"
            )
            .font(.caption.weight(.bold).monospacedDigit())
            .foregroundStyle(game.isLive ? .red : .primary)

            HStack(spacing: 4) {
                Text(settings.teamDisplayName(abbreviation: game.homeTeam.abbreviation, fallbackEnglish: game.homeTeam.abbreviation))
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                TeamLogoView(url: game.homeTeam.logoURL, abbreviation: game.homeTeam.abbreviation, size: 18)
            }

            Text(game.localizedStatus(language: settings.language))
                .font(.caption2)
                .foregroundStyle(game.isLive ? .red : .secondary)
                .padding(.leading, 2)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .liquidGlassPill(tint: game.isLive ? .red.opacity(0.16) : .orange.opacity(0.14))
    }
}
