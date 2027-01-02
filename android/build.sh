#!/bin/bash
# Multi_Tran APK 빌드 (Gradle 없이 Android SDK 도구만 사용)
#   사용: ./android/build.sh      → 다국어번역기/Multi_Tran.apk 생성
set -euo pipefail
cd "$(dirname "$0")"
SDK="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
BT="$(ls -d "$SDK"/build-tools/* | sort -V | tail -1)"
JAR="$(ls -d "$SDK"/platforms/android-* | sort -V | tail -1)/android.jar"
export JAVA_HOME="${JAVA_HOME:-/opt/homebrew/opt/openjdk@17}"; export PATH="$JAVA_HOME/bin:$PATH"
VERSION_CODE=59; VERSION_NAME=8.5  # index.html의 APP_VERSION과 맞춘다

OUT="${MT_OUT:-../Multi_Tran.apk}"   # 시험용 빌드: MT_DEBUG=1 MT_OUT=다른경로 ./android/build.sh

# 웹 화면을 앱 안에 넣는다
rm -rf build assets/www && mkdir -p build/classes build/dex assets/www
cp ../index.html ../manifest.webmanifest ../icon-192.png ../icon-512.png ../apple-touch-icon.png assets/www/
cp -R ../bible assets/www/bible   # 성경 원어 낱말 자료
# 구글 연결 번호는 묶는 동안만 넣는다(assets/www 는 저장소에 올라간다)
trap 'cp ../index.html assets/www/index.html' EXIT
python3 ../tools/google_client.py assets/www/index.html android

"$BT/aapt2" compile --dir res -o build/res.zip
"$BT/aapt2" link -o build/base.apk -I "$JAR" --manifest AndroidManifest.xml -A assets --java build/gen \
  --min-sdk-version 24 --target-sdk-version 34 --version-code $VERSION_CODE --version-name $VERSION_NAME ${MT_DEBUG:+--debug-mode} build/res.zip
javac -nowarn -source 11 -target 11 -classpath "$JAR" -d build/classes $(find src build/gen -name '*.java') 2>&1 | grep -v "warning: \[options\]" || true
"$BT/d8" --release --lib "$JAR" --min-api 24 --output build/dex $(find build/classes -name '*.class')
(cd build/dex && zip -q -j ../base.apk classes.dex)
"$BT/zipalign" -f -p 4 build/base.apk build/aligned.apk

# 서명 키: 처음 한 번 만들어 두고 계속 쓴다(같은 키로 서명해야 덮어쓰기 업데이트가 된다)
if [ ! -f signing/release.jks ]; then
  mkdir -p signing
  PASS="$(openssl rand -hex 16)"
  printf "%s\n%s\n" "$PASS" "$PASS" > signing/password.txt;  # apksigner가 한 줄씩 읽으므로 두 줄
  chmod 600 signing/password.txt
  keytool -genkeypair -keystore signing/release.jks -storepass "$PASS" -keypass "$PASS" -alias translator \
    -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Four Language Translator" >/dev/null 2>&1
fi
"$BT/apksigner" sign --ks signing/release.jks --ks-pass file:signing/password.txt --key-pass file:signing/password.txt \
  --out "$OUT" build/aligned.apk
rm -f "$OUT.idsig"
"$BT/apksigner" verify --verbose "$OUT" | grep -E "^Verif|scheme v[123]" || true
"$BT/aapt2" dump badging "$OUT" | grep -E "^package|sdkVersion|targetSdk|application-label:|launchable|uses-permission"
ls -la "$OUT"
