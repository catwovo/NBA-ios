import SwiftUI

@main
struct CourtGlassNBAApp: App {
    @State private var settings = AppSettings()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(settings)
        }
    }
}

struct RootTabView: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        TabView {
            Tab(settings.t("比分", "Games"), systemImage: "basketball.fill") {
                ScoreboardView()
            }

            Tab(settings.t("战绩", "Standings"), systemImage: "list.number") {
                StandingsView()
            }

            Tab(settings.t("球队", "Teams"), systemImage: "person.3.fill") {
                TeamsView()
            }

            Tab(settings.t("设置", "Settings"), systemImage: "gearshape.fill") {
                SettingsView()
            }
        }
    }
}
