import SwiftUI

struct SettingsView: View {
    @Environment(AppSettings.self) private var settings

    @State private var isTesting = false
    @State private var testStatusMessage: String?
    @State private var testSucceeded = false

    var body: some View {
        @Bindable var bindableSettings = settings

        NavigationStack {
            ZStack {
                CourtBackdrop()

                ScrollView {
                    VStack(spacing: 16) {
                        languageSection(bindableSettings)
                        cloudflareSection(bindableSettings)
                        infoSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }
            .navigationTitle(settings.t("设置", "Settings"))
        }
    }

    private func languageSection(_ settings: Bindable<AppSettings>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(
                self.settings.t("显示语言", "Display Language"),
                systemImage: "globe"
            )
            .font(.headline)

            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    ForEach(AppLanguage.allCases) { lang in
                        let selected = self.settings.language == lang
                        Button {
                            withAnimation(.snappy) {
                                self.settings.language = lang
                            }
                        } label: {
                            Text(lang.label)
                                .font(.subheadline.weight(selected ? .semibold : .regular))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                        }
                        .liquidGlassPill(tint: selected ? .orange.opacity(0.28) : nil)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlassCard(cornerRadius: 24)
    }

    private func cloudflareSection(_ settings: Bindable<AppSettings>) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(
                self.settings.t("Cloudflare 中转代理", "Cloudflare Proxy"),
                systemImage: "cloud.fill"
            )
            .font(.headline)

            Toggle(
                self.settings.t("启用 Cloudflare Workers 中转", "Use Cloudflare Workers Proxy"),
                isOn: settings.useCloudflareProxy
            )

            VStack(alignment: .leading, spacing: 6) {
                Text(self.settings.t("Worker 地址（建议绑定自定义域名）", "Worker Base URL"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField(
                    "https://nba.yourdomain.com",
                    text: settings.proxyBaseURL
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .padding(10)
                .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(self.settings.t("访问令牌（可选，对应 PROXY_TOKEN）", "Access Token (Optional)"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                SecureField(
                    self.settings.t("未设置可留空", "Leave blank if unused"),
                    text: settings.proxyToken
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(10)
                .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
            }

            HStack {
                Button {
                    Task { await runConnectionTest() }
                } label: {
                    HStack(spacing: 8) {
                        if isTesting {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "bolt.horizontal.circle.fill")
                        }
                        Text(self.settings.t("测试接口连接", "Test Connection"))
                            .font(.subheadline.weight(.semibold))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
                .disabled(isTesting)
                .liquidGlassPill(tint: .blue.opacity(0.24))

                Spacer()
            }

            if let msg = testStatusMessage {
                Text(msg)
                    .font(.caption)
                    .foregroundStyle(testSucceeded ? .green : .red)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlassCard(cornerRadius: 24)
    }

    private var infoSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(settings.t("当前生效接口", "Active Endpoint"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(settings.effectiveBaseURLString)
                .font(.caption.monospaced())
                .foregroundStyle(.primary)
                .textSelection(.enabled)

            Divider().opacity(0.3).padding(.vertical, 4)

            HStack {
                Text(settings.t("已关注主队数", "Favorite Teams"))
                    .font(.subheadline)
                Spacer()
                Text("\(settings.favoriteTeamIDs.count)")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.orange)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlassCard(cornerRadius: 24)
    }

    private func runConnectionTest() async {
        isTesting = true
        testStatusMessage = nil
        defer { isTesting = false }

        do {
            _ = try await settings.activeService.checkHealth()
            testSucceeded = true
            testStatusMessage = settings.t("连接成功，已正常获取到 NBA 数据。", "Connected successfully.")
        } catch {
            testSucceeded = false
            testStatusMessage = error.localizedDescription
        }
    }
}
