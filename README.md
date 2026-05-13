# 4개 언어 번역 · 단어 분석 웹 앱

문장이나 어구를 입력하면 Google Translate를 자동으로 호출해 한국어, 영어, 러시아어, 키르기스어 번역 결과를 보여주고, 입력 문장을 단어별 뜻·어원·품사/문법 파싱 힌트로 분석하는 정적 웹 프로그램입니다.

## 기능

- 입력 언어 자동 감지 또는 수동 선택
- Google Translate 자동 호출로 한국어, 영어, 러시아어, 키르기스어 4개 언어 번역 카드 표시
- Google Translate 호출 실패 시 브라우저 내장 데모 번역으로 자동 대체
- 단어 토큰화 후 의미, 품사/문법, 어원, 파싱 힌트 표 제공
- 별도 빌드 없이 GitHub Pages에 바로 배포 가능한 정적 파일 구조

## 실행 방법

정적 파일이므로 별도 빌드 없이 브라우저에서 `index.html`을 열면 됩니다. 로컬 서버로 실행하려면 다음 명령을 사용할 수 있습니다.

```bash
python3 -m http.server 8000
```

그다음 브라우저에서 <http://localhost:8000>에 접속합니다.

## Google Translate 동작 방식

앱은 기본적으로 `https://translate.googleapis.com/translate_a/single` 엔드포인트를 브라우저에서 직접 호출합니다. GitHub Pages 같은 정적 호스팅에서는 API 키를 안전하게 숨길 수 없으므로, 키가 필요한 Google Cloud Translation API를 프런트엔드에 직접 넣지 않습니다.

운영 환경에서 공식 Google Cloud Translation API, 과금, 쿼터, 인증 제어가 필요하다면 별도 서버 프록시를 만든 뒤 앱의 “Google Translate 엔드포인트 URL” 입력칸에 프록시 URL을 넣어 사용하세요.

## GitHub Pages 배포 방법

이 저장소에는 GitHub Pages 배포 워크플로가 포함되어 있습니다.

1. 변경 사항을 GitHub 저장소의 `main` 브랜치에 push합니다.
2. GitHub 저장소의 **Settings → Pages**에서 **Source**를 **GitHub Actions**로 설정합니다.
3. `.github/workflows/pages.yml` 워크플로가 실행되면 저장소 루트의 정적 파일이 GitHub Pages에 배포됩니다.
4. 배포 주소는 Actions 실행 결과의 `github-pages` 환경 URL에서 확인할 수 있습니다.

## 참고

내장 번역은 Google Translate 호출이 실패했을 때만 사용하는 오프라인 데모용 단어 대응 방식이므로 긴 문장 번역 품질은 제한적입니다.
