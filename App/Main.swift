import SwiftUI
import UIKit
import MediaPlayer
@main struct DynamicLyricsKRApp: App {
    @StateObject private var model = Model()
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene { WindowGroup { ContentView().environmentObject(model).onAppear { model.start() }.onChange(of: scenePhase) { _, phase in if phase == .active { model.refreshPresentation() } } } }
}
struct ContentView: View {
    @EnvironmentObject var m: Model
    @State private var raw = ""
    @State private var settings = false
    @State private var library = false
    @State private var lyricSearch = false
    @AppStorage("scrollLyrics") private var scrollLyrics = true
    @AppStorage("keepAwake") private var keepAwake = true
    @AppStorage("originalSize") private var originalSize = 34.0
    @AppStorage("readingSize") private var readingSize = 24.0
    @AppStorage("translationSize") private var translationSize = 24.0
    @AppStorage("showControlsV13") private var showControls = true
    var body: some View {
        GeometryReader { g in
            if g.size.width > g.size.height {
                landscapeView
            } else {
            VStack(spacing: 12) {
                HStack { VStack(alignment: .leading) { Text(m.title.isEmpty ? "MiniLyrics" : m.title).font(.headline); Text(m.artist).font(.caption).foregroundStyle(.secondary) }; Spacer(); Button { lyricSearch = true } label: { Image(systemName: "magnifyingglass").accessibilityLabel("가사 검색") }; Button { library = true } label: { Image(systemName: "music.note.list") }; Button { settings = true } label: { Image(systemName: "gearshape") } }
                Spacer()
                if m.unsynced && !m.lines.isEmpty {
                    Text("일반 가사 · 싱크 미설정").font(.caption).foregroundStyle(.orange)
                    ScrollView { VStack(spacing: 18) { ForEach(m.lines.indices, id: \.self) { i in VStack { Text(m.lines[i].text).font(.system(size: originalSize)); if !m.lines[i].displayReading.isEmpty { Text(m.lines[i].displayReading).foregroundStyle(.cyan) }; if !m.lines[i].displayTranslation.isEmpty { Text(m.lines[i].displayTranslation) } } } } }
                } else if m.playing {
                    if scrollLyrics && !m.lines.isEmpty {
                        ScrollViewReader { proxy in
                            ScrollView {
                                VStack(spacing: 24) {
                                    ForEach(m.lines.indices, id: \.self) { i in
                                        Button { m.seekToLyric(i) } label: {
                                        VStack(spacing: 5) {
                                            Text(m.lines[i].text).font(.system(size: originalSize, weight: .bold))
                                            if !m.lines[i].displayReading.isEmpty { Text(m.lines[i].displayReading).font(.system(size: readingSize)).foregroundStyle(.cyan) }
                                            if !m.lines[i].displayTranslation.isEmpty { Text(m.lines[i].displayTranslation).font(.system(size: translationSize)) }
                                        }.frame(maxWidth: .infinity).contentShape(Rectangle())
                                        }.buttonStyle(.plain).opacity(m.index == i ? 1 : 0.28).id(i)
                                        .accessibilityHint("이 가사의 재생 위치로 이동")
                                    }
                                }.frame(maxWidth: .infinity).padding(.vertical, 24)
                            }.onChange(of: m.index) { _, value in if let value { withAnimation(.easeInOut(duration: 0.25)) { proxy.scrollTo(value, anchor: .center) } } }
                            .onAppear { if let i = m.index { proxy.scrollTo(i, anchor: .center) } }
                            .onChange(of: m.trackRevision) { _, _ in if !m.unsynced, let i = m.index { proxy.scrollTo(i, anchor: .center) } else { proxy.scrollTo(0, anchor: .top) } }
                        }
                    } else {
                    Text(m.current?.text ?? "…").font(.system(size: g.size.width > g.size.height ? originalSize * 1.2 : originalSize, weight: .bold))
                    if let line = m.current, !line.displayReading.isEmpty { Text(line.displayReading).font(.system(size: readingSize)).foregroundStyle(.cyan) }
                    if let line = m.current, !line.displayTranslation.isEmpty { Text(line.displayTranslation).font(.system(size: translationSize)).foregroundStyle(.white) }
                    }

                } else { Color.clear.frame(height: 1) }
                Spacer()
                if showControls { HStack(spacing: 30) { Button { m.previous() } label: { Image(systemName: "backward.end.fill").frame(minWidth: 44, minHeight: 44).accessibilityLabel("이전 곡") }; Button { m.togglePlayback() } label: { Image(systemName: m.playing ? "pause.fill" : "play.fill").frame(minWidth: 44, minHeight: 44).accessibilityLabel(m.playing ? "일시정지" : "재생") }; Button { m.next() } label: { Image(systemName: "forward.end.fill").frame(minWidth: 44, minHeight: 44).accessibilityLabel("다음 곡") } } }
                if m.lines.isEmpty { Text(m.status).font(.caption).foregroundStyle(.secondary) }
                if !m.translationStatus.isEmpty { Text(m.translationStatus).font(.caption).foregroundStyle(.secondary) }
                HStack { Button(m.translating ? "번역 취소" : "발음·번역") { if m.translating { m.cancelTranslation() } else { m.translate() } }; Spacer(); Button("재번역") { m.translate(force: true) }.disabled(m.translating || m.lines.isEmpty) }.font(.caption)
                HStack { Text(String(format: "%.1fs", m.position)); Spacer(); Button("실시간 현황") { Task { await m.beginActivity() } } }
            }.multilineTextAlignment(.center).padding().frame(maxWidth: .infinity,maxHeight: .infinity).background(.black).foregroundStyle(.white)
            }
        }.onAppear { UIApplication.shared.isIdleTimerDisabled = keepAwake }.onChange(of: keepAwake) { _, value in UIApplication.shared.isIdleTimerDisabled = value }.onDisappear { UIApplication.shared.isIdleTimerDisabled = false }.preferredColorScheme(.dark).sheet(isPresented: $lyricSearch) { LyricSearchView().environmentObject(m) }.sheet(isPresented: $library) { MusicLibraryView().environmentObject(m) }.sheet(isPresented: $settings) {
            NavigationStack { Form {
                Section("화면") { Toggle("전체 가사 자동 스크롤", isOn: $scrollLyrics); Toggle("자동 잠금 방지", isOn: $keepAwake); Toggle("재생 버튼 표시", isOn: $showControls); Slider(value: $originalSize, in: 18...64) { Text("원문 크기") }; Slider(value: $readingSize, in: 12...48) { Text("발음 크기") }; Slider(value: $translationSize, in: 12...48) { Text("번역 크기") } }
                Section("음악") { Toggle("수동 재생 / 테스트", isOn: $m.manual); TextField("곡 제목", text: $m.title); TextField("가수", text: $m.artist); Button("가사 검색") { settings = false; lyricSearch = true }; if m.manual { Button(m.playing ? "정지" : "재생") { m.playing.toggle() }; Button("처음부터") { m.position = 0 } }; Text(m.status) }
                Section("자동 발음 / 번역 (Gemini)") {
                    Toggle("자동 생성", isOn: $m.autoTranslate)
                    SecureField("Gemini API 키", text: $m.apiKey).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Menu("모델 선택") { Button("3.5 Flash-Lite") { m.geminiModel = "gemini-3.5-flash-lite" }; Button("3.8 Flash") { m.geminiModel = "gemini-3.8-flash" } }; TextField("모델 ID", text: $m.geminiModel).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("API 키 저장") { m.saveAPIKey(); if m.autoTranslate { m.translate() } }
                    Button("누락된 발음·번역 생성") { m.translate() }.disabled(m.translating)
                    Button("전체 재번역") { m.translate(force: true) }.disabled(m.translating)
                    Text("자동 생성 시 가사 원문이 Google Gemini API로 전송됩니다. API 사용료와 제한은 계정에 따라 다릅니다.").font(.caption)
                    Text(m.translationStatus).font(.caption)
                }
                Section("싱크 보정") { Stepper(String(format: "%+.2f초", m.offset), value: $m.offset, in: -10...10, step: 0.25) }
                Section("LRC 직접 등록: 원문 | 발음 | 번역") { TextEditor(text: $raw).frame(minHeight: 120); Button("등록 및 저장") { m.importLRC(raw) }; Button("일반 가사 가져오기") { m.importPlain(raw) } }
                Section("싱크 제작") { NavigationLink("원터치 싱크 제작") { SyncEditor().environmentObject(m) }.disabled(m.lines.isEmpty) }
                LyricBackupSettings()
                Section { NavigationLink("저장된 가사 관리 (\(m.savedKeys.count)곡)") { SavedLyricsView().environmentObject(m) } }
                Section("발음 / 번역 편집") { ForEach(m.lines.indices, id: \.self) { i in VStack(alignment: .leading) { Text(m.lines[i].text); TextField("한글 발음", text: $m.lines[i].reading); TextField("한국어 번역", text: $m.lines[i].translation) } }; Button("편집 저장") { m.save() } }
                Section("위젯 / 잠금화면 진단") {
                    Toggle("실시간 현황 자동 시작", isOn: $m.autoActivity)
                    Text(m.activityStatus).font(.caption)
                    Text(m.widgetStatus).font(.caption)
                    Button("위젯 다시 갱신") { m.refreshPresentation() }
                    Button("실시간 현황 시작") { Task { await m.beginActivity() } }
                    Button("실시간 현황 종료") { m.autoActivity = false; Task { await m.endActivity() } }
                }
            }.navigationTitle("설정").toolbar { ToolbarItem(placement: .confirmationAction) { Button("완료") { settings = false } } } }
        }
    }
    private var landscapeAnchor: UnitPoint {
        let hasSupplemental = m.lines.contains { !$0.displayReading.isEmpty || !$0.displayTranslation.isEmpty }
        return hasSupplemental ? UnitPoint(x: 0.5, y: 0.34) : .center
    }
    private var landscapeVerticalPadding: CGFloat {
        let hasSupplemental = m.lines.contains { !$0.displayReading.isEmpty || !$0.displayTranslation.isEmpty }
        return hasSupplemental ? 90 : 140
    }
    private var landscapeView: some View {
        VStack(spacing: 4) {
            HStack(spacing: 12) {
                Text(m.title.isEmpty ? "MiniLyrics" : m.title).font(.subheadline.bold()).lineLimit(1)
                Text(m.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 4)
                Button { lyricSearch = true } label: { Image(systemName: "magnifyingglass").accessibilityLabel("가사 검색") }
                Button { library = true } label: { Image(systemName: "music.note.list").accessibilityLabel("재생목록") }
                Button { settings = true } label: { Image(systemName: "gearshape").accessibilityLabel("설정") }
            }.frame(minHeight: 32)
            GeometryReader { area in
                if !m.lines.isEmpty && (m.playing || m.unsynced) {
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(spacing: 9) {
                                ForEach(m.lines.indices, id: \.self) { i in
                                    Button { if !m.unsynced { m.seekToLyric(i) } } label: {
                                        VStack(spacing: 2) {
                                            Text(m.lines[i].text).font(.system(size: originalSize, weight: .bold))
                                            if !m.lines[i].displayReading.isEmpty { Text(m.lines[i].displayReading).font(.system(size: readingSize)).foregroundStyle(.cyan) }
                                            if !m.lines[i].displayTranslation.isEmpty { Text(m.lines[i].displayTranslation).font(.system(size: translationSize)) }
                                        }
                                        .frame(maxWidth: .infinity)
                                        .contentShape(Rectangle())
                                    }.buttonStyle(.plain)
                                    .opacity(m.unsynced || m.index == i ? 1 : 0.55)
                                    .id(i)
                                }
                            }.padding(.vertical, 4)
                            .padding(.vertical, landscapeVerticalPadding)
                        }
                        .onAppear { if !m.unsynced, let i = m.index { proxy.scrollTo(i, anchor: landscapeAnchor) } }
                        .onChange(of: m.index) { _, i in
                            if !m.unsynced, let i { withAnimation(.easeInOut(duration: 0.22)) { proxy.scrollTo(i, anchor: landscapeAnchor) } }
                        }
                        .onChange(of: m.trackRevision) { _, _ in if !m.unsynced, let i = m.index { proxy.scrollTo(i, anchor: landscapeAnchor) } else { proxy.scrollTo(0, anchor: .top) } }
                    }
                } else if m.playing {
                    Text(m.status).font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else { Color.clear }
            }
            HStack(spacing: 12) {
                if showControls {
                    Button { m.previous() } label: { Image(systemName: "backward.end.fill").frame(width: 44, height: 44).accessibilityLabel("이전 곡") }
                    Button { m.togglePlayback() } label: { Image(systemName: m.playing ? "pause.fill" : "play.fill").frame(width: 44, height: 44).accessibilityLabel(m.playing ? "일시정지" : "재생") }
                    Button { m.next() } label: { Image(systemName: "forward.end.fill").frame(width: 44, height: 44).accessibilityLabel("다음 곡") }
                }
                Spacer(minLength: 4)
                if m.translating { Button("번역 취소") { m.cancelTranslation() } }
                else { Button("발음·번역") { m.translate() } }
                Button("재번역") { m.translate(force: true) }.disabled(m.translating || m.lines.isEmpty)
                Button("실시간 현황") { Task { await m.beginActivity() } }
            }.font(.caption).frame(minHeight: 44)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 8).padding(.vertical, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(.white).background(.black)
    }

}

struct SavedLyricsView: View {
    @EnvironmentObject var m: Model
    @State private var query = ""
    @State private var pendingDelete: String?
    @State private var pendingApply: String?
    @State private var applyMessage = ""
    @State private var applyRevision: UUID?
    var body: some View {
        List {
            ForEach(m.savedKeys.filter { query.isEmpty || m.labelForSaved($0).localizedCaseInsensitiveContains(query) }, id: \.self) { key in
                HStack { Text(m.labelForSaved(key)); Spacer(); Button("불러오기") { pendingApply = key; applyRevision = m.trackRevision }.buttonStyle(.borderless).disabled(m.title.isEmpty); Button(role: .destructive) { pendingDelete = key } label: { Image(systemName: "trash") }.buttonStyle(.borderless) }
            }
        }.navigationTitle("저장된 가사").searchable(text: $query)
        .confirmationDialog("현재 곡의 가사를 교체할까요?", isPresented: Binding(get: { pendingApply != nil }, set: { if !$0 { pendingApply = nil } }), titleVisibility: .visible) {
            Button("현재 곡에 적용") { if let key = pendingApply, applyRevision == m.trackRevision, m.applySaved(key) { applyMessage = "가사 적용 완료" } else { applyMessage = "가사 적용 실패 또는 재생 곡 변경" }; pendingApply = nil }
            Button("취소", role: .cancel) { pendingApply = nil }
        }
        .alert("가사 불러오기", isPresented: Binding(get: { !applyMessage.isEmpty }, set: { if !$0 { applyMessage = "" } })) { Button("확인") { applyMessage = "" } } message: { Text(applyMessage) }
        .alert("가사를 삭제할까요?", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
            Button("삭제", role: .destructive) { if let key = pendingDelete { m.deleteSaved(key) }; pendingDelete = nil }
            Button("취소", role: .cancel) { pendingDelete = nil }
        }
    }
}
struct SyncEditor: View {
    @EnvironmentObject var m: Model
    @State private var cursor = 0
    @State private var revision: UUID?
    private var valid: Bool { revision == m.trackRevision && !m.lines.isEmpty }
    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Text(m.title).font(.headline)
                Text(String(format: "%02d:%05.2f", Int(max(0, m.position.isFinite ? m.position : 0))/60, max(0, m.position.isFinite ? m.position : 0).truncatingRemainder(dividingBy: 60))).font(.title.monospacedDigit())
                if valid {
                    ProgressView(value: Double(min(cursor, m.lines.count)), total: Double(max(1, m.lines.count)))
                    Text("입력 위치 \(min(cursor + 1, m.lines.count))/\(m.lines.count)").font(.caption)
                    if cursor > 0, m.lines.indices.contains(cursor - 1) { Text(m.lines[cursor - 1].text).foregroundStyle(.secondary) }
                    if m.lines.indices.contains(cursor) {
                        Text(m.lines[cursor].text).font(.title2.bold()).multilineTextAlignment(.center)
                        if m.lines.indices.contains(cursor + 1) { Text(m.lines[cursor + 1].text).foregroundStyle(.secondary) }
                    } else { Text("마지막 줄 입력 완료").font(.headline) }
                    Button { guard valid, m.lines.indices.contains(cursor) else { return }; m.stamp(cursor); cursor += 1 } label: { Text("현재 시간 입력 → 다음 줄").font(.headline).frame(maxWidth: .infinity, minHeight: 64) }.buttonStyle(.borderedProminent).disabled(!m.lines.indices.contains(cursor))
                    HStack {
                        Button("이전 줄") { cursor = max(0, cursor - 1) }.disabled(cursor == 0)
                        Spacer()
                        Button("다음 줄") { cursor = min(m.lines.count, cursor + 1) }.disabled(cursor >= m.lines.count)
                    }
                    Button(m.playing ? "일시정지" : "재생") { m.togglePlayback() }.buttonStyle(.bordered)
                    Button("싱크 저장") { if valid { m.saveTiming() } }.buttonStyle(.borderedProminent)
                    Text(m.status).font(.caption)
                } else { Text("곡이 변경되었습니다. 이전 화면으로 돌아가 다시 시작하세요.") }
            }.padding()
        }.navigationTitle("원터치 싱크").onAppear { if revision == nil { revision = m.trackRevision } }
    }
}
