import Foundation
struct WidgetSnapshot: Codable, Equatable {
    static let group = "group.kr.lyricsbridge.dynamic"
    static let key = "widget.snapshot"
    var title: String
    var line: String
    var reading: String
    var translation: String
    static let empty = Self(title: "MiniLyrics", line: "음악을 재생하세요", reading: "", translation: "")
    static func load() -> Self {
        guard let data = UserDefaults(suiteName: group)?.data(forKey: key), let value = try? JSONDecoder().decode(Self.self, from: data) else { return .empty }
        return value
    }
    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults(suiteName: Self.group)?.set(data, forKey: Self.key) }
    }
}
