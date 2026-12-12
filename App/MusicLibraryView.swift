import SwiftUI
import MediaPlayer

struct MusicLibraryView: View {
    @EnvironmentObject private var m: Model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("보관함") {
                    NavigationLink {
                        LibrarySongsView(title: "전체 노래", items: m.librarySongs, closeLibrary: { dismiss() })
                    } label: {
                        HStack {
                            Image(systemName: "music.note")
                            Text("전체 노래")
                            Spacer()
                            Text("\(m.librarySongs.count)곡").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    HStack(spacing: 24) {
                        Button("전체 재생") { if m.playSongs(m.librarySongs, shuffle: false) { dismiss() } }
                        Button("셔플") { if m.playSongs(m.librarySongs, shuffle: true) { dismiss() } }
                    }.buttonStyle(.borderless).disabled(m.librarySongs.isEmpty)
                    if !m.libraryStatus.isEmpty { Text(m.libraryStatus).font(.caption).foregroundStyle(.secondary) }
                }
                Section("플레이리스트") {
                    ForEach(m.playlists, id: \.persistentID) { playlist in
                        VStack(alignment: .leading, spacing: 8) {
                            NavigationLink {
                                LibrarySongsView(title: playlist.name ?? "재생목록", items: playlist.items, playlist: playlist, closeLibrary: { dismiss() })
                            } label: {
                                Text(playlist.name ?? "재생목록")
                            }
                            HStack(spacing: 24) {
                                Button("전체 재생") { if m.playPlaylist(playlist, shuffle: false) { dismiss() } }
                                Button("셔플") { if m.playPlaylist(playlist, shuffle: true) { dismiss() } }
                            }.buttonStyle(.borderless).disabled(playlist.items.isEmpty)
                        }
                    }
                }
            }
            .navigationTitle("재생목록")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("닫기") { dismiss() } } }
            .refreshable { m.loadPlaylists() }
        }
        .onAppear { m.loadPlaylists() }
    }
}

private struct LibrarySongsView: View {
    @EnvironmentObject private var m: Model
    let title: String
    let items: [MPMediaItem]
    var playlist: MPMediaPlaylist? = nil
    let closeLibrary: () -> Void
    @State private var search = ""

    private var visibleIndices: [Int] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return items.indices.filter { i in
            query.isEmpty || (items[i].title ?? "").localizedCaseInsensitiveContains(query) || (items[i].artist ?? "").localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        List {
            Section {
                HStack(spacing: 24) {
                    Button("전체 재생") { if m.playSongs(items, shuffle: false, playlist: playlist) { closeLibrary() } }
                    Button("셔플") { if m.playSongs(items, shuffle: true, playlist: playlist) { closeLibrary() } }
                }.buttonStyle(.borderless).disabled(items.isEmpty)
            }
            Section("노래 (\(items.count)곡)") {
                ForEach(visibleIndices, id: \.self) { i in
                    Button {
                        if m.playSongs(items, shuffle: false, startingAt: items[i], playlist: playlist) { closeLibrary() }
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(items[i].title ?? "제목 없음").foregroundStyle(.primary)
                            Text(items[i].artist ?? "가수 정보 없음").font(.caption).foregroundStyle(.secondary)
                        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                if visibleIndices.isEmpty { Text(items.isEmpty ? "노래가 없습니다." : "검색 결과가 없습니다.").foregroundStyle(.secondary) }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: "곡 제목 또는 가수 검색")
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("닫기", action: closeLibrary) } }
    }
}
