import SwiftUI

struct TeamsView: View {
    @Environment(AppSettings.self) private var settings

    @State private var searchText = ""
    @State private var state: LoadState<[NBATeam]> = .idle

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                CourtBackdrop()

                ScrollView {
                    contentSection
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                }
                .refreshable {
                    await loadTeams(silent: true)
                }
            }
            .navigationTitle(settings.t("球队与阵容", "Teams"))
            .searchable(
                text: $searchText,
                prompt: settings.t("搜索球队（中/英/缩写）", "Search team")
            )
            .task(id: "\(settings.effectiveBaseURLString)-\(settings.useCloudflareProxy)") {
                await loadTeams(silent: false)
            }
        }
    }

    @ViewBuilder
    private var contentSection: some View {
        switch state {
        case .idle, .loading:
            ProgressView(settings.t("正在加载球队列表...", "Loading teams..."))
                .padding(.top, 80)

        case .failed(let message):
            VStack(spacing: 12) {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button(settings.t("重试", "Retry")) {
                    Task { await loadTeams(silent: false) }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .liquidGlassPill(tint: .orange.opacity(0.25))
            }
            .padding(24)
            .frame(maxWidth: .infinity)
            .liquidGlassCard()

        case .loaded(let teams):
            let filtered = filterAndSort(teams)
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(filtered) { team in
                    let isFav = settings.isFavorite(teamID: team.id)
                    NavigationLink {
                        TeamRosterView(
                            teamID: team.id,
                            abbreviation: team.abbreviation,
                            fallbackName: team.displayName,
                            logoURL: team.logoURL
                        )
                    } label: {
                        VStack(spacing: 10) {
                            HStack {
                                Text(team.abbreviation)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button {
                                    withAnimation(.snappy) {
                                        settings.toggleFavorite(teamID: team.id)
                                    }
                                } label: {
                                    Image(systemName: isFav ? "star.fill" : "star")
                                        .font(.subheadline)
                                        .foregroundStyle(isFav ? .orange : .secondary)
                                }
                                .buttonStyle(.plain)
                            }

                            TeamLogoView(url: team.logoURL, abbreviation: team.abbreviation, size: 48)

                            Text(settings.teamDisplayName(abbreviation: team.abbreviation, fallbackEnglish: team.displayName))
                                .font(.headline)
                                .lineLimit(1)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity)
                        .liquidGlassCard(
                            cornerRadius: 22,
                            tint: isFav ? .orange.opacity(0.14) : nil,
                            interactive: true
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func filterAndSort(_ teams: [NBATeam]) -> [NBATeam] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let matched = teams.filter { team in
            guard !query.isEmpty else { return true }
            let zh = TeamDirectory.localizedName(
                abbreviation: team.abbreviation,
                fallbackEnglish: team.displayName,
                language: .zh
            )
            return zh.localizedCaseInsensitiveContains(query)
                || team.displayName.localizedCaseInsensitiveContains(query)
                || team.abbreviation.localizedCaseInsensitiveContains(query)
        }
        return matched.sorted { lhs, rhs in
            let lf = settings.isFavorite(teamID: lhs.id)
            let rf = settings.isFavorite(teamID: rhs.id)
            if lf != rf { return lf }
            return lhs.abbreviation < rhs.abbreviation
        }
    }

    private func loadTeams(silent: Bool) async {
        let service = settings.activeService
        var hasCached = false
        if !silent, let cached = await service.cachedTeams() {
            state = .loaded(cached)
            hasCached = true
        } else if !silent {
            state = .loading
        }

        do {
            let teams = try await service.fetchTeams()
            state = .loaded(teams)
        } catch is CancellationError {
            return
        } catch {
            if !silent && !hasCached { state = .failed(error.localizedDescription) }
        }
    }
}

struct TeamRosterView: View {
    @Environment(AppSettings.self) private var settings

    let teamID: String
    let abbreviation: String
    let fallbackName: String
    let logoURL: URL?

    @State private var state: LoadState<[NBAPlayer]> = .idle

    var body: some View {
        ZStack {
            CourtBackdrop()

            ScrollView {
                VStack(spacing: 14) {
                    teamHeader
                    rosterContent
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .refreshable {
                await loadRoster(silent: true)
            }
        }
        .navigationTitle(settings.teamDisplayName(abbreviation: abbreviation, fallbackEnglish: fallbackName))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    withAnimation(.snappy) {
                        settings.toggleFavorite(teamID: teamID)
                    }
                } label: {
                    Image(systemName: settings.isFavorite(teamID: teamID) ? "star.fill" : "star")
                        .foregroundStyle(settings.isFavorite(teamID: teamID) ? .orange : .primary)
                }
            }
        }
        .task(id: teamID) {
            await loadRoster(silent: false)
        }
    }

    private var teamHeader: some View {
        HStack(spacing: 14) {
            TeamLogoView(url: logoURL, abbreviation: abbreviation, size: 54)
            VStack(alignment: .leading, spacing: 4) {
                Text(settings.teamDisplayName(abbreviation: abbreviation, fallbackEnglish: fallbackName))
                    .font(.title3.weight(.bold))
                Text("\(abbreviation) · \(settings.t("当前球队阵容", "Active Roster"))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(16)
        .liquidGlassCard(cornerRadius: 24)
    }

    @ViewBuilder
    private var rosterContent: some View {
        switch state {
        case .idle, .loading:
            ProgressView(settings.t("正在加载球员名单...", "Loading roster..."))
                .padding(.top, 50)

        case .failed(let message):
            VStack(spacing: 12) {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button(settings.t("重试", "Retry")) {
                    Task { await loadRoster(silent: false) }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .liquidGlassPill(tint: .orange.opacity(0.25))
            }
            .padding(20)
            .frame(maxWidth: .infinity)
            .liquidGlassCard()

        case .loaded(let players):
            LazyVStack(spacing: 10) {
                ForEach(players) { player in
                    HStack(spacing: 12) {
                        CachedAsyncImage(url: player.headshotURL, contentMode: .fill) {
                            Image(systemName: "person.crop.circle.fill")
                                .resizable()
                                .foregroundStyle(.secondary.opacity(0.5))
                        }
                        .frame(width: 44, height: 44)
                        .clipShape(Circle())

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(player.fullName)
                                    .font(.subheadline.weight(.semibold))
                                if !player.jersey.isEmpty, player.jersey != "-" {
                                    Text("#\(player.jersey)")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.orange)
                                }
                            }
                            Text([
                                player.position,
                                player.displayHeight,
                                player.displayWeight,
                                player.age.map { settings.t("\($0)岁", "Age \($0)") }
                            ].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }

                        Spacer()
                    }
                    .padding(12)
                    .liquidGlassCard(cornerRadius: 18)
                }
            }
        }
    }

    private func loadRoster(silent: Bool) async {
        let service = settings.activeService
        var hasCached = false
        if !silent, let cached = await service.cachedTeamRoster(teamID: teamID) {
            state = .loaded(cached)
            hasCached = true
        } else if !silent {
            state = .loading
        }

        do {
            let players = try await service.fetchTeamRoster(teamID: teamID)
            state = .loaded(players)
        } catch is CancellationError {
            return
        } catch {
            if !silent && !hasCached { state = .failed(error.localizedDescription) }
        }
    }
}
