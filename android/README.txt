Multi_Tran — 안드로이드 앱 프로젝트
===================================

  ../Multi_Tran.apk   완성된 설치 파일 (이것을 안드로이드 휴대폰으로 보내 설치)
  build.sh            APK를 다시 만드는 스크립트:  ./android/build.sh
  src/                앱 코드 (웹 화면을 앱 안에 띄우는 WebView)
  res/                아이콘, 앱 이름, 색
  assets/www/         빌드할 때 ../index.html 등에서 복사되는 웹 화면
  signing/            서명 키와 비밀번호  ★ 지우거나 남에게 주지 마세요

웹 화면(../index.html)을 고친 뒤에는 build.sh의 VERSION_CODE를 1 올리고 다시 빌드하면 됩니다.
같은 서명 키로 만든 APK라야 기존 앱 위에 덮어쓰기 설치가 됩니다. signing 폴더를 잃어버리면
새 키로 만든 APK는 기존 앱을 지운 뒤에야 설치됩니다.
