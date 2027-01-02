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

## 학습 모드 · Study mode (8.0)

- 오늘의 10분, 먼저 써 보기, 받아쓰기, 따라 말하기(이 탭의 녹음은 기기 밖으로 나가지 않음), 학습 기록 백업과 기기 간 옮기기.
- 6.6: 특수 글자 단추, 내 약점 모아 연습, 폴더별(상황별) 연습, 하루 알림, 회화 선생님(내 문장을 복사해 Claude에서 연습).
- 6.7: 🗣 회화(영어·러시아어·키르기스어). 수준 점검, 문장 교정, 따라 말하기와 바꿔 말하기, 음성 대화. 본인의 무료 Gemini 키가 필요하며, 여기서 말하고 쓴 내용은 Google로 전송됩니다.
- 7.0: ☁️ 구글 드라이브 자동 백업(내 계정의 "Multi_Tran" 폴더), 미리 준비되는 수업과 기기 음성 인식 즉시 확인(영어 · 러시아어), 🪜 단계 올려 말하기, 🧩 낱말 늘리기, 1·3·7일 뒤 다시 나오는 표현, 난이도 자동 조절, 내 문장 수업, 이어 하기와 5분 수업.
- 7.3: ☁️ 구글 드라이브 학습 동기화 켜기·끄기(다른 기기에서 하던 곳부터 이어 하기), ⚡ 파워 모드(반복은 줄이고 새 표현 6개씩), 확실히 배운 말로 만든 문장과 한 단계 높여 바꿔 말하기, 대화 중 뜻 보기·접기, 국제 발음 기호와 내 글자 발음 병기, 글자 학습 개선(1분 진단 · 이어 읽기 · 헷갈리는 글자 비교 · 글자별 숙달).
- 7.4: 🔗 구글 드라이브를 구글 계정 선택과 "허용"만으로 연결(코드 붙여 넣기 없음). 직접 빌드할 때는 구글에 앱을 등록하고 받은 파일을 `google/`에 넣습니다(`tools/google_client.py` 참고, 저장소에는 올리지 않음)
- 7.8: 맨 위 오른쪽 "🎓 학습"으로 화면 전체가 학습 모드로 바뀌고, "▶ 시작" 하나로 복습·자주 틀린 것·새 문장을 5분쯤 이어 합니다. 접고 펴는 단어 설명, 모르는 낱말만 표시하는 낱말 지도, 긴 글에서 문장 다섯 개 골라 주기, 내 기록에 맞춘 복습 날짜, 손 없이 말하기, 실제 속도, 바로 학습 단축키(Mac ⌃⌥S, Windows Ctrl+Alt+S).
- 8.5: ☀️ 하루 15분(읽기 → 단어 → 훈련 → 복습을 단추 하나로), 🔁 귀·입 훈련(문장 5개를 다섯 번씩, 갈수록 도움을 줄여 듣고 말하기), 📖 글 읽기(붙여 넣은 글이나 .txt · .srt · .vtt를 번역과 함께 읽고 새 단어를 색으로 표시), ✏️ 고친 번역 기억 · 용어집 · 🔁 거꾸로 옮겨 확인, 🎙 원어민 녹음 붙이기(이 기기에만 저장).
- 8.2: 🌱 내 단어와 🌳 단어 가족. 번역에서 아무 단어나 누르고 ➕를 누르면 뜻과 만난 문장이 함께 저장됩니다. 한 단어에서 같은 뿌리, 비슷한 말, 반대말, 함께 쓰는 말로 넓히고, 사전에서 찾지 못한 말은 "확인 필요"로 표시합니다. ▶ 시작은 단어·문장·자주 틀린 것을 2분이나 5분으로 섞어 줍니다.
- 8.1: 🤖 AI · 음성 설정(☰ 안). 번역 화면의 어법 점검과 학습에 쓸 AI를 따로 고르고, 소리 듣기(자동 · 무료 음성만 · 항상 Gemini)와 내 말 알아듣기(Gemini · 기기의 무료 음성 인식)를 정합니다. 고른 것은 구글 드라이브 동기화로 다른 기기에도 적용되고, 키는 동기화하지 않습니다.
- 8.0: 번역한 글을 학습에 넣을지 번역이 끝날 때마다 묻습니다(고른 문장만 학습에 나옴, ☰에서 변경). 🤖 학습에 쓰는 AI에 ChatGPT 추가(본인의 OpenAI API 키, 쓴 만큼 요금). 기본은 무료 Gemini입니다.
- 7.9: 번역 언어 이름을 길게 눌러 끌면 순서가 바뀝니다(결과 카드 · 언어 칩 · 언어 설정). 회화에 "⏸ 잠시 멈춤"과 정지가 생기고, 내가 한 말에도 뜻과 "🔎 단어 설명"이 나옵니다.
- 7.7: 🎯 언어마다 내 수준을 CEFR A1~C2로 고르기(또는 자동). 패턴과 바꿔 말하기는 지금 단계와 한 단계 위로 나옵니다. 드래그한 문장에서 "🎓 바로 학습"(작은 번역 창, 안드로이드의 글 선택 메뉴), 제안 문장을 골라 연습하기, 문장 밑 단어 분석(켜기·끄기, 설명 언어 선택).
- 7.6: 🎓 번역 결과에서 바로 그 문장을 언어별로 3분 학습(이해 → 따라 말하기 → 떠올리기 → 바꿔 말하기 → 1·3·7일 뒤 복습), 번역 / 학습 스위치, 같은 문장을 2~3개 언어로 함께 배우기, 외국어 원문 학습. 드래그하거나 다른 앱에서 공유한 글은 기록에만 남고 "🎓 학습에 넣기"를 누른 것만 학습에 들어갑니다.
- 7.5: 🖨 복습 시트 만들기(학습 기록에서 골라 ChatGPT · Claude · Gemini로 보내 인쇄용 시트 만들기), 🤖 학습에 쓰는 AI를 Gemini와 Claude(본인의 API 키) 가운데 고르기. 소리 기능은 Gemini가 맡습니다.
- 7.2: 완전 기초 모드. 그 언어를 전혀 모르는 사람을 글자와 소리부터 첫 낱말, 첫 문장까지 작은 단계로 안내합니다. 모든 글자와 낱말에 읽는 법을 내 글자로 적고, 듣고 고르기 · 따라 말하기 · 낱말 맞추기 · 짧은 대화 · 간격 복습으로 이어집니다. 키가 없으면 무료 번역으로 간단한 단계를 만듭니다.
- 7.1: 번역 언어 목록에 있는 모든 언어로 수업 · 회화 · 집중 훈련 · 낱말 · 복습. 낯선 글자는 읽는 법(로마자) 표시, 무료 음성이 없는 언어는 Gemini 음성, 수업에서 배운 문장도 복습에 포함, 새로 연 언어의 수업 문장은 AI가 한 번 더 검사. 쓰는 사람이 적은 언어는 AI가 자주 틀리므로 화면에 알려 줍니다.
- 6.9: 🚀 오늘의 수업(배우기 → 말하기 → 즉시 교정 → 대화 → 정리가 한 번에 이어짐), 🩹 집중 훈련(틀린 부분 · 발음 교정 · 다른 표현), 📒 학습 기록, 집중 화면, 말이 끝나면 저절로 멈추는 마이크, 다섯 개로 정리한 메뉴.
- 6.8: 실시간 대화(전화하듯 이어서 말하기), 3초 말하기, 원어민 표현, 되풀이하는 실수, 상황 임무 8가지. 실시간 대화의 소리는 본인 키로 Google Gemini Live에 전송됩니다.
- 10 minutes today, write first, dictation, speak along (recordings in this tab never leave the device), and backup or transfer of study records.
- 6.6: letter keys, weak-point practice, practice by folder, daily reminder, and a conversation teacher (copies your sentences for use in Claude).
- 6.7: 🗣 Conversation (English, Russian, Kyrgyz): level check, sentence correction, repeat and vary, and voice conversation. It needs your own free Gemini key, and what you say and write there is sent to Google.
- 7.0: automatic Google Drive backup (a "Multi_Tran" folder in your own account), lessons prepared in advance and instant confirmation by on-device speech recognition (English, Russian), one-level-up paraphrasing, vocabulary building, expressions that return after 1, 3 and 7 days, adaptive difficulty, lessons from your own sentences, resume and 5-minute lessons.
- 7.3: study sync with Google Drive that can be switched on and off and continues on another device; power mode with six new expressions per set and little repetition; new sentences from what you already know and paraphrasing one level higher; meanings shown and folded during a conversation; IPA next to a reading in your own letters; better letter learning (one-minute check, reading at once, look-alike pairs, mastery per letter).
- 7.8: "🎓 Study" at the top right turns the whole screen into study mode, and one Start button mixes reviews, frequent mistakes and new sentences for about five minutes; word explanations that fold; a word map that marks only unknown words; five sentences picked from a long text; review dates based on your own record; hands-free speaking; real learning speed; a shortcut straight to Study (⌃⌥S on Mac, Ctrl+Alt+S on Windows).
- 8.5: 15 minutes a day (reading → words → training → review with one button); ear and mouth training (five sentences, five rounds each, with less help every round); reading room for pasted texts and .txt / .srt / .vtt files with translations and coloured new words; remembered corrections, a glossary and checking by translating back; recordings of native speakers attached to sentences (kept on the device only).
- 8.2: My words and word families. Tap any word in a translation and press ➕ to save it with its meaning and sentence. Grow it into words with the same root, similar words, opposites and words used together; words not found in a dictionary are marked "check needed". Start now mixes words, sentences and frequent mistakes in 2 or 5 minutes.
- 8.1: AI and voice settings (in ☰). Choose separate AIs for checking your sentence and for study, how text is read aloud (automatic, free voice only, always Gemini) and who understands your speech (Gemini or the device's free recognition). The choices follow you through Google Drive sync; keys are never synced.
- 8.0: after each translation the app asks whether to add the text to study (only what you choose appears there; change it in ☰). ChatGPT joins the AI choice with your own OpenAI API key, billed by use. The free Gemini stays the default.
- 7.9: press and hold a language name to drag it into a new order (result cards, chips, language settings). Conversation can be paused and stopped, and your own lines show their meaning and word explanations.
- 7.7: choose your CEFR level (A1 to C2, or automatic) for each language; patterns and rewordings come at that level and one level up; "🎓 Study now" from selected text (small window, and the Android text selection menu); pick a suggested sentence to practise; word analysis under each sentence (on/off, choice of explanation language).
- 7.6: study a translated sentence right from its result, in about 3 minutes per language (understand, repeat, recall, say it differently, review after 1, 3 and 7 days); a Translate / Study switch; the same sentence in 2 or 3 languages together; studying foreign text you typed in. Text you drag or share from another app stays in History only, until you press "🎓 Add to study".
- 7.5: review sheets (choose from your records and have ChatGPT, Claude or Gemini make a printable sheet) and a choice of AI for study: Gemini or Claude with your own API key. Sound features stay with Gemini.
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
