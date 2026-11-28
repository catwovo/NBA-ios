import SwiftUI

struct StandingsView: View {
    @Environment(AppSettings.self) private var settings

    @State private var showEast = true
    @State private var state: LoadState<[ConferenceStandings]> = .idle

    var body: some View {
        NavigationStack {
            ZStack {
                CourtBackdrop()

                ScrollView {
                    VStack(spacing: 16) {
                        conferencePicker
                        contentSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .refreshable {
                    await loadStandings(silent: true)
                }
            }
            .navigationTitle(settings.t("球队战绩", "Standings"))
            .task(id: "\(settings.effectiveBaseURLString)-\(settings.useCloudflareProxy)") {
                await loadStandings(silent: false)
            }
        }
    }

    private var conferencePicker: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    withAnimation(.snappy) { showEast = true }
                } label: {
                    Text(settings.t("东部联盟", "Eastern"))
                        .font(.subheadline.weight(showEast ? .semibold : .regular))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .liquidGlassPill(tint: showEast ? .blue.opacity(0.28) : nil)

                Button {
                    withAnimation(.snappy) { showEast = false }
                } label: {
                    Text(settings.t("西部联盟", "Western"))
                        .font(.subheadline.weight(!showEast ? .semibold : .regular))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .liquidGlassPill(tint: !showEast ? .orange.opacity(0.28) : nil)
            }
        }
    }

    @ViewBuilder
    private var contentSection: some View {
        switch state {
        case .idle, .loading:
            ProgressView(settings.t("正在加载战绩榜...", "Loading standings..."))
                .padding(.top, 80)

        case .failed(let message):
            VStack(spacing: 14) {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button(settings.t("重试", "Retry")) {
                    Task { await loadStandings(silent: false) }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .liquidGlassPill(tint: .orange.opacity(0.25))
            }
            .padding(24)
            .frame(maxWidth: .infinity)
            .liquidGlassCard()

        case .loaded(let conferences):
            let active = conferences.first { $0.isEastern == showEast } ?? conferences.first
            if let entries = active?.entries, !entries.isEmpty {
                VStack(spacing: 0) {
                    tableHeader
                    Divider().opacity(0.35)

                    ForEach(entries) { entry in
                        NavigationLink {
                            TeamRosterView(
                                teamID: entry.teamID,
                                abbreviation: entry.abbreviation,
                                fallbackName: entry.displayName,
                                logoURL: entry.logoURL
                            )
                        } label: {
                            standingRow(entry)
                        }
                        .buttonStyle(.plain)

                        if entry.rank == 6 || entry.rank == 10 {
                            Divider()
                                .overlay(entry.rank == 6 ? Color.green.opacity(0.55) : Color.orange.opacity(0.55))
                        } else {
                            Divider().opacity(0.18)
                        }
                    }

                    legendRow
                }
                .padding(14)
                .liquidGlassCard(cornerRadius: 24)
            } else {
                Text(settings.t("暂无战绩数据", "No standings available"))
                    .foregroundStyle(.secondary)
                    .padding(32)
                    .frame(maxWidth: .infinity)
                    .liquidGlassCard()
            }
        }
    }

    private var tableHeader: some View {
        HStack(spacing: 6) {
            Text("#")
                .frame(width: 22, alignment: .center)
            Text(settings.t("球队", "TEAM"))
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(settings.t("胜-负", "W-L"))
                .frame(width: 48, alignment: .trailing)
            Text(settings.t("胜率", "PCT"))
                .frame(width: 42, alignment: .trailing)
            Text(settings.t("胜差", "GB"))
                .frame(width: 34, alignment: .trailing)
            Text(settings.t("近10", "L10"))
                .frame(width: 38, alignment: .trailing)
            Text(settings.t("连胜", "STRK"))
                .frame(width: 36, alignment: .trailing)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondary)
        .padding(.bottom, 8)
    }

    private func standingRow(_ e: StandingEntry) -> some View {
        HStack(spacing: 6) {
            Text("\(e.rank)")
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(rankColor(e.rank))
                .frame(width: 22, alignment: .center)

            HStack(spacing: 8) {
                TeamLogoView(url: e.logoURL, abbreviation: e.abbreviation, size: 24)
                Text(settings.teamDisplayName(abbreviation: e.abbreviation, fallbackEnglish: e.displayName))
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("\(e.wins)-\(e.losses)")
                .frame(width: 48, alignment: .trailing)
            Text(e.winPercent)
                .frame(width: 42, alignment: .trailing)
            Text(e.gamesBehind)
                .foregroundStyle(.secondary)
                .frame(width: 34, alignment: .trailing)
            Text(e.lastTen)
                .foregroundStyle(.secondary)
                .frame(width: 38, alignment: .trailing)
            Text(e.streak)
                .foregroundStyle(e.streak.hasPrefix("W") ? .green : .red)
                .frame(width: 36, alignment: .trailing)
        }
        .font(.caption.monospacedDigit())
        .padding(.vertical, 9)
    }

    private var legendRow: some View {
        HStack(spacing: 16) {
            HStack(spacing: 5) {
                Circle().fill(.green).frame(width: 7, height: 7)
                Text(settings.t("1-6 季后赛直通", "1-6 Playoffs"))
            }
            HStack(spacing: 5) {
                Circle().fill(.orange).frame(width: 7, height: 7)
                Text(settings.t("7-10 附加赛", "7-10 Play-In"))
            }
            Spacer()
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .padding(.top, 10)
    }

    private func rankColor(_ rank: Int) -> Color {
        if rank <= 6 { return .green }
        if rank <= 10 { return .orange }
        return .secondary
    }

    private func loadStandings(silent: Bool) async {
        let service = settings.activeService
        var hasCached = false
        if !silent, let cached = await service.cachedStandings() {
            state = .loaded(cached)
            hasCached = true
        } else if !silent {
            state = .loading
        }

        do {
            let result = try await service.fetchStandings()
            state = .loaded(result)
        } catch is CancellationError {
            return
        } catch {
            if !silent && !hasCached { state = .failed(error.localizedDescription) }
        }
    }
}
