import Foundation
import SwiftUI
import MediaPlayer
import ActivityKit
import WidgetKit
import UIKit
@MainActor final class Model: ObservableObject {
    @Published var title = ""
    @Published var artist = ""
    @Published var lines: [LyricLine] = []
    @Published var unsynced = false
    private var stamped: Set<Int> = []
    @Published var index: Int? = nil
    @Published var position: Double = 0
    @Published var offset: Double = 0 { didSet { if !loadingOffset { UserDefaults.standard.set(offset, forKey: "offset:" + cacheKey); LyricBackup.shared.autoSave(cacheKey) } } }
    private var loadingOffset = false
    @Published var playlists: [MPMediaPlaylist] = []
    @Published var librarySongs: [MPMediaItem] = []
    @Published var libraryStatus = ""
    @Published var activePlaylist: MPMediaPlaylist?
    func loadPlaylists() {
        let authorization = MPMediaLibrary.authorizationStatus()
        if authorization == .notDetermined {
            libraryStatus = "음악 보관함 접근 허용 대기 중…"
            MPMediaLibrary.requestAuthorization { [weak self] _ in
                Task { @MainActor in self?.loadPlaylists() }
            }
            return
        }
        guard authorization == .authorized else {
            playlists = []; librarySongs = []
            libraryStatus = "아이폰 설정에서 미디어 및 Apple Music 접근을 허용하세요."
            return
        }
        playlists = MPMediaQuery.playlists().collections?.compactMap { $0 as? MPMediaPlaylist } ?? []
        librarySongs = MPMediaQuery.songs().items ?? []
        libraryStatus = librarySongs.isEmpty ? "보관함에서 조회된 노래가 없습니다." : ""
    }
    @discardableResult
    func playSongs(_ items: [MPMediaItem], shuffle: Bool, startingAt item: MPMediaItem? = nil, playlist: MPMediaPlaylist? = nil) -> Bool {
        guard !items.isEmpty else { return false }
        manual = false; activePlaylist = playlist
        let collection = MPMediaItemCollection(items: items)
        if let item {
            let descriptor = MPMusicPlayerMediaItemQueueDescriptor(itemCollection: collection)
            descriptor.startItem = item
            player.setQueue(with: descriptor)
        } else {
            player.setQueue(with: collection)
        }
        player.shuffleMode = shuffle ? .songs : .off
        player.play()
        return true
    }
    @discardableResult
    func playPlaylist(_ list: MPMediaPlaylist, shuffle: Bool) -> Bool {
        playSongs(list.items, shuffle: shuffle, playlist: list)
    }
    func togglePlayback() { if manual { playing.toggle() } else if player.playbackState == .playing { player.pause() } else { player.play() }; tick() }
    func previous() { if !manual { player.skipToPreviousItem(); tick() } }
    func next() { if !manual { player.skipToNextItem(); tick() } }
    func seekToLyric(_ i: Int) {
        guard !unsynced, lines.indices.contains(i) else { return }
        let target = max(0, lines[i].time - offset)
        guard target.isFinite else { return }
        if manual {
            position = target
        } else {
            guard let item = player.nowPlayingItem else { return }
            let duration = item.playbackDuration
            let bounded = duration.isFinite && duration > 0 ? min(target, duration) : target
            player.currentPlaybackTime = bounded
            position = bounded
        }
        index = lines.lastIndex { $0.time <= position + offset + 0.0001 }
        publish()
    }
    func stamp(_ i: Int) { guard lines.indices.contains(i) else { return }; let now = manual ? position : player.currentPlaybackTime; guard now.isFinite else { return }; lines[i].time = max(0, now + offset); stamped.insert(i) }
    func saveTiming() { if unsynced && stamped.count != lines.count { status = "모든 가사 줄의 싱크를 지정하세요 (\(stamped.count)/\(lines.count))"; return }; unsynced = false; cancelTranslation(); lines.sort { $0.time < $1.time }; save(); if autoTranslate { translate() } }
    func importPlain(_ text: String) { searchTask?.cancel(); cancelTranslation(); requestID = UUID(); unsynced = true; stamped = []; index = nil; lines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.map { LyricLine(time: 0, text: $0) }; status = "일반 가사: 터치 싱크 제작 필요"; save(); if autoTranslate { translate() } }
    func selectCandidate(_ candidate: LyricCandidate, for key: String, revision: UUID) -> Bool {
        guard cacheKey == key, trackRevision == revision else { return false }
        searchTask?.cancel(); cancelTranslation(); requestID = UUID(); stamped = []; index = nil
        let timed = candidate.timedLines
        unsynced = timed.isEmpty; lines = unsynced ? candidate.plainLines : timed
        status = unsynced ? "일반 가사: 터치 싱크 제작 필요" : "선택한 싱크 가사 적용 완료"
        save(); if autoTranslate { translate() }; publish(); return true
    }

    var savedKeys: [String] { UserDefaults.standard.dictionaryRepresentation().keys.filter { $0.hasPrefix("lyrics:") || $0.hasPrefix("lyricsID:") }.sorted() }
    func deleteSaved(_ key: String) { for prefix in ["", "unsynced:", "offset:", "label:"] { UserDefaults.standard.removeObject(forKey: prefix + key) }; objectWillChange.send() }
    @Published var status = "Apple Music을 재생하거나 직접 검색하세요."
    @Published var playing = false
    @Published var manual = false
    @Published var autoTranslate = UserDefaults.standard.object(forKey: "autoTranslate") as? Bool ?? true { didSet { UserDefaults.standard.set(autoTranslate, forKey: "autoTranslate") } }
    @Published var geminiModel = UserDefaults.standard.string(forKey: "geminiModel") ?? "gemini-3.5-flash-lite" { didSet { UserDefaults.standard.set(geminiModel, forKey: "geminiModel") } }
    @Published var apiKey = APIKey.load()
    @Published var translating = false
    @Published var translationStatus = ""
    private var translationTask: Task<Void, Never>?
    private var translationID = UUID()
    func cancelTranslation() { translationTask?.cancel(); translationTask = nil; translationID = UUID(); translating = false; translationStatus = "" }
    func saveAPIKey() { translationStatus = APIKey.save(apiKey.trimmingCharacters(in: .whitespacesAndNewlines)) ? "API 키 저장 완료" : "API 키 저장 실패" }
    func translate(force: Bool = false) {
        guard !lines.isEmpty else { return }
        guard !translating else { return }
        let indices = lines.indices.filter { lines[$0].needsTranslation && (force || !lines[$0].translationComplete) }
        guard !indices.isEmpty else { translationStatus = lines.contains(where: { $0.needsTranslation }) ? "저장된 발음·번역 사용" : "한국어 가사 · 원문 표시"; return }
        guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { translationStatus = "설정에서 Gemini API 키를 입력하세요."; return }
        cancelTranslation()
        let id = translationID, key = cacheKey, snapshot = lines, selected = indices.map { lines[$0] }, secret = apiKey.trimmingCharacters(in: .whitespacesAndNewlines), model = geminiModel
        translating = true; translationStatus = "발음·번역 생성 중 (\(selected.count)줄)"
        translationTask = Task {
            defer { if translationID == id { translating = false; translationTask = nil } }
            var pending = Array(selected.indices)
            var completed = Set<Int>()
            var lastError = "응답 누락"
            for pass in 0..<3 {
                if pending.isEmpty { break }
                let batchSize = pass == 0 ? 12 : 6
                let batches = stride(from: 0, to: pending.count, by: batchSize).map { Array(pending[$0..<min($0 + batchSize, pending.count)]) }
                for batch in batches {
                    guard !Task.isCancelled, translationID == id, cacheKey == key else { return }
                    translationStatus = "발음·번역 \(completed.count)/\(selected.count)줄 · \(pass == 0 ? "생성 중" : "누락 재시도")"
                    do {
                        let rows = try await Translation.generate(batch.map { selected[$0] }, key: secret, model: model)
                        guard !Task.isCancelled, translationID == id, cacheKey == key, lines.count == snapshot.count, zip(lines, snapshot).allSatisfy({ $0.0.text == $0.1.text }) else { return }
                        for row in rows where batch.indices.contains(row.id) {
                            let j = batch[row.id], i = indices[j]
                            if force || lines[i].reading.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { lines[i].reading = row.reading }
                            if force || lines[i].translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { lines[i].translation = row.translation }
                            if lines[i].translationComplete { completed.insert(j) }
                        }
                        save(); publish()
                    } catch {
                        guard !Task.isCancelled, translationID == id else { return }
                        lastError = error.localizedDescription
                        if lastError.contains("HTTP 429") || lastError.contains("HTTP 401") || lastError.contains("HTTP 403") || lastError.contains("HTTP 400") || lastError.contains("HTTP 404") {
                            translationStatus = "\(completed.count)/\(selected.count)줄 완료 · \(lastError)"; return
                        }
                    }
                }
                pending = pending.filter { !completed.contains($0) }
            }
            guard !Task.isCancelled, translationID == id, cacheKey == key else { return }
            translationStatus = pending.isEmpty ? "발음·번역 완료 (\(completed.count)/\(selected.count)줄)" : "\(completed.count)/\(selected.count)줄 완료 · \(pending.count)줄 미완료 (\(lastError))"
            publish()
        }
    }
    private let player = MPMusicPlayerController.systemMusicPlayer
    private var timer: Timer?
    private var songObserver: NSObjectProtocol?
    private var stateObserver: NSObjectProtocol?
    private var searchTask: Task<Void, Never>?
    private var trackIdentity: String?
    private var stableSongID: String?
    private var wasManual = false
    @Published private(set) var trackRevision = UUID()
    private var activity: Activity<LyricsActivity>?
    @Published var activityStatus = "실시간 현황 대기"
    @Published var widgetStatus = "공유 저장소 확인 대기"
    @Published var autoActivity = UserDefaults.standard.object(forKey: "autoActivity") as? Bool ?? true { didSet { UserDefaults.standard.set(autoActivity, forKey: "autoActivity"); if !autoActivity { Task { await endActivity() } } else { lastActivityAttempt = .distantPast } } }
    private var activityStarting = false
    private var lastActivityAttempt = Date.distantPast
    private var lastTimelineSignature = ""
    private var lastTimelinePosition: Double = 0
    private var lastTimelineDate = Date.distantPast
    private var activityUpdateTask: Task<Void, Never>?
    private var lastKey = ""
    private var requestID = UUID()
    var current: LyricLine? { index.flatMap { lines.indices.contains($0) ? lines[$0] : nil } }
    var legacyKey: String { "lyrics:" + artist + ":" + title }
    var cacheKey: String { !manual ? (stableSongID.map { "lyricsID:" + $0 } ?? legacyKey) : legacyKey }
    private func savedLabel(_ key: String) -> String { UserDefaults.standard.string(forKey: "label:" + key) ?? key }
    func labelForSaved(_ key: String) -> String { key.hasPrefix("lyricsID:") ? savedLabel(key) : String(key.dropFirst(7)) }
    func start() {
        guard timer == nil else { return }
        player.beginGeneratingPlaybackNotifications()
        songObserver = NotificationCenter.default.addObserver(forName: .MPMusicPlayerControllerNowPlayingItemDidChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        stateObserver = NotificationCenter.default.addObserver(forName: .MPMusicPlayerControllerPlaybackStateDidChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        MPMediaLibrary.requestAuthorization { [weak self] _ in Task { @MainActor in self?.tick() } }
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in Task { @MainActor in self?.tick() } }
        tick()
    }
    func tick() {
        if !manual {
            if wasManual { trackIdentity = nil; wasManual = false }
            if let item = player.nowPlayingItem, let name = item.title {
                let a = item.artist ?? ""
                let identity = "\(item.persistentID)|\(item.playbackStoreID)|\(name)|\(a)|\(item.albumTitle ?? "")"
                if trackIdentity != identity || title != name || artist != a {
                    searchTask?.cancel(); cancelTranslation(); requestID = UUID()
                    trackIdentity = identity
                    let storeID = item.playbackStoreID
                    stableSongID = !storeID.isEmpty && storeID != "0" ? "store:" + storeID : (item.persistentID != 0 ? "local:" + String(item.persistentID) : nil)
                    title = name; artist = a
                    lines = []; unsynced = false; stamped = []; index = nil; position = 0; trackRevision = UUID()
                    status = "새 곡 가사 검색 중…"
                    searchTask = Task { await search() }
                }
            } else if trackIdentity != nil && player.playbackState == .stopped {
                searchTask?.cancel(); cancelTranslation(); requestID = UUID()
                trackIdentity = nil; stableSongID = nil; title = ""; artist = ""; lines = []; unsynced = false; stamped = []; index = nil; position = 0
                trackRevision = UUID(); status = "재생 중인 곡 없음"
            }
            let p = player.currentPlaybackTime
            if p.isFinite && p >= 0 { position = p }
            playing = player.playbackState == .playing
        } else { wasManual = true; if playing { position += 0.25 } }
        let nextIndex = unsynced ? nil : lines.lastIndex { $0.time <= position + offset }
        if index != nextIndex { index = nextIndex }
        publish()
    }
    func search() async {
        guard !Task.isCancelled else { return }; cancelTranslation(); let id = UUID(); requestID = id
        let key = cacheKey
        let defaults = UserDefaults.standard
        let source = defaults.data(forKey: key) != nil ? key : legacyKey
        loadingOffset = true; offset = defaults.double(forKey: "offset:" + source); loadingOffset = false
        if let data = defaults.data(forKey: source), let saved = try? JSONDecoder().decode([LyricLine].self, from: data), !saved.isEmpty {
            lines = saved; unsynced = defaults.bool(forKey: "unsynced:" + source); stamped = []
            status = unsynced ? "일반 가사: 터치 싱크 제작 필요" : "저장된 가사"
            if source != key { save(); defaults.set(offset, forKey: "offset:" + key) }
            if autoTranslate { translate() }; publish(); return
        }
        if let entry = LyricBackup.shared.match(key: key, legacy: legacyKey, label: artist + " · " + title) {
            if applyImported(entry.lines, unsynced: entry.unsynced, offset: entry.offset, key: key, revision: trackRevision) { return }
        }
        do {
            let result = try await Lyrics.fetch(title: title, artist: artist)
            guard !Task.isCancelled, requestID == id, cacheKey == key else { return }
            unsynced = false; lines = result; status = result.isEmpty ? "싱크 가사 없음" : "가사 검색 완료"; if !result.isEmpty { save(); if autoTranslate { translate() } }
        } catch { if !Task.isCancelled && requestID == id { status = "자동 검색 실패: 가사 검색에서 직접 선택하세요." } }
    }
    func save() {
        guard !title.isEmpty, !lines.isEmpty else { return }
        let defaults = UserDefaults.standard
        if let data = try? JSONEncoder().encode(lines) {
            defaults.set(data, forKey: cacheKey)
            defaults.set(unsynced, forKey: "unsynced:" + cacheKey)
            defaults.set(artist + " · " + title, forKey: "label:" + cacheKey)
            LyricBackup.shared.autoSave(cacheKey)
        }
    }
    @discardableResult
    func applyImported(_ imported: [LyricLine], unsynced: Bool, offset newOffset: Double, key: String, revision: UUID) -> Bool {
        guard cacheKey == key, trackRevision == revision, !title.isEmpty, !imported.isEmpty else { return false }
        searchTask?.cancel(); cancelTranslation(); requestID = UUID()
        self.unsynced = unsynced; stamped = []; lines = imported; index = nil
        loadingOffset = true; offset = newOffset; loadingOffset = false
        UserDefaults.standard.set(offset, forKey: "offset:" + key)
        save(); status = "가사 불러오기 완료 · \(lines.count)줄"
        if autoTranslate { translate() }; publish(); return true
    }
    func applySaved(_ source: String) -> Bool {
        let defaults = UserDefaults.standard
        guard let data = defaults.data(forKey: source), let imported = try? JSONDecoder().decode([LyricLine].self, from: data) else { return false }
        return applyImported(imported, unsynced: defaults.bool(forKey: "unsynced:" + source), offset: defaults.double(forKey: "offset:" + source), key: cacheKey, revision: trackRevision)
    }
    func importLRC(_ raw: String) { cancelTranslation(); requestID = UUID(); unsynced = false; stamped = []; lines = Lyrics.parse(raw); index = nil; save(); status = "\(lines.count)줄 저장"; if autoTranslate { translate() } }
    func beginActivity() async {
        guard !activityStarting else { return }
        guard UIApplication.shared.applicationState == .active else { activityStatus = "앱을 열고 실시간 현황을 시작하세요"; return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { activityStatus = "실시간 현황 권한 꺼짐: 아이폰 설정 확인"; return }
        guard !title.isEmpty else { activityStatus = "음악을 먼저 재생하세요"; return }
        activityStarting = true; lastActivityAttempt = Date()
        defer { activityStarting = false }
        if let existing = Activity<LyricsActivity>.activities.first(where: { $0.activityState == .active || $0.activityState == .stale }) {
            activity = existing; lastKey = ""; activityStatus = "실시간 현황 연결됨"; publish(); return
        }
        do {
            activity = try Activity.request(attributes: LyricsActivity(title: title, artist: artist), content: .init(state: state(), staleDate: nil), pushType: nil)
            activityStatus = "실시간 현황 시작 성공"; lastKey = ""
            publish()
        } catch { activityStatus = "시작 실패: \(String(describing: error)) / \(error.localizedDescription)" }
    }
    func endActivity() async {
        activityUpdateTask?.cancel(); activityUpdateTask = nil
        activity = nil; lastKey = ""
        for a in Activity<LyricsActivity>.activities { await a.end(nil, dismissalPolicy: .immediate) }
        activityStatus = "실시간 현황 종료"
    }
    func refreshPresentation() {
        lastSnapshot = nil; lastTimelineSignature = ""; lastTimelineDate = .distantPast
        lastActivityAttempt = .distantPast; tick()
    }
    func state() -> LyricsActivity.ContentState {
        let next = index.map { $0 + 1 } ?? 0
        return .init(title: title, artist: artist, line: playing ? (current?.text ?? "…") : "", reading: playing ? (current?.displayReading ?? "") : "", translation: playing ? (current?.displayTranslation ?? "") : "", next: lines.indices.contains(next) ? lines[next].text : "")
    }
    private var lastSnapshot: WidgetSnapshot?
    private var lastWidgetReload = Date.distantPast
    func publish() {
        let s = state()
        let snapshot = WidgetSnapshot(title: s.title, line: s.line, reading: s.reading, translation: s.translation)
        let now = Date()
        let signature = "\(trackRevision)|\(playing)|\(offset)|\(unsynced)|\(lines.hashValueForWidget)"
        let expected = lastTimelinePosition + (playing ? now.timeIntervalSince(lastTimelineDate) : 0)
        let timelineChanged = signature != lastTimelineSignature || abs(position - expected) > 3 || now.timeIntervalSince(lastTimelineDate) > 120
        if snapshot != lastSnapshot || timelineChanged {
            var future: [WidgetFrame] = []
            if playing && !unsynced {
                for line in lines where line.time - offset > position && line.time - offset - position <= 180 {
                    future.append(.init(date: now.addingTimeInterval(line.time - offset - position), snapshot: .init(title: title, line: line.text, reading: line.displayReading, translation: line.displayTranslation)))
                    if future.count >= 40 { break }
                }
            }
            widgetStatus = snapshot.saveStatus(future: future.sorted { $0.date < $1.date })
            lastSnapshot = snapshot
            if timelineChanged || now.timeIntervalSince(lastWidgetReload) > 120 {
                WidgetCenter.shared.reloadTimelines(ofKind: "MiniLyricsSmall")
                lastWidgetReload = now; lastTimelineSignature = signature; lastTimelineDate = now; lastTimelinePosition = position
            }
        }
        if let a = activity, a.activityState == .ended || a.activityState == .dismissed { activity = nil; lastKey = "" }
        if activity == nil, autoActivity, playing, !title.isEmpty, !activityStarting, UIApplication.shared.applicationState == .active, now.timeIntervalSince(lastActivityAttempt) > 30 {
            lastActivityAttempt = now
            Task { await beginActivity() }
        }
        guard let activity else { return }
        let key = "\(s)"
        guard key != lastKey else { return }; lastKey = key
        activityUpdateTask?.cancel()
        activityUpdateTask = Task { if !Task.isCancelled { await activity.update(.init(state: s, staleDate: nil)) } }
    }
}
private extension Array where Element == LyricLine {
    var hashValueForWidget: Int {
        var h = Hasher(); h.combine(count)
        for line in self { h.combine(line.time); h.combine(line.text); h.combine(line.reading); h.combine(line.translation) }
        return h.finalize()
    }
}
