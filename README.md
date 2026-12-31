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

## 학습 모드 · Study mode (6.6)

- 오늘의 10분, 먼저 써 보기, 받아쓰기, 따라 말하기(녹음은 기기 밖으로 나가지 않음), 학습 기록 백업과 기기 간 옮기기.
- 6.6: 특수 글자 단추, 내 약점 모아 연습, 폴더별(상황별) 연습, 하루 알림, 회화 선생님(내 문장을 복사해 Claude에서 연습).
- 10 minutes today, write first, dictation, speak along (recordings never leave the device), and backup or transfer of study records.
- 6.6: letter keys, weak-point practice, practice by folder, daily reminder, and a conversation teacher (copies your sentences for use in Claude).

## 예문 · 패턴 학습 · Examples and patterns
낱말·짧은 문장마다 실제 예문을 두 개까지 보여 주고, 빈칸 연습과 간격 반복 카드로 이어집니다. 패턴은 내가 번역한 문장에서 앱이 스스로 찾아 약한 것부터 되풀이해 연습합니다(기기 안에서 처리, AI 없음). (Up to two real example sentences, fill-the-blank and spaced repetition. Patterns are found on the device in the sentences you translate and practised weakest first; no AI.)

## AI 발음 (선택) · AI voices (optional)
사용자가 자신의 무료 Gemini API 키를 넣으면 Gemini 3.8 TTS로 키르기스어 등을 또렷하게 읽습니다. 키는 그 기기에만 저장되며, 이 저장소와 앱에는 키가 들어 있지 않습니다. (With your own free Gemini API key, pronunciation uses Gemini 3.8 TTS, including Kyrgyz. The key stays on your device; none is included here.)

## 자료 출처 · Data sources
- 예문: [Tatoeba](https://tatoeba.org) (CC BY 2.0 FR, 문장마다 번호·작성자 표시), Google 사전 예문(실시간 조회)
- 히브리어: Westminster Leningrad Codex / Open Scriptures Hebrew Bible (OSHB)
- 헬라어: SBL Greek New Testament (SBLGNT)
- 영어: World English Bible (WEB, 공유 저작물)
- 낱말 사전: Strong's

각 자료의 이용 조건은 원 출처의 안내를 따릅니다. 공개 전에 출처별 조건을 확인해 주세요.
