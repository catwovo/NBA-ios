import SwiftUI

struct TeamMeta: Sendable {
    let zhName: String
    let enShort: String
    let hexColor: String
}

enum TeamDirectory {
    // 兼容 ESPN 与 NBA 标准缩写
    private static let map: [String: TeamMeta] = [
        "ATL": TeamMeta(zhName: "老鹰", enShort: "Hawks", hexColor: "E03A3E"),
        "BOS": TeamMeta(zhName: "凯尔特人", enShort: "Celtics", hexColor: "007A33"),
        "BKN": TeamMeta(zhName: "篮网", enShort: "Nets", hexColor: "3A3A3C"),
        "BRK": TeamMeta(zhName: "篮网", enShort: "Nets", hexColor: "3A3A3C"),
        "CHA": TeamMeta(zhName: "黄蜂", enShort: "Hornets", hexColor: "00788C"),
        "CHO": TeamMeta(zhName: "黄蜂", enShort: "Hornets", hexColor: "00788C"),
        "CHI": TeamMeta(zhName: "公牛", enShort: "Bulls", hexColor: "CE1141"),
        "CLE": TeamMeta(zhName: "骑士", enShort: "Cavaliers", hexColor: "860038"),
        "DAL": TeamMeta(zhName: "独行侠", enShort: "Mavericks", hexColor: "00538C"),
        "DEN": TeamMeta(zhName: "掘金", enShort: "Nuggets", hexColor: "0E2240"),
        "DET": TeamMeta(zhName: "活塞", enShort: "Pistons", hexColor: "C8102E"),
        "GSW": TeamMeta(zhName: "勇士", enShort: "Warriors", hexColor: "1D428A"),
        "GS":  TeamMeta(zhName: "勇士", enShort: "Warriors", hexColor: "1D428A"),
        "HOU": TeamMeta(zhName: "火箭", enShort: "Rockets", hexColor: "CE1141"),
        "IND": TeamMeta(zhName: "步行者", enShort: "Pacers", hexColor: "002D62"),
        "LAC": TeamMeta(zhName: "快船", enShort: "Clippers", hexColor: "C8102E"),
        "LAL": TeamMeta(zhName: "湖人", enShort: "Lakers", hexColor: "552583"),
        "MEM": TeamMeta(zhName: "灰熊", enShort: "Grizzlies", hexColor: "5D76A9"),
        "MIA": TeamMeta(zhName: "热火", enShort: "Heat", hexColor: "98002E"),
        "MIL": TeamMeta(zhName: "雄鹿", enShort: "Bucks", hexColor: "00471B"),
        "MIN": TeamMeta(zhName: "森林狼", enShort: "Timberwolves", hexColor: "0C2340"),
        "NOP": TeamMeta(zhName: "鹈鹕", enShort: "Pelicans", hexColor: "0C2340"),
        "NO":  TeamMeta(zhName: "鹈鹕", enShort: "Pelicans", hexColor: "0C2340"),
        "NYK": TeamMeta(zhName: "尼克斯", enShort: "Knicks", hexColor: "F58426"),
        "NY":  TeamMeta(zhName: "尼克斯", enShort: "Knicks", hexColor: "F58426"),
        "OKC": TeamMeta(zhName: "雷霆", enShort: "Thunder", hexColor: "007AC1"),
        "ORL": TeamMeta(zhName: "魔术", enShort: "Magic", hexColor: "0077C0"),
        "PHI": TeamMeta(zhName: "76人", enShort: "76ers", hexColor: "006BB6"),
        "PHX": TeamMeta(zhName: "太阳", enShort: "Suns", hexColor: "E56020"),
        "PHO": TeamMeta(zhName: "太阳", enShort: "Suns", hexColor: "E56020"),
        "POR": TeamMeta(zhName: "开拓者", enShort: "Trail Blazers", hexColor: "E03A3E"),
        "SAC": TeamMeta(zhName: "国王", enShort: "Kings", hexColor: "5A2D81"),
        "SAS": TeamMeta(zhName: "马刺", enShort: "Spurs", hexColor: "5A5A5E"),
        "SA":  TeamMeta(zhName: "马刺", enShort: "Spurs", hexColor: "5A5A5E"),
        "TOR": TeamMeta(zhName: "猛龙", enShort: "Raptors", hexColor: "CE1141"),
        "UTA": TeamMeta(zhName: "爵士", enShort: "Jazz", hexColor: "002B5C"),
        "UTAH": TeamMeta(zhName: "爵士", enShort: "Jazz", hexColor: "002B5C"),
        "WAS": TeamMeta(zhName: "奇才", enShort: "Wizards", hexColor: "002B5C"),
        "WSH": TeamMeta(zhName: "奇才", enShort: "Wizards", hexColor: "002B5C"),
    ]

    static func localizedName(
        abbreviation: String,
        fallbackEnglish: String,
        language: AppLanguage
    ) -> String {
        let key = abbreviation.uppercased()
        if let meta = map[key] {
            return language == .zh ? meta.zhName : meta.enShort
        }
        return fallbackEnglish
    }

    static func accentColor(for abbreviation: String) -> Color {
        guard let hex = map[abbreviation.uppercased()]?.hexColor else {
            return .orange
        }
        return Color(hex: hex)
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
