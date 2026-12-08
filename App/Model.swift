import Foundation
import SwiftUI
import MediaPlayer
import ActivityKit
@MainActor final class Model: ObservableObject {
    @Published var title = ""
    @Published var artist = ""
    @Published var lines: [LyricLine] = []
    @Published var index: Int? = nil
    @Published var position: Double = 0
    @Published var offset: Double = 0
    @Published var status = "Apple Music을 재생하거나 직접 검색하세요."
    @Published var playing = false
    @Published var manual = false
    @Published var autoTranslate = UserDefaults.standard.object(forKey: "autoTranslate") as? Bool ?? true { didSet { UserDefaults.standard.set(autoTranslate, forKey: "autoTranslate") } }
    @Published var geminiModel = UserDefaults.standard.string(forKey: "geminiModel") ?? "gemini-2.5-flash" { didSet { UserDefaults.standard.set(geminiModel, forKey: "geminiModel") } }
    @Published var apiKey = APIKey.load()
    @Published var translating = false
    @Published var translationStatus = ""
    private var translationTask: Task<Void, Never>?
    private var translationID = UUID()
    func cancelTranslation() { translationTask?.cancel(); translationTask = nil; translationID = UUID(); translating = false; translationStatus = "" }
    func saveAPIKey() { translationStatus = APIKey.save(apiKey.trimmingCharacters(in: .whitespacesAndNewlines)) ? "API 키 저장 완료" : "API 키 저장 실패" }
    func translate(force: Bool = false) {
        guard !lines.isEmpty else { return }
        guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { translationStatus = "설정에서 Gemini API 키를 입력하세요."; return }
        let indices = lines.indices.filter { !lines[$0].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (force || lines[$0].reading.isEmpty || lines[$0].translation.isEmpty) }
        guard !indices.isEmpty else { return }
        cancelTranslation()
        let id = translationID, key = cacheKey, snapshot = lines, selected = indices.map { lines[$0] }, secret = apiKey.trimmingCharacters(in: .whitespacesAndNewlines), model = geminiModel
        translating = true; translationStatus = "발음·번역 생성 중 (\(selected.count)줄)"
        translationTask = Task {
            defer { if translationID == id { translating = false; translationTask = nil } }
            do {
                let rows = try await Translation.generate(selected, key: secret, model: model)
                guard !Task.isCancelled, translationID == id, cacheKey == key, lines.count == snapshot.count, zip(lines, snapshot).allSatisfy({ $0.0.text == $0.1.text && $0.0.time == $0.1.time }) else { return }
                for row in rows {
                    let i = indices[row.id]
                    if force || lines[i].reading.isEmpty { lines[i].reading = row.reading }
                    if force || lines[i].translation.isEmpty { lines[i].translation = row.translation }
                }
                save(); translationStatus = "발음·번역 생성 및 저장 완료"; publish()
            } catch { if translationID == id && !Task.isCancelled { translationStatus = error.localizedDescription } }
        }
    }
    private let player = MPMusicPlayerController.systemMusicPlayer
    private var timer: Timer?
    private var activity: Activity<LyricsActivity>?
    private var lastKey = ""
    private var requestID = UUID()
    var current: LyricLine? { index.flatMap { lines.indices.contains($0) ? lines[$0] : nil } }
    var cacheKey: String { "lyrics:" + artist + ":" + title }
    func start() {
        guard timer == nil else { return }
        MPMediaLibrary.requestAuthorization { _ in }
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in Task { @MainActor in self?.tick() } }
        tick()
    }
    func tick() {
        if !manual {
            if let item = player.nowPlayingItem, let name = item.title {
                let a = item.artist ?? ""
                if title != name || artist != a { cancelTranslation(); title = name; artist = a; lines = []; index = nil; Task { await search() } }
            }
            let p = player.currentPlaybackTime
            if p.isFinite && p >= 0 { position = p }
            playing = player.playbackState == .playing
        } else if playing { position += 0.25 }
        let nextIndex = lines.lastIndex { $0.time <= position + offset }
        if index != nextIndex { index = nextIndex }
        publish()
    }
    func search() async {
        cancelTranslation(); let id = UUID(); requestID = id
        let key = cacheKey
        if let data = UserDefaults.standard.data(forKey: key), let saved = try? JSONDecoder().decode([LyricLine].self, from: data) { lines = saved; status = "저장된 가사"; if autoTranslate { translate() }; return }
        do {
            let result = try await Lyrics.fetch(title: title, artist: artist)
            guard requestID == id, cacheKey == key else { return }
            lines = result; status = result.isEmpty ? "싱크 가사 없음" : "가사 검색 완료"; save(); if autoTranslate { translate() }
        } catch { if requestID == id { status = "검색 실패: 직접 LRC를 등록하세요." } }
    }
    func save() { if let data = try? JSONEncoder().encode(lines) { UserDefaults.standard.set(data, forKey: cacheKey) } }
    func importLRC(_ raw: String) { cancelTranslation(); requestID = UUID(); lines = Lyrics.parse(raw); index = nil; save(); status = "\(lines.count)줄 저장"; if autoTranslate { translate() } }
    func beginActivity() async {
        await endActivity()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { status = "실시간 현황이 비활성화되어 있습니다."; return }
        do {
            activity = try Activity.request(attributes: LyricsActivity(title: title, artist: artist), content: .init(state: state(), staleDate: nil), pushType: nil)
            status = "실시간 현황 시작"; lastKey = ""
        } catch { status = error.localizedDescription }
    }
    func endActivity() async { for a in Activity<LyricsActivity>.activities { await a.end(nil, dismissalPolicy: .immediate) }; activity = nil; lastKey = "" }
    func state() -> LyricsActivity.ContentState {
        let next = index.map { $0 + 1 } ?? 0
        return .init(line: playing ? (current?.text ?? "…") : "일시정지", reading: playing ? (current?.reading ?? "") : "", translation: playing ? (current?.translation ?? "") : "", next: lines.indices.contains(next) ? lines[next].text : "")
    }
    func publish() {
        guard let activity else { return }
        let s = state(); let key = "\(s)"
        guard key != lastKey else { return }; lastKey = key
        Task { await activity.update(.init(state: s, staleDate: nil)) }
    }
}
