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

## 학습 모드 · Study mode (7.3)

- 오늘의 10분, 먼저 써 보기, 받아쓰기, 따라 말하기(이 탭의 녹음은 기기 밖으로 나가지 않음), 학습 기록 백업과 기기 간 옮기기.
- 6.6: 특수 글자 단추, 내 약점 모아 연습, 폴더별(상황별) 연습, 하루 알림, 회화 선생님(내 문장을 복사해 Claude에서 연습).
- 6.7: 🗣 회화(영어·러시아어·키르기스어). 수준 점검, 문장 교정, 따라 말하기와 바꿔 말하기, 음성 대화. 본인의 무료 Gemini 키가 필요하며, 여기서 말하고 쓴 내용은 Google로 전송됩니다.
- 7.0: ☁️ 구글 드라이브 자동 백업(내 계정의 "Multi_Tran" 폴더), 미리 준비되는 수업과 기기 음성 인식 즉시 확인(영어 · 러시아어), 🪜 단계 올려 말하기, 🧩 낱말 늘리기, 1·3·7일 뒤 다시 나오는 표현, 난이도 자동 조절, 내 문장 수업, 이어 하기와 5분 수업.
- 7.3: ☁️ 구글 드라이브 학습 동기화 켜기·끄기(다른 기기에서 하던 곳부터 이어 하기), ⚡ 파워 모드(반복은 줄이고 새 표현 6개씩), 확실히 배운 말로 만든 문장과 한 단계 높여 바꿔 말하기, 대화 중 뜻 보기·접기, 국제 발음 기호와 내 글자 발음 병기, 글자 학습 개선(1분 진단 · 이어 읽기 · 헷갈리는 글자 비교 · 글자별 숙달).
- 7.4: 🔗 구글 드라이브를 구글 계정 선택과 "허용"만으로 연결(코드 붙여 넣기 없음). 직접 빌드할 때는 구글에 앱을 등록하고 받은 파일을 `google/`에 넣습니다(`tools/google_client.py` 참고, 저장소에는 올리지 않음)
- 7.2: 완전 기초 모드. 그 언어를 전혀 모르는 사람을 글자와 소리부터 첫 낱말, 첫 문장까지 작은 단계로 안내합니다. 모든 글자와 낱말에 읽는 법을 내 글자로 적고, 듣고 고르기 · 따라 말하기 · 낱말 맞추기 · 짧은 대화 · 간격 복습으로 이어집니다. 키가 없으면 무료 번역으로 간단한 단계를 만듭니다.
- 7.1: 번역 언어 목록에 있는 모든 언어로 수업 · 회화 · 집중 훈련 · 낱말 · 복습. 낯선 글자는 읽는 법(로마자) 표시, 무료 음성이 없는 언어는 Gemini 음성, 수업에서 배운 문장도 복습에 포함, 새로 연 언어의 수업 문장은 AI가 한 번 더 검사. 쓰는 사람이 적은 언어는 AI가 자주 틀리므로 화면에 알려 줍니다.
- 6.9: 🚀 오늘의 수업(배우기 → 말하기 → 즉시 교정 → 대화 → 정리가 한 번에 이어짐), 🩹 집중 훈련(틀린 부분 · 발음 교정 · 다른 표현), 📒 학습 기록, 집중 화면, 말이 끝나면 저절로 멈추는 마이크, 다섯 개로 정리한 메뉴.
- 6.8: 실시간 대화(전화하듯 이어서 말하기), 3초 말하기, 원어민 표현, 되풀이하는 실수, 상황 임무 8가지. 실시간 대화의 소리는 본인 키로 Google Gemini Live에 전송됩니다.
- 10 minutes today, write first, dictation, speak along (recordings in this tab never leave the device), and backup or transfer of study records.
- 6.6: letter keys, weak-point practice, practice by folder, daily reminder, and a conversation teacher (copies your sentences for use in Claude).
- 6.7: 🗣 Conversation (English, Russian, Kyrgyz): level check, sentence correction, repeat and vary, and voice conversation. It needs your own free Gemini key, and what you say and write there is sent to Google.
- 7.0: automatic Google Drive backup (a "Multi_Tran" folder in your own account), lessons prepared in advance and instant confirmation by on-device speech recognition (English, Russian), one-level-up paraphrasing, vocabulary building, expressions that return after 1, 3 and 7 days, adaptive difficulty, lessons from your own sentences, resume and 5-minute lessons.
- 7.3: study sync with Google Drive that can be switched on and off and continues on another device; power mode with six new expressions per set and little repetition; new sentences from what you already know and paraphrasing one level higher; meanings shown and folded during a conversation; IPA next to a reading in your own letters; better letter learning (one-minute check, reading at once, look-alike pairs, mastery per letter).
- 7.2: complete beginner mode: a guided path from letters and sounds to first words and sentences in every language, with readings in the learner's own letters, listening, speaking, word order, short conversations and spaced review.
- 7.1: lessons, conversation, focus training, vocabulary and review in every language on the translation list; romanised readings for unfamiliar scripts; Gemini voice where no free voice exists; lesson sentences join the review; a second AI check of lesson sentences in the newly opened languages. The app says so when you pick a language in which AI is often wrong.
- 6.9: Today’s lesson (learn, speak, instant correction, conversation, summary in one flow), focus training (mistakes, pronunciation, rewording), study history, focus screen, a microphone that stops by itself, and a five-item menu.
- 6.8: live talk (speak as on a phone call), 3-second speaking, native phrasing, repeated mistakes, and eight missions. Live talk sends your voice to Google Gemini Live with your own key.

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

[개인정보처리방침 · Privacy policy](https://alma1901.github.io/multi-translation/privacy.html)
