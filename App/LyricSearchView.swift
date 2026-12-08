import SwiftUI
struct LyricSearchView: View {
    @EnvironmentObject private var m: Model
    @Environment(\.dismiss) private var dismiss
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
            .sheet(item: $selected) { item in
                NavigationStack {
                    ScrollView { VStack(alignment: .leading, spacing: 10) { Text(item.artistName).foregroundStyle(.secondary); Text(item.hasSync ? "싱크 가사" : "일반 가사 · 싱크 직접 제작 가능").font(.caption); ForEach(Array((item.hasSync ? item.timedLines : item.plainLines).enumerated()), id: \.offset) { row in Text(row.element.text).frame(maxWidth: .infinity, alignment: .leading) } }.padding() }
                    .navigationTitle(item.trackName).toolbar { ToolbarItem(placement: .cancellationAction) { Button("뒤로") { selected = nil } }; ToolbarItem(placement: .confirmationAction) { Button("이 가사 적용") { if m.selectCandidate(item, for: key, revision: revision) { selected = nil; dismiss() } else { selected = nil; message = "재생 곡이 변경되었습니다. 다시 검색하세요." } } } }
                }
            }
        }.onAppear { title = m.title; artist = m.artist; key = m.cacheKey; revision = m.trackRevision; if !title.isEmpty { run() } }.onDisappear { task?.cancel() }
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
