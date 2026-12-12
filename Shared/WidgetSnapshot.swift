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
    static let unavailable = Self(title: "MiniLyrics", line: "공유 권한 확인 필요", reading: "잠금화면 실시간 현황은 별도 사용 가능", translation: "CarPlay 대시보드 확인")
    static var url: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appendingPathComponent("widget-packet.json") }
    static func packet() -> WidgetPacket {
        guard let url else { return .init(current: .unavailable, future: []) }
        if let data = try? Data(contentsOf: url), let packet = try? JSONDecoder().decode(WidgetPacket.self, from: data) { return packet }
        return .init(current: .empty, future: [])
    }
    static func load() -> Self { packet().current }
    func saveStatus(future: [WidgetFrame]) -> String {
        guard let url = Self.url else { return "App Group 컨테이너 없음 · 서명 권한 확인 (\(Self.group))" }
        do {
            let data = try JSONEncoder().encode(WidgetPacket(current: self, future: future))
            try data.write(to: url, options: .atomic)
            _ = try JSONDecoder().decode(WidgetPacket.self, from: Data(contentsOf: url))
            return "App Group 저장 및 읽기 성공 · 위젯 갱신은 iOS 관리"
        } catch { return "App Group 파일 오류: \(error.localizedDescription)" }
    }
}
