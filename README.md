# MiniLyrics v1.2
v1.1 독립 구현 기반. 기존 번들 ID kr.lyricsbridge.dynamic 유지. 앱 표시 이름과 IPA 이름은 MiniLyrics.

## 빌드
압축을 풀고 project.yml, App, Shared, Widget, .github를 저장소 루트에 올립니다. 기존 저장소에 올릴 때 .github/workflows/build.yml도 교체하세요. Actions → Build unsigned IPA. macos-15-intel 사용. Artifacts에서 MiniLyrics.ipa를 받아 Sideloadly로 설치합니다. 실제 Xcode 빌드 및 서명은 미검증입니다.

## 추가
- 앱 아이콘 (1024 RGB), 글자 크기 및 자동 스크롤, 자동 잠금 방지, 선택적 재생 제어, 일시정지 가사 숨김.
- 시스템 미디어 보관함 재생목록 조회, 전체 재생/셔플, 이전/다음 곡. Apple Music 클라우드 목록 접근 범위는 기기에서 검증 필요.
- 곡별 싱크 보정, 일반 가사 등록, 줄 터치 타이밍 기록 및 저장, 캐시 삭제. 수동 검색 및 LRC 등록은 기존 설정에서 사용.
- Gemini 모델 ID 기본값 gemini-3.5-flash-lite, 선택 메뉴 및 직접 입력. 기존 사용자 설정은 유지. 모델의 실제 계정 지원 여부와 API 비용은 확인 필요. API 키는 Keychain 저장. 가사는 Google API로 전송됩니다.

## 미해결 및 검증
Swift 문법 검사만 수행. Xcode 타입 검사/빌드, 실제 기기, Gemini 요청, 위젯 서명 미검증. 백그라운드에서 앱이 suspend되면 타이머가 멈추므로 CarPlay 연속 갱신은 미해결. Live Activity 제목은 곡 변경 후 다시 시작해야 갱신. 원본 IPA 코드나 리소스 복제 없음. 터치 싱크 화면 자체 자동 스크롤 및 재생목록 상세 곡 선택은 미구현. 저장 가사 관리 기능은 목록/삭제 범위. 기존 번들 ID 유지에도 재서명 설정에 따라 저장 데이터 유지 여부가 달라짐.

## v1.3
- 기본 재생 제어 표시 (이전/재생·일시정지/다음).
- 시스템 음악 변경 알림 및 기존 0.25초 폴링 병행, 곡 ID 비교, 이전 가사 요청 취소 및 응답 검증.
- 곡 변경 시 가사/스크롤 초기화, Live Activity 제목을 동적 상태로 이동.
- 수동 테스트 모드를 끄고 Apple Music으로 실제 곡 전환을 검증하세요.
- Swift 구문 검사만 수행. iOS SDK 빌드, 실제 기기, 백그라운드/CarPlay 검증 필요.

## v1.4
- 전체 가사 화면에서 가사 줄을 탭하면 해당 LRC 시간으로 Apple Music 재생 위치를 이동합니다. 곡별 오프셋을 반영합니다.
- 터치 싱크 제작 화면은 기존 시간 기록 동작을 유지합니다.
- 실제 iOS 재생 위치 변경 및 Xcode 빌드 검증 필요.

## v1.5
- Main search sheet: LRCLIB candidates, plain/synced badges, preview and explicit apply. Plain lyrics require manual timing; no invented timestamps. Existing automatic lookup and bundle IDs retained. iOS build/device test pending.

## v1.6
- WidgetBundle: 일반 소형/중형 위젯과 기존 Live Activity를 함께 등록.
- App Group을 통한 최신 가사 공유. 서명 도구에서 앱과 확장에 동일한 App Group 권한이 유지되어야 함.
- 일반 위젯은 WidgetKit 갱신 제한 때문에 실시간 가사를 보장하지 않음. Live Activity는 앱이 실행되는 동안 기존 방식으로 갱신.
- Gemini HTTP 500/502/503/504 최대 3회 재시도. 모델 자동 변경 없음.
- 원본 IPA의 구조를 참고한 독립 구현. 원본 실행 코드 포함하지 않음. 백그라운드 오디오 유지 및 CarPlay 독립 지연 기능은 미구현.
- iOS/CarPlay 실기기 및 Xcode 빌드 미검증. 무료 재서명 시 App Group 권한이 제거될 수 있음.

## v1.7
- 자동 Live Activity 시작(앱이 활성 상태이고 음악 재생 중), 기존 활동 재연결 및 오류 진단.
- App Group 컨테이너 파일 공유 및 접근 실패 표시. 향후 3분 이내 최대 40개 가사 타임라인 등록. iOS 갱신 정책에 따라 지연되거나 건너뛸 수 있음.
- 설정의 위젯 / 잠금화면 진단에서 권한 및 오류 확인. 무료 재서명에서 App Group 권한이 제거되면 일반 위젯 공유가 실패할 수 있음.
- 앱이 백그라운드에서 정지되면 Live Activity 연속 갱신 및 다음 곡 인식은 보장되지 않음. 원본과 동일한 백그라운드 오디오 동작은 구현하지 않음.
- macOS-15 수동 빌드. 실제 Xcode 빌드 및 기기 테스트 필요.

## v1.8
- iOS 18+ small Live Activity layout for iOS 26 CarPlay Dashboard, independent of App Group.
- Existing lock screen layout and activity update logic preserved.
- Distinguishes missing App Group container from file write/read errors.
- Regular home screen widget still requires matching authorized App Group entitlements; this release does not bypass signing restrictions.
- Manual macos-15 workflow unchanged. Test while parked.


## v1.9.1
- Fix WidgetConfiguration opaque return type mismatch by requiring iOS 18 and using one configuration return type.
- Landscape layout and translation engine unchanged. Xcode build not verified locally.

## v2.1
- 재생목록 닫기 버튼, 상세 목록 뒤로 가기 및 닫기. 닫기만 하면 기존 재생 상태와 큐를 변경하지 않음.
- 시스템 미디어 보관함 전체 노래 조회, 곡 수, 제목/가수 검색, 전체 재생 및 셔플.
- 플레이리스트 상세 곡 선택. 개별 곡 선택은 해당 전체 목록을 큐로 구성하고 선택 곡부터 순차 재생하도록 요청.
- v2.0 가사 저장/언어별 표시 코드와 가로 모드 유지. 클라우드 보관함 조회 범위와 큐 동작은 실기기 확인 필요.
