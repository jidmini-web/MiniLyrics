# Dynamic Lyrics KR v1.1 — 독립 구현 테스트판

원본 IPA의 Info.plist에서 iOS 17, audio background mode, Live Activities 및 frequent updates, WidgetKit 확장을 확인했다. 원본 바이너리나 리소스를 복사하지 않았다. 원본의 실제 백그라운드 실행 알고리즘은 확인되지 않았다.

## 빌드
ZIP 압축을 풀고 숨김 폴더 `.github`를 포함한 전체 내용을 GitHub 저장소 루트에 업로드한다. Actions → Build unsigned IPA → Run workflow → Artifacts에서 IPA를 받는다. Sideloadly로 서명 및 설치를 시도한다. 위젯 확장 서명이 유지되어야 Live Activity가 작동한다. macOS/Xcode에서 빌드를 실제 실행하지 못했으므로 성공 여부는 미검증이다.

## 테스트
1. Apple Music에서 곡을 재생하고 앱을 실행, 미디어 접근 허용.
2. 곡 정보가 안 들어오면 설정에서 수동 재생 모드로 제목과 가수를 입력하고 검색.
3. LRC 등록 예시: `[00:01.00]こんにちは | 곤니치와 | 안녕하세요`.
4. 수동 모드 재생 후 실시간 현황 시작. 잠금화면, Dynamic Island, CarPlay 표시 여부 확인.
5. 설정에서 싱크 보정과 발음/번역 편집 및 저장.

## 제한
- Apple Music 시스템 플레이어가 제공하는 재생 정보에 의존. 다른 앱의 재생 정보나 Spotify는 미지원.
- 타이머는 앱이 정지(suspend)되면 실행되지 않는다. 원본에 audio 모드가 있지만 실제 재생 목적 없는 백그라운드 오디오 우회는 구현하지 않았다. CarPlay 표시/연속 갱신 미검증이며 시스템 제어 대상이다. 곡 변경 시 실시간 현황을 다시 시작해야 제목이 갱신된다.
- LRC 터치 타이밍 제작, 재생목록은 미구현. 수동 입력 및 로컬 저장도 지원한다.
- GitHub Actions 빌드, Sideloadly 설치, 실제 iOS 및 CarPlay 테스트는 하지 못했다.

## v1.1 자동 번역 및 발음
- 설정에서 Gemini API 키 입력 후 API 키 저장. 키는 iOS Keychain에 저장되며 ZIP에는 포함되지 않는다.
- 자동 생성은 기본 활성화. LRCLIB 검색, 기존 캐시 로드, LRC 등록 후 누락된 발음과 번역을 생성한다. 기존 수동 입력은 보존한다. 전체 재번역 버튼은 덮어쓴다.
- 기본 모델 ID는 gemini-2.5-flash이며 설정에서 변경 가능하다. 실제 모델 접근 가능 여부는 API 계정에 따라 다르다.
- 24줄씩 JSON 구조화 응답을 받아 줄 번호를 검증하고 원래 타임스탬프를 유지한다. 모든 요청 성공 후 로컬 저장한다. 곡 변경 시 이전 작업을 취소한다.
- 가사는 Google Gemini API로 전송된다. API 요금 및 제한이 적용될 수 있다.
- 실제 API 호출, Xcode 빌드 및 기기 테스트는 미실시. 기존 CarPlay/백그라운드 제한은 동일하다.
