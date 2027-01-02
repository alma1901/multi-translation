#!/bin/zsh
# Multi_Tran Mac 앱 만들기: ./build.sh  (결과: build/Multi_Tran.app, ../Multi_Tran_mac.zip)
set -e
cd "$(dirname "$0")"
ROOT=..
VER=$(grep -o "APP_VERSION = '[0-9.]*'" $ROOT/index.html | grep -o "[0-9.]*")
MACVER=$VER; BUILD=$(grep -o "VERSION_CODE=[0-9]*" $ROOT/android/build.sh | cut -d= -f2)
APP=build/Multi_Tran.app
rm -rf build; mkdir -p $APP/Contents/MacOS $APP/Contents/Resources/www
# 0) 화면 문구 표(팝업·메뉴·설정 창)를 만든다
python3 $ROOT/tools/gen_strings.py
# 1) 팝업 화면에 언어 이름 표(GL)를 index.html에서 가져와 넣는다
python3 make_popup.py "$ROOT/index.html" popup.html "$APP/Contents/Resources/popup.html"
# 2) 전체 Multi_Tran 화면
cp $ROOT/index.html $APP/Contents/Resources/www/index.html
python3 $ROOT/tools/google_client.py $APP/Contents/Resources/www/index.html desktop
cp -R $ROOT/bible $APP/Contents/Resources/www/bible   # 성경 원어 낱말 자료
for f in icon-192.png icon-512.png apple-touch-icon.png manifest.webmanifest; do cp $ROOT/$f $APP/Contents/Resources/www/ 2>/dev/null || true; done
# 3) 아이콘
mkdir -p build/AppIcon.iconset
for s in 16 32 128 256 512; do
  sips -z $s $s $ROOT/icon-512.png --out build/AppIcon.iconset/icon_${s}x${s}.png >/dev/null
  d=$((s*2)); [ $d -le 1024 ] && sips -z $d $d $ROOT/icon-512.png --out build/AppIcon.iconset/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o $APP/Contents/Resources/AppIcon.icns
# 4) Info.plist · 실행 파일
sed -e "s/__VER__/$MACVER/" -e "s/__BUILD__/$BUILD/" Info.plist > $APP/Contents/Info.plist
# MT_PERSONAL=1: 본인 컴퓨터용. '내 Claude 플랜'이 들어가며 남에게 주지 않는다. 평소 빌드(공개용)에는 들어가지 않는다
PL=(); [[ -n "$MT_PERSONAL" ]] && PL=(-D PLAN $ROOT/개인용/Plan.swift)
swiftc -O -swift-version 5 -target arm64-apple-macos13.0 -o build/mt-arm64 src/main.swift src/Strings.swift $PL
swiftc -O -swift-version 5 -target x86_64-apple-macos13.0 -o build/mt-x86 src/main.swift src/Strings.swift $PL
lipo -create build/mt-arm64 build/mt-x86 -output $APP/Contents/MacOS/Multi_Tran
# 5) 서명(이 Mac에서 만든 앱 표시용 임시 서명)
codesign --force --deep --sign - $APP
echo "만듦: $APP (버전 $MACVER, 빌드 $BUILD)"
if [[ -n "$MT_PERSONAL" ]]; then rm -rf $ROOT/개인용/Multi_Tran.app; ditto $APP $ROOT/개인용/Multi_Tran.app; echo "본인용: 개인용/Multi_Tran.app"; exit 0; fi
# 6) 다른 Mac에 설치하는 디스크 이미지(DMG): 앱 + 응용 프로그램 폴더 바로가기 + 설치 안내
rm -rf build/dmg; mkdir build/dmg
ditto $APP build/dmg/Multi_Tran.app
ln -s /Applications build/dmg/Applications
cp dmg_readme.txt "build/dmg/설치 방법.txt"
rm -f ../Multi_Tran_mac.dmg
hdiutil create -quiet -volname "Multi_Tran $MACVER" -srcfolder build/dmg -fs HFS+ -format UDZO -imagekey zlib-level=9 ../Multi_Tran_mac.dmg
lsr=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
$lsr -u "$PWD/build/dmg/Multi_Tran.app" 2>/dev/null || true
echo "설치 파일: ../Multi_Tran_mac.dmg"
# 빌드 폴더의 사본이 시스템에 따로 앱으로 등록되지 않게 한다(설치본은 /Applications 하나만)
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$PWD/$APP" 2>/dev/null || true
