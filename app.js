const LANGUAGES = [
  { code: "ko", name: "한국어", localName: "한국어" },
  { code: "en", name: "English", localName: "English" },
  { code: "ru", name: "러시아어", localName: "Русский" },
  { code: "ky", name: "키르기스어", localName: "Кыргызча" },
];

const DEMO_TRANSLATIONS = {
  hello: { ko: "안녕하세요", en: "hello", ru: "привет", ky: "салам" },
  love: { ko: "사랑하다", en: "love", ru: "любить", ky: "сүйүү" },
  learn: { ko: "배우다", en: "learn", ru: "учиться", ky: "үйрөнүү" },
  language: { ko: "언어", en: "language", ru: "язык", ky: "тил" },
  word: { ko: "단어", en: "word", ru: "слово", ky: "сөз" },
  history: { ko: "역사", en: "history", ru: "история", ky: "тарых" },
  alive: { ko: "살아 있는", en: "alive", ru: "живой", ky: "тирүү" },
  friend: { ko: "친구", en: "friend", ru: "друг", ky: "дос" },
  peace: { ko: "평화", en: "peace", ru: "мир", ky: "тынчтык" },
  school: { ko: "학교", en: "school", ru: "школа", ky: "мектеп" },
  book: { ko: "책", en: "book", ru: "книга", ky: "китеп" },
  travel: { ko: "여행", en: "travel", ru: "путешествие", ky: "саякат" },
  culture: { ko: "문화", en: "culture", ru: "культура", ky: "маданият" },
  thank: { ko: "감사하다", en: "thank", ru: "благодарить", ky: "ыраазы болуу" },
  because: { ko: "왜냐하면", en: "because", ru: "потому что", ky: "анткени" },
};

const LEXICON = {
  hello: {
    meaning: "인사말; 안녕하세요/여보세요",
    partOfSpeech: "감탄사 또는 명사",
    etymology: "Old High German의 halōn 계열 인사 표현과 관련된 영어 인사말.",
    parse: "독립 감탄사로 문장 앞뒤에서 쉼표와 함께 자주 쓰임.",
  },
  love: {
    meaning: "사랑, 사랑하다",
    partOfSpeech: "명사/동사",
    etymology: "Old English lufu(사랑)에서 발전.",
    parse: "동사일 때 주어 뒤에 오며 목적어 또는 동명사를 취할 수 있음.",
  },
  learning: {
    meaning: "배우는 것, 학습",
    partOfSpeech: "동명사/현재분사",
    etymology: "learn + -ing. learn은 Old English leornian에서 유래.",
    parse: "-ing 접미사: 진행상, 형용사적 분사, 또는 명사적 동명사 가능.",
  },
  languages: {
    meaning: "언어들",
    partOfSpeech: "복수 명사",
    etymology: "Latin lingua(혀, 언어) → Old French langage → English language.",
    parse: "-s 복수형. 셀 수 있는 명사 language의 복수.",
  },
  because: {
    meaning: "왜냐하면, ~이기 때문에",
    partOfSpeech: "접속사",
    etymology: "by cause에서 결합된 중세 영어 표현.",
    parse: "이유를 나타내는 부사절을 이끎.",
  },
  words: {
    meaning: "단어들, 말",
    partOfSpeech: "복수 명사",
    etymology: "Old English word에서 유래, Germanic 어근 계열.",
    parse: "-s 복수형. 주어/목적어/보어로 기능 가능.",
  },
  keep: {
    meaning: "유지하다, 보관하다",
    partOfSpeech: "동사",
    etymology: "Old English cēpan(잡다, 관찰하다)에서 발전.",
    parse: "타동사로 목적어와 목적격 보어를 취할 수 있음: keep + object + adjective.",
  },
  history: {
    meaning: "역사, 연대기",
    partOfSpeech: "명사",
    etymology: "Greek historia(탐구, 지식) → Latin/French를 거쳐 영어로 유입.",
    parse: "추상명사. 문맥에 따라 불가산 또는 특정 역사 서술로 가산 가능.",
  },
  alive: {
    meaning: "살아 있는, 생생한",
    partOfSpeech: "형용사",
    etymology: "Old English on life(생명 안에)에서 결합.",
    parse: "주로 서술적 형용사로 보어 위치에 쓰임.",
  },
  안녕하세요: {
    meaning: "공손한 인사말",
    partOfSpeech: "감탄사/문장형 인사",
    etymology: "안녕(安寧, 평안함) + 하- + 세요(높임 종결).",
    parse: "해요체 높임 표현. 상대방의 안녕을 묻는 관용 인사.",
  },
  언어: {
    meaning: "말, 의사소통 체계",
    partOfSpeech: "명사",
    etymology: "한자어 言語: 말할 언 + 말씀 어.",
    parse: "명사로 조사와 결합: 언어를, 언어가, 언어의.",
  },
  역사: {
    meaning: "과거 사실과 그 기록",
    partOfSpeech: "명사",
    etymology: "한자어 歷史: 지낼 력 + 역사 사.",
    parse: "명사. 주제 표지 은/는, 목적격 을/를 등과 결합.",
  },
  привет: {
    meaning: "안녕, 인사",
    partOfSpeech: "감탄사/명사",
    etymology: "Russian привет, ‘인사/호의’ 의미의 Slavic 계열.",
    parse: "비격식 인사말. 독립 감탄사로 사용.",
  },
  язык: {
    meaning: "언어; 혀",
    partOfSpeech: "남성 명사",
    etymology: "Proto-Slavic *językъ 계열.",
    parse: "러시아어 남성 명사. 단수 주격 형태.",
  },
  слово: {
    meaning: "단어, 말",
    partOfSpeech: "중성 명사",
    etymology: "Proto-Slavic *slovo 계열.",
    parse: "중성 명사 단수 주격/대격 형태.",
  },
  салам: {
    meaning: "안녕, 평화의 인사",
    partOfSpeech: "감탄사/명사",
    etymology: "Arabic salām(평화)이 Turkic 언어권에 차용.",
    parse: "키르기스어 일상 인사말로 독립적으로 사용.",
  },
  тил: {
    meaning: "언어; 혀",
    partOfSpeech: "명사",
    etymology: "Old Turkic til(혀, 언어) 계열.",
    parse: "키르기스어 명사. 격/소유 접사가 뒤에 붙을 수 있음.",
  },
  сөз: {
    meaning: "말, 단어",
    partOfSpeech: "명사",
    etymology: "Old Turkic söz(말) 계열.",
    parse: "명사. 복수 -дөр/-дар 등 모음조화에 따른 접미사가 붙을 수 있음.",
  },
};

const LANGUAGE_PATTERNS = {
  ko: /[\u3131-\u318e\uac00-\ud7a3]/g,
  ru: /[\u0400-\u04ff]/g,
  ky: /[ңөү]/gi,
  en: /[a-z]/gi,
};

const sourceText = document.querySelector("#source-text");
const sourceLanguage = document.querySelector("#source-language");
const analyzeButton = document.querySelector("#analyze-button");
const translationGrid = document.querySelector("#translation-grid");
const analysisBody = document.querySelector("#analysis-body");
const detectedLanguage = document.querySelector("#detected-language");
const translationStatus = document.querySelector("#translation-status");
const tokenCount = document.querySelector("#token-count");
const apiUrl = document.querySelector("#api-url");
const cardTemplate = document.querySelector("#translation-card-template");
const GOOGLE_TRANSLATE_ENDPOINT = "https://translate.googleapis.com/translate_a/single";

function countMatches(text, pattern) {
  return (text.match(pattern) || []).length;
}

function detectLanguage(text) {
  const scores = Object.fromEntries(
    Object.entries(LANGUAGE_PATTERNS).map(([lang, pattern]) => [lang, countMatches(text, pattern)])
  );

  if (scores.ky > 0) return "ky";
  if (scores.ko > 0) return "ko";
  if (scores.ru > 0) return "ru";
  if (scores.en > 0) return "en";
  return "en";
}

function tokenize(text) {
  return text.match(/[\p{L}\p{M}'’-]+|\d+(?:[.,]\d+)?/gu) || [];
}

function normalizeToken(token) {
  return token.toLocaleLowerCase().replace(/[’']/g, "");
}

function findGlossTranslation(token, targetLanguage) {
  const normalized = normalizeToken(token);
  const direct = DEMO_TRANSLATIONS[normalized]?.[targetLanguage];
  if (direct) return direct;

  const singular = normalized.replace(/(s|es|ing|ed)$/i, "");
  if (DEMO_TRANSLATIONS[singular]?.[targetLanguage]) return DEMO_TRANSLATIONS[singular][targetLanguage];

  const byValue = Object.values(DEMO_TRANSLATIONS).find((entry) =>
    Object.values(entry).some((value) => normalizeToken(value) === normalized)
  );
  return byValue?.[targetLanguage] || token;
}

function demoTranslate(text, targetLanguage) {
  const translatedTokens = tokenize(text).map((token) => findGlossTranslation(token, targetLanguage));
  if (!translatedTokens.length) return "입력한 문장이 없습니다.";
  return translatedTokens.join(targetLanguage === "ko" ? " · " : " ");
}

function parseGoogleTranslateResponse(data) {
  if (!Array.isArray(data?.[0])) return "번역 결과가 없습니다.";

  const translatedText = data[0]
    .map((segment) => (Array.isArray(segment) ? segment[0] : ""))
    .join("")
    .trim();

  return translatedText || "번역 결과가 없습니다.";
}

async function googleTranslate(text, source, target) {
  const endpoint = apiUrl.value.trim() || GOOGLE_TRANSLATE_ENDPOINT;
  const url = new URL(endpoint);
  url.searchParams.set("client", "gtx");
  url.searchParams.set("sl", source || "auto");
  url.searchParams.set("tl", target);
  url.searchParams.set("dt", "t");
  url.searchParams.set("q", text);

  const response = await fetch(url.toString());

  if (!response.ok) throw new Error(`Google Translate 오류: ${response.status}`);
  const data = await response.json();
  return parseGoogleTranslateResponse(data);
}

async function translateToAll(text, source) {
  const translations = {};

  for (const language of LANGUAGES) {
    if (language.code === source) {
      translations[language.code] = text;
      continue;
    }

    try {
      translations[language.code] = await googleTranslate(text, source, language.code);
    } catch (error) {
      translations[language.code] = `${demoTranslate(text, language.code)}\n\n※ Google Translate 실패: ${error.message}. 내장 데모 번역으로 대체했습니다.`;
    }
  }

  return translations;
}

function inferPartOfSpeech(token, language) {
  const normalized = normalizeToken(token);

  if (/^\d/.test(token)) return "수사/숫자";
  if (language === "en") {
    if (/ing$/.test(normalized)) return "동명사/현재분사 후보";
    if (/ed$/.test(normalized)) return "과거형/과거분사 후보";
    if (/ly$/.test(normalized)) return "부사 후보";
    if (/s$/.test(normalized)) return "복수 명사 또는 3인칭 단수 동사 후보";
    return "명사/동사/형용사 후보";
  }

  if (language === "ko") {
    if (/(은|는|이|가|을|를|의|에|에서|으로|로)$/.test(token)) return "체언+조사 후보";
    if (/(다|요|습니다|니다)$/.test(token)) return "용언/종결형 후보";
    return "체언 또는 어절 후보";
  }

  if (language === "ru") {
    if (/(ый|ий|ая|ое|ые)$/i.test(token)) return "형용사 후보";
    if (/(ть|ться)$/i.test(token)) return "동사 원형 후보";
    if (/(а|я|о|е|ы|и)$/i.test(token)) return "명사/형용사 굴절형 후보";
    return "명사/동사 굴절형 후보";
  }

  if (/(лар|лер|дар|дер|тор|төр)$/.test(normalized)) return "복수 명사 후보";
  if (/(ым|им|ум|үм|ың|иң|уң|үң)$/.test(normalized)) return "소유 접사 결합 후보";
  return "명사/동사 어간 후보";
}

function inferEtymology(token, language) {
  if (language === "ko") return "한국어 고유어·한자어·외래어 가능. 한자어는 음절별 한자 의미를 확인하면 어원을 더 정밀화할 수 있습니다.";
  if (language === "en") return "영어는 Germanic 기반 어휘와 Latin/French 차용어가 섞여 있습니다. 접두사·어근·접미사를 나누어 확인하세요.";
  if (language === "ru") return "러시아어는 Slavic 어근과 Church Slavonic/외래 차용이 함께 나타납니다. 어간과 굴절 어미를 분리해 보세요.";
  return "키르기스어는 Turkic 어근에 모음조화 기반 접사가 붙는 교착어 구조가 일반적입니다.";
}

function parseHints(token, language) {
  const normalized = normalizeToken(token);
  const hints = [];

  if (language === "en") {
    if (/^(un|re|pre|dis|mis)/.test(normalized)) hints.push("접두사 가능");
    if (/(tion|ment|ness|ity)$/.test(normalized)) hints.push("명사화 접미사 가능");
    if (/(able|al|ive|ous|ful)$/.test(normalized)) hints.push("형용사 접미사 가능");
  }

  if (language === "ko") {
    const particle = token.match(/(은|는|이|가|을|를|의|에|에서|으로|로)$/)?.[0];
    if (particle) hints.push(`조사 '${particle}' 분리 가능`);
  }

  if (language === "ru") {
    if (/[аяоеыи]$/i.test(token)) hints.push("성·수·격에 따른 어미 변화 가능");
    if (/(ся|сь)$/i.test(token)) hints.push("재귀 접미사 가능");
  }

  if (language === "ky") {
    if (/[аоуюыэеөүи]$/i.test(token)) hints.push("모음조화에 따라 뒤 접사가 달라질 수 있음");
    if (/(да|де|до|дө|та|те|то|тө)$/i.test(token)) hints.push("처소격/후치 성분 후보");
  }

  return hints.length ? hints.join("; ") : "문맥 기반 품사 확정 필요";
}

function analyzeToken(token, language) {
  const normalized = normalizeToken(token);
  const lexiconEntry = LEXICON[normalized] || LEXICON[token];

  if (lexiconEntry) {
    return {
      token,
      meaning: lexiconEntry.meaning,
      partOfSpeech: lexiconEntry.partOfSpeech,
      etymology: lexiconEntry.etymology,
      parse: lexiconEntry.parse,
    };
  }

  return {
    token,
    meaning: findGlossTranslation(token, "ko"),
    partOfSpeech: inferPartOfSpeech(token, language),
    etymology: inferEtymology(token, language),
    parse: parseHints(token, language),
  };
}

function renderTranslations(translations) {
  translationGrid.innerHTML = "";
  for (const language of LANGUAGES) {
    const card = cardTemplate.content.cloneNode(true);
    card.querySelector("h3").textContent = language.name;
    card.querySelector("span").textContent = language.localName;
    card.querySelector("p").textContent = translations[language.code] || "-";
    translationGrid.append(card);
  }
}

function renderAnalysis(rows) {
  analysisBody.innerHTML = "";

  if (!rows.length) {
    analysisBody.innerHTML = '<tr><td class="empty-state" colspan="5">분석할 단어가 없습니다.</td></tr>';
    return;
  }

  for (const row of rows) {
    const tr = document.createElement("tr");
    [row.token, row.meaning, row.partOfSpeech, row.etymology, row.parse].forEach((value) => {
      const td = document.createElement("td");
      td.textContent = value;
      tr.append(td);
    });
    analysisBody.append(tr);
  }
}

async function handleAnalyze() {
  const text = sourceText.value.trim();
  const selectedLanguage = sourceLanguage.value;
  const language = selectedLanguage === "auto" ? detectLanguage(text) : selectedLanguage;
  const languageLabel = LANGUAGES.find((item) => item.code === language)?.name || language;

  detectedLanguage.textContent = `감지: ${languageLabel}`;
  translationStatus.textContent = "번역 중";
  analyzeButton.disabled = true;

  const tokens = tokenize(text);
  tokenCount.textContent = `${tokens.length} tokens`;
  renderAnalysis(tokens.map((token) => analyzeToken(token, language)));

  const translations = await translateToAll(text, language);
  renderTranslations(translations);

  translationStatus.textContent = Object.values(translations).some((value) => value.includes("※ Google Translate 실패"))
    ? "Google/대체 완료"
    : "Google 번역 완료";
  analyzeButton.disabled = false;
}

sourceText.value = "I love learning languages because words keep history alive.";
analyzeButton.addEventListener("click", handleAnalyze);
sourceText.addEventListener("keydown", (event) => {
  if ((event.ctrlKey || event.metaKey) && event.key === "Enter") handleAnalyze();
});

renderTranslations(Object.fromEntries(LANGUAGES.map((language) => [language.code, "번역 결과가 여기에 표시됩니다."])));
renderAnalysis([]);
handleAnalyze();
