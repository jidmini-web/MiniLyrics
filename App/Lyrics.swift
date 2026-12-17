import Foundation
struct LyricLine: Codable, Identifiable {
    var time: Double
    var text: String
    var reading: String = ""
    var translation: String = ""
    var id: Double { time }
    // Korean-only lines need neither pronunciation nor translation. Mixed scripts remain eligible.
    var needsTranslation: Bool {
        let letters = text.unicodeScalars.filter { CharacterSet.letters.contains($0) }
        guard !letters.isEmpty else { return false }
        return !letters.allSatisfy { scalar in
            let n = scalar.value
            return (0xAC00...0xD7A3).contains(n) || (0x1100...0x11FF).contains(n) || (0x3130...0x318F).contains(n) || (0xA960...0xA97F).contains(n) || (0xD7B0...0xD7FF).contains(n)
        }
    }
    var displayReading: String { needsTranslation && reading != text ? reading : "" }
    var displayTranslation: String { needsTranslation && translation != text ? translation : "" }
    var translationComplete: Bool { !needsTranslation || (!reading.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
}
enum Lyrics {
    static func fileOffset(_ raw: String) -> Double {
        guard let regex = try? NSRegularExpression(pattern: #"(?i)\[offset:\s*([+-]?\d+)\s*\]"#), let match = regex.firstMatch(in: raw, range: NSRange(raw.startIndex..., in: raw)), let range = Range(match.range(at: 1), in: raw), let value = Double(raw[range]), value.isFinite else { return 0 }
        return value / 1000
    }
    static func parse(_ raw: String) -> [LyricLine] {
        let regex = try! NSRegularExpression(pattern: #"\[(\d+):(\d+(?:\.\d+)?)\]"#)
        return raw.components(separatedBy: .newlines).flatMap { row -> [LyricLine] in
            let ns = row as NSString
            let matches = regex.matches(in: row, range: NSRange(location: 0, length: ns.length))
            guard let last = matches.last else { return [] }
            let text = ns.substring(from: NSMaxRange(last.range)).trimmingCharacters(in: .whitespaces)
            let fields = text.components(separatedBy: " | ")
            return matches.compactMap { m in
                guard let min = Double(ns.substring(with: m.range(at: 1))), let sec = Double(ns.substring(with: m.range(at: 2))) else { return nil }
                return LyricLine(time: min * 60 + sec, text: fields[0], reading: fields.count > 1 ? fields[1] : "", translation: fields.count > 2 ? fields[2] : "")
            }
        }.sorted { $0.time < $1.time }
    }
    static func fetch(title: String, artist: String) async throws -> [LyricLine] {
        var url = URLComponents(string: "https://lrclib.net/api/get")!
        url.queryItems = [.init(name: "track_name", value: title), .init(name: "artist_name", value: artist)]
        let (data, response) = try await URLSession.shared.data(from: url.url!)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.resourceUnavailable) }
        struct Result: Decodable { var syncedLyrics: String? }
        return parse(try JSONDecoder().decode(Result.self, from: data).syncedLyrics ?? "")
    }
}

struct LyricCandidate: Decodable, Identifiable {
    let id: Int
    let trackName: String
    let artistName: String
    let albumName: String?
    let duration: Double?
    let instrumental: Bool?
    let plainLyrics: String?
    let syncedLyrics: String?
    var timedLines: [LyricLine] { Lyrics.parse(syncedLyrics ?? "") }
    var hasSync: Bool { !timedLines.isEmpty }
    var plainLines: [LyricLine] { (plainLyrics ?? "").components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.map { LyricLine(time: 0, text: $0) } }
    var usable: Bool { hasSync || !plainLines.isEmpty }
}
extension Lyrics {
    static func candidates(title: String, artist: String) async throws -> [LyricCandidate] {
        var url = URLComponents(string: "https://lrclib.net/api/search")!
        url.queryItems = [.init(name: "track_name", value: title)]
        if !artist.isEmpty { url.queryItems?.append(.init(name: "artist_name", value: artist)) }
        let (data, response) = try await URLSession.shared.data(from: url.url!)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode([LyricCandidate].self, from: data).filter { $0.usable }
    }
}
