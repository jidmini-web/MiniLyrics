import Foundation
import SwiftUI
import UniformTypeIdentifiers
import CryptoKit

struct LyricBackupRecord: Codable {
    let key: String
    let label: String
    let lines: [LyricLine]
    let unsynced: Bool
    let offset: Double
}

@MainActor final class LyricBackup: ObservableObject {
    static let shared = LyricBackup()
    @Published var status = "저장 폴더를 선택하세요."
    @Published var folderName = UserDefaults.standard.string(forKey: "backupFolderName") ?? "미지정"
    @Published var enabled = UserDefaults.standard.bool(forKey: "backupEnabled") {
        didSet { UserDefaults.standard.set(enabled, forKey: "backupEnabled") }
    }
    private let defaults = UserDefaults.standard
    private let bookmarkKey = "lyricsBackupFolderBookmark"
    func choose(_ url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            defaults.set(data, forKey: bookmarkKey)
            folderName = url.lastPathComponent
            defaults.set(folderName, forKey: "backupFolderName")
            enabled = true; status = "폴더 지정 완료"
        } catch { status = "폴더 지정 실패: \(error.localizedDescription)" }
    }
    private func withFolder<T>(_ work: (URL) throws -> T) throws -> T {
        guard let data = defaults.data(forKey: bookmarkKey) else { throw CocoaError(.fileNoSuchFile) }
        var stale = false
        let url = try URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
        guard url.startAccessingSecurityScopedResource() else { throw CocoaError(.fileReadNoPermission) }
        defer { url.stopAccessingSecurityScopedResource() }
        if stale { defaults.set(try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil), forKey: bookmarkKey) }
        return try work(url)
    }
    private func record(_ key: String) -> LyricBackupRecord? {
        guard let data = defaults.data(forKey: key), let lines = try? JSONDecoder().decode([LyricLine].self, from: data), !lines.isEmpty else { return nil }
        return .init(key: key, label: defaults.string(forKey: "label:" + key) ?? key, lines: lines, unsynced: defaults.bool(forKey: "unsynced:" + key), offset: defaults.double(forKey: "offset:" + key))
    }
    private func write(_ record: LyricBackupRecord, to folder: URL) throws {
        let allowed = CharacterSet(charactersIn: "/\\:\u{0000}\n\r")
        let clean = record.label.components(separatedBy: allowed).joined(separator: "_")
        let digest = SHA256.hash(data: Data(record.key.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
        let base = String(clean.prefix(55)) + "-" + digest
        let payload = record.lines.map { line -> String in
            let text = [line.text, line.reading, line.translation].joined(separator: " | ")
            if record.unsynced { return text }
            let centis = Int((min(864000, max(0, line.time.isFinite ? line.time : 0)) * 100).rounded())
            return String(format: "[%02d:%02d.%02d]", centis / 6000, centis / 100 % 60, centis % 100) + text
        }.joined(separator: "\n")
        let header = "[offset:\(Int((max(-1000, min(1000, record.offset.isFinite ? record.offset : 0)) * 1000).rounded()))]\n"
        try (record.unsynced ? payload : header + payload).write(to: folder.appendingPathComponent(base + (record.unsynced ? ".txt" : ".lrc")), atomically: true, encoding: .utf8)
        try JSONEncoder().encode(record).write(to: folder.appendingPathComponent(base + ".minilyrics.json"), options: .atomic)
        let old = folder.appendingPathComponent(base + (record.unsynced ? ".lrc" : ".txt"))
        if FileManager.default.fileExists(atPath: old.path) { try? FileManager.default.removeItem(at: old) }
    }
    func autoSave(_ key: String) {
        guard enabled, let entry = record(key) else { return }
        do { try withFolder { try write(entry, to: $0) }; status = "자동 저장 완료: " + entry.label }
        catch { status = "자동 저장 실패 · 폴더 권한 확인: \(error.localizedDescription)" }
    }
    func exportAll(_ keys: [String]) {
        do { let count = try withFolder { folder in
            var count = 0
            for key in keys { if let entry = record(key) { try write(entry, to: folder); count += 1 } }
            return count
        }; status = "\(count)곡 백업 완료" }
        catch { status = "백업 실패: \(error.localizedDescription)" }
    }
    func match(key: String, legacy: String, label: String) -> LyricBackupRecord? {
        return try? withFolder { folder -> LyricBackupRecord? in
            let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            for file in files where file.lastPathComponent.hasSuffix(".minilyrics.json") {
                guard let data = try? Data(contentsOf: file), let entry = try? JSONDecoder().decode(LyricBackupRecord.self, from: data), !entry.lines.isEmpty else { continue }
                if entry.key == key || entry.key == legacy { return entry }
            }
            let names = [label, label.replacingOccurrences(of: " · ", with: " - ")]
            let matches = files.filter { $0.pathExtension.lowercased() == "lrc" && names.contains($0.deletingPathExtension().lastPathComponent) }
            if matches.count == 1, let text = try? String(contentsOf: matches[0], encoding: .utf8) {
                let lines = Lyrics.parse(text)
                if !lines.isEmpty { return .init(key: key, label: label, lines: lines, unsynced: false, offset: Lyrics.fileOffset(text)) }
            }
            return nil
        }
    }
    func restore() {
        do { let count = try withFolder { folder in
            var count = 0
            for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) where file.lastPathComponent.hasSuffix(".minilyrics.json") {
                guard let data = try? Data(contentsOf: file), let entry = try? JSONDecoder().decode(LyricBackupRecord.self, from: data), (entry.key.hasPrefix("lyrics:") || entry.key.hasPrefix("lyricsID:")), !entry.lines.isEmpty, defaults.data(forKey: entry.key) == nil else { continue }
                defaults.set(try JSONEncoder().encode(entry.lines), forKey: entry.key)
                defaults.set(entry.label, forKey: "label:" + entry.key)
                defaults.set(entry.offset, forKey: "offset:" + entry.key)
                defaults.set(entry.unsynced, forKey: "unsynced:" + entry.key)
                count += 1
            }; return count
        }; status = "\(count)곡 복원 완료 · 기존 데이터 유지"
        } catch { status = "복원 실패: \(error.localizedDescription)" }
    }
}

struct LyricBackupSettings: View {
    @EnvironmentObject var m: Model
    @ObservedObject private var backup = LyricBackup.shared
    @State private var picking = false
    var body: some View {
        Section("가사 파일 자동 저장 / 백업") {
            Toggle("지정 폴더에 자동 저장", isOn: $backup.enabled)
            Text("저장 위치: " + backup.folderName).font(.caption)
            Button("저장 폴더 선택 (iCloud Drive 등)") { picking = true }
            Button("현재 곡 내보내기") { backup.exportAll([m.cacheKey]) }
            Button("저장된 전체 곡 백업") { backup.exportAll(m.savedKeys) }
            Button("폴더에서 복원 (기존 곡 유지)") { backup.restore(); m.objectWillChange.send() }
            Text(backup.status).font(.caption)
            Text("싱크 가사는 LRC, 일반 가사는 TXT로 저장합니다. 정확한 복원을 위한 JSON 파일도 함께 보관하세요. 앱을 재설치한 경우 폴더를 다시 선택하세요.").font(.caption)
        }.fileImporter(isPresented: $picking, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
            switch result { case .success(let urls): if let url = urls.first { backup.choose(url) }; case .failure(let error): backup.status = error.localizedDescription }
        }
    }
}
