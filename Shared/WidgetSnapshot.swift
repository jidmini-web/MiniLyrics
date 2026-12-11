import Foundation
struct WidgetFrame: Codable {
    var date: Date
    var snapshot: WidgetSnapshot
}
struct WidgetPacket: Codable {
    var current: WidgetSnapshot
    var future: [WidgetFrame]
}
struct WidgetSnapshot: Codable, Equatable {
    static let group = "group.kr.lyricsbridge.dynamic"
    static let key = "widget.snapshot"
    var title: String
    var line: String
    var reading: String
    var translation: String
    static let empty = Self(title: "MiniLyrics", line: "음악을 재생하세요", reading: "", translation: "")
    static let unavailable = Self(title: "MiniLyrics", line: "공유 권한 확인 필요", reading: "앱 설정에서 위젯 상태 확인", translation: "")
    static var url: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appendingPathComponent("widget-packet.json") }
    static func packet() -> WidgetPacket {
        guard let url else { return .init(current: .unavailable, future: []) }
        if let data = try? Data(contentsOf: url), let packet = try? JSONDecoder().decode(WidgetPacket.self, from: data) { return packet }
        return .init(current: .empty, future: [])
    }
    static func load() -> Self { packet().current }
    func save(future: [WidgetFrame]) -> Bool {
        guard let url = Self.url else { return false }
        do { try JSONEncoder().encode(WidgetPacket(current: self, future: future)).write(to: url, options: .atomic); return true } catch { return false }
    }
}
