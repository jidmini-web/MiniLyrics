import SwiftUI
import UniformTypeIdentifiers
struct LyricSearchView: View {
    @EnvironmentObject private var m: Model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var pasted = ""
    @State private var title = ""
    @State private var artist = ""
    @State private var results: [LyricCandidate] = []
    @State private var selected: LyricCandidate?
    @State private var message = ""
    @State private var busy = false
    @State private var task: Task<Void, Never>?
    @State private var generation = UUID()
    @State private var key = ""
    @State private var revision = UUID()
    @State private var picking = false
    @State private var importedText = ""
    @State private var importedName = ""
    @State private var importConfirm = false
    var body: some View {
        NavigationStack {
            List {
                Section("검색할 곡") {
                    TextField("곡 제목 또는 검색어", text: $title).autocorrectionDisabled()
                    TextField("가수 (선택)", text: $artist).autocorrectionDisabled()
                    Button("가사 검색") { run() }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if !artist.isEmpty { Button("제목만 검색") { artist = ""; run() } }
                    if busy { ProgressView() }
                    if !message.isEmpty { Text(message).font(.caption) }
                }
                Section("내 가사 불러오기") {
                    Button("LRC 파일 불러오기") { key = m.cacheKey; revision = m.trackRevision; picking = true }.disabled(m.title.isEmpty)
                    Button("지정 폴더에서 현재 곡 찾기") {
                        if let entry = LyricBackup.shared.match(key: m.cacheKey, legacy: m.legacyKey, label: m.artist + " · " + m.title), m.applyImported(entry.lines, unsynced: entry.unsynced, offset: entry.offset, key: m.cacheKey, revision: m.trackRevision) { dismiss() }
                        else { message = "지정 폴더에서 일치하는 가사를 찾지 못했습니다." }
                    }.disabled(m.title.isEmpty)
                    NavigationLink("저장된 가사 선택") { SavedLyricsView().environmentObject(m) }
                }
                Section("외부 가사 검색 / 가져오기") {
                    Button("Google에서 가사 검색") { externalSearch("www.google.com", "/search", "q", "lyrics 歌詞 가사") }
                    Button("Google에서 일본 가사 사이트 검색") { externalSearch("www.google.com", "/search", "q", "歌詞 site:uta-net.com") }
                    Text("외부 페이지에서 가사를 복사해 아래에 붙여넣으세요. 자동 추출은 지원하지 않습니다.").font(.caption)
                    TextEditor(text: $pasted).frame(minHeight: 120)
                    Button("일반 가사로 적용") {
                        guard key == m.cacheKey, revision == m.trackRevision else { message = "재생 곡이 변경되었습니다. 다시 검색하세요."; return }
                        m.importPlain(pasted); dismiss()
                    }.disabled(pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || m.title.isEmpty)
                }
                Section("검색 결과 · \(results.count)개") {
                    ForEach(results) { item in
                        Button { selected = item } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                HStack { Text(item.trackName).font(.headline); Spacer(); Text(item.hasSync ? "싱크 있음" : "일반 가사").font(.caption).foregroundStyle(item.hasSync ? Color.green : Color.orange) }
                                Text(item.artistName).font(.subheadline)
                                Text(item.albumName ?? "").font(.caption).foregroundStyle(.secondary)
                                if let duration = item.duration, duration.isFinite, duration >= 0, duration < 86400 { Text(String(format: "%d:%02d", Int(duration)/60, Int(duration)%60)).font(.caption) }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }.buttonStyle(.plain)
                    }
                }
            }.navigationTitle("가사 검색").toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } } }
            .fileImporter(isPresented: $picking, allowedContentTypes: [UTType(filenameExtension: "lrc") ?? .data, .plainText], allowsMultipleSelection: false) { result in
                do {
                    guard let url = try result.get().first else { return }
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let data = try Data(contentsOf: url)
                    guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16), !Lyrics.parse(text).isEmpty else { message = "유효한 싱크 가사가 없습니다. UTF-8 LRC 파일을 선택하세요."; return }
                    importedText = text; importedName = url.lastPathComponent; importConfirm = true
                } catch { message = "파일 불러오기 실패: \(error.localizedDescription)" }
            }
            .alert("현재 곡에 LRC 적용", isPresented: $importConfirm) {
                Button("적용") {
                    if m.applyImported(Lyrics.parse(importedText), unsynced: false, offset: Lyrics.fileOffset(importedText), key: key, revision: revision) { dismiss() }
                    else { message = "재생 곡이 변경되었거나 가사가 비어 있습니다." }
                }
                Button("취소", role: .cancel) { }
            } message: { Text(importedName + " → " + m.title + " · 기존 가사를 교체합니다.") }
            .sheet(item: $selected) { item in
                NavigationStack {
                    ScrollView { VStack(alignment: .leading, spacing: 10) { Text(item.artistName).foregroundStyle(.secondary); Text(item.hasSync ? "싱크 가사" : "일반 가사 · 싱크 직접 제작 가능").font(.caption); ForEach(Array((item.hasSync ? item.timedLines : item.plainLines).enumerated()), id: \.offset) { row in Text(row.element.text).frame(maxWidth: .infinity, alignment: .leading) } }.padding() }
                    .navigationTitle(item.trackName).toolbar { ToolbarItem(placement: .cancellationAction) { Button("뒤로") { selected = nil } }; ToolbarItem(placement: .confirmationAction) { Button("이 가사 적용") { if m.selectCandidate(item, for: key, revision: revision) { selected = nil; dismiss() } else { selected = nil; message = "재생 곡이 변경되었습니다. 다시 검색하세요." } } } }
                }
            }
        }.onAppear { title = m.title; artist = m.artist; key = m.cacheKey; revision = m.trackRevision; if !title.isEmpty { run() } }.onDisappear { task?.cancel() }
    }
    private func externalSearch(_ host: String, _ path: String, _ parameter: String, _ suffix: String) {
        var parts = URLComponents(); parts.scheme = "https"; parts.host = host; parts.path = path
        parts.queryItems = [.init(name: parameter, value: title + " " + artist + " " + suffix)]
        if let url = parts.url { openURL(url) }
    }
    private func run() {
        task?.cancel(); let token = UUID(); generation = token; key = m.cacheKey; revision = m.trackRevision
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines), a = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }; busy = true; results = []; message = ""
        task = Task { @MainActor in
            defer { if generation == token { busy = false } }
            do {
                var found = try await Lyrics.candidates(title: t, artist: a)
                if found.isEmpty && !a.isEmpty { found = try await Lyrics.candidates(title: t, artist: "") }
                guard !Task.isCancelled, generation == token else { return }
                results = found.filter { $0.hasSync } + found.filter { !$0.hasSync }
                message = results.isEmpty ? "검색 결과 없음. 제목이나 가수명을 바꿔 보세요." : "가사를 눌러 미리 보고 적용하세요."
            } catch { if !Task.isCancelled && generation == token { message = "검색 실패: \(error.localizedDescription)" } }
        }
    }
}
