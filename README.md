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
