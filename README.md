# Multi_Tran — 무료 다국어 번역기 · Free multilingual translator

번역과 함께 낱말별 문법·어원을 보여 주는 완전 무료 번역기입니다. 유료 API와 AI 토큰을 쓰지 않습니다. (A completely free translator that also shows word-by-word grammar and etymology; no paid API.)

## 플랫폼 · Platforms
- 웹 / PWA: `index.html`, `webapp/` (브라우저에서 `index.html`을 열거나 정적 서버로 실행)
- Android: `android/` (`android/build.sh`)
- macOS 메뉴 막대 앱: `macapp/` (`macapp/build.sh`)
- Windows 앱: `winapp/` (`winapp/build.sh`)
- 공유용 단일 HTML: `공유용/Multi_Tran.html`

빌드 결과물(APK·DMG·EXE·zip)과 Android 서명 열쇠는 저장소에 올리지 않습니다.

## 화면 언어 · Interface languages
English (기본), 한국어, 日本語, 简体中文, 繁體中文, Français, Deutsch, Русский, Кыргызча, Bahasa Indonesia

## 성경 구절 번역 · Bible verse translation
성경 구절(히브리어·헬라어)을 넣으면 공유 저작물 영어 성경(World English Bible)을 근거로 번역합니다. 구절의 일부만 넣어도 해당 부분을 찾습니다. 자료는 `bible/`에 있고, 만드는 도구는 `tools/`에 있습니다.

## 자료 출처 · Data sources
- 히브리어: Westminster Leningrad Codex / Open Scriptures Hebrew Bible (OSHB)
- 헬라어: SBL Greek New Testament (SBLGNT)
- 영어: World English Bible (WEB, 공유 저작물)
- 낱말 사전: Strong's

각 자료의 이용 조건은 원 출처의 안내를 따릅니다. 공개 전에 출처별 조건을 확인해 주세요.
