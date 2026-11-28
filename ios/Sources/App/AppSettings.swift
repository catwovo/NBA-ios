import Foundation
import Observation

enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case zh = "zh"
    case en = "en"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .zh: "中文"
        case .en: "English"
        }
    }
}

@Observable
final class AppSettings {
    static let defaultESPNBaseURL = "https://site.api.espn.com/apis/site/v2/sports/basketball/nba"

    private enum Keys {
        static let language = "nba.settings.language"
        static let useCloudflareProxy = "nba.settings.useCloudflareProxy"
        static let proxyBaseURL = "nba.settings.proxyBaseURL"
        static let proxyToken = "nba.settings.proxyToken"
        static let favoriteTeamIDs = "nba.settings.favoriteTeamIDs"
    }

    var language: AppLanguage {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: Keys.language) }
    }

    var useCloudflareProxy: Bool {
        didSet { UserDefaults.standard.set(useCloudflareProxy, forKey: Keys.useCloudflareProxy) }
    }

    var proxyBaseURL: String {
        didSet { UserDefaults.standard.set(proxyBaseURL, forKey: Keys.proxyBaseURL) }
    }

    var proxyToken: String {
        didSet { UserDefaults.standard.set(proxyToken, forKey: Keys.proxyToken) }
    }

    var favoriteTeamIDs: Set<String> {
        didSet {
            UserDefaults.standard.set(Array(favoriteTeamIDs), forKey: Keys.favoriteTeamIDs)
        }
    }

    init() {
        let defaults = UserDefaults.standard
        let savedLang = defaults.string(forKey: Keys.language) ?? AppLanguage.zh.rawValue
        self.language = AppLanguage(rawValue: savedLang) ?? .zh
        self.useCloudflareProxy = defaults.bool(forKey: Keys.useCloudflareProxy)
        self.proxyBaseURL = defaults.string(forKey: Keys.proxyBaseURL) ?? ""
        self.proxyToken = defaults.string(forKey: Keys.proxyToken) ?? ""
        let savedFavs = defaults.stringArray(forKey: Keys.favoriteTeamIDs) ?? []
        self.favoriteTeamIDs = Set(savedFavs)
    }

    var effectiveBaseURLString: String {
        let trimmed = proxyBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if useCloudflareProxy, !trimmed.isEmpty {
            return trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
        }
        return Self.defaultESPNBaseURL
    }

    var activeService: ESPNService {
        let token = useCloudflareProxy ? proxyToken.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        return ESPNService(
            baseURLString: effectiveBaseURLString,
            proxyToken: token.isEmpty ? nil : token
        )
    }

    func t(_ zh: String, _ en: String) -> String {
        language == .zh ? zh : en
    }

    func teamDisplayName(abbreviation: String, fallbackEnglish: String) -> String {
        TeamDirectory.localizedName(
            abbreviation: abbreviation,
            fallbackEnglish: fallbackEnglish,
            language: language
        )
    }

    func toggleFavorite(teamID: String) {
        if favoriteTeamIDs.contains(teamID) {
            favoriteTeamIDs.remove(teamID)
        } else {
            favoriteTeamIDs.insert(teamID)
        }
    }

    func isFavorite(teamID: String) -> Bool {
        favoriteTeamIDs.contains(teamID)
    }
}
