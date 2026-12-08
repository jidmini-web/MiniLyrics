import SwiftUI
@main struct DynamicLyricsKRApp: App {
    @StateObject private var model = Model()
    var body: some Scene { WindowGroup { ContentView().environmentObject(model).onAppear { model.start() } } }
}
struct ContentView: View {
    @EnvironmentObject var m: Model
    @State private var raw = ""
    @State private var settings = false
    var body: some View {
        GeometryReader { g in
            VStack(spacing: 12) {
                HStack { VStack(alignment: .leading) { Text(m.title.isEmpty ? "Dynamic Lyrics KR" : m.title).font(.headline); Text(m.artist).font(.caption).foregroundStyle(.secondary) }; Spacer(); Button { settings = true } label: { Image(systemName: "gearshape") } }
                Spacer()
                if m.playing {
                    Text(m.current?.text ?? "…").font(.system(size: g.size.width > g.size.height ? 38 : 32, weight: .bold))
                    Text(m.current?.reading ?? "").font(.title2).foregroundStyle(.cyan)
                    Text(m.current?.translation ?? "").font(.title2).foregroundStyle(.white)
                } else { Text("일시정지").foregroundStyle(.secondary) }
                Spacer()
                if !m.translationStatus.isEmpty { Text(m.translationStatus).font(.caption).foregroundStyle(.secondary) }
                HStack { Button(m.translating ? "번역 취소" : "발음·번역") { if m.translating { m.cancelTranslation() } else { m.translate() } }; Spacer(); Button("재번역") { m.translate(force: true) }.disabled(m.translating || m.lines.isEmpty) }.font(.caption)
                HStack { Text(String(format: "%.1fs", m.position)); Spacer(); Button("실시간 현황") { Task { await m.beginActivity() } } }
            }.multilineTextAlignment(.center).padding().frame(maxWidth: .infinity,maxHeight: .infinity).background(.black).foregroundStyle(.white)
        }.preferredColorScheme(.dark).sheet(isPresented: $settings) {
            NavigationStack { Form {
                Section("음악") { Toggle("수동 재생 / 테스트", isOn: $m.manual); TextField("곡 제목", text: $m.title); TextField("가수", text: $m.artist); Button("가사 검색") { Task { await m.search() } }; if m.manual { Button(m.playing ? "정지" : "재생") { m.playing.toggle() }; Button("처음부터") { m.position = 0 } }; Text(m.status) }
                Section("자동 발음 / 번역 (Gemini)") {
                    Toggle("자동 생성", isOn: $m.autoTranslate)
                    SecureField("Gemini API 키", text: $m.apiKey).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("모델 ID", text: $m.geminiModel).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("API 키 저장") { m.saveAPIKey(); if m.autoTranslate { m.translate() } }
                    Button("누락된 발음·번역 생성") { m.translate() }.disabled(m.translating)
                    Button("전체 재번역") { m.translate(force: true) }.disabled(m.translating)
                    Text("자동 생성 시 가사 원문이 Google Gemini API로 전송됩니다. API 사용료와 제한은 계정에 따라 다릅니다.").font(.caption)
                    Text(m.translationStatus).font(.caption)
                }
                Section("싱크 보정") { Stepper(String(format: "%+.2f초", m.offset), value: $m.offset, in: -10...10, step: 0.25) }
                Section("LRC 직접 등록: 원문 | 발음 | 번역") { TextEditor(text: $raw).frame(minHeight: 120); Button("등록 및 저장") { m.importLRC(raw) } }
                Section("발음 / 번역 편집") { ForEach(m.lines.indices, id: \.self) { i in VStack(alignment: .leading) { Text(m.lines[i].text); TextField("한글 발음", text: $m.lines[i].reading); TextField("한국어 번역", text: $m.lines[i].translation) } }; Button("편집 저장") { m.save() } }
                Button("실시간 현황 종료") { Task { await m.endActivity() } }
            }.navigationTitle("설정").toolbar { ToolbarItem(placement: .confirmationAction) { Button("완료") { settings = false } } } }
        }
    }
}
