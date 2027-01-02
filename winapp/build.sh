#!/bin/zsh
# Multi_Tran Windows 앱 만들기(이 Mac에서): ./build.sh
# 결과: ../Multi_Tran_Windows_Setup.exe (설치 프로그램), ../Multi_Tran_Windows.zip (설치 없이 쓰는 폴더)
set -e
cd "$(dirname "$0")"
ROOT=..
VER=$(grep -o "APP_VERSION = '[0-9.]*'" $ROOT/index.html | grep -o "[0-9.]*")
rm -rf build obj bin; mkdir -p build/web/www
python3 $ROOT/tools/gen_strings.py # 화면 문구 표(팝업·메뉴·설정 창)
# 1) 화면: Mac 앱과 같은 번역 창(popup.html) + 전체 Multi_Tran(index.html)
python3 ../macapp/make_popup.py $ROOT/index.html ../macapp/popup.html build/web/popup.html
cp $ROOT/index.html build/web/www/index.html
python3 $ROOT/tools/google_client.py build/web/www/index.html desktop
cp -R $ROOT/bible build/web/www/bible   # 성경 원어 낱말 자료
for f in icon-192.png icon-512.png apple-touch-icon.png manifest.webmanifest; do cp $ROOT/$f build/web/www/ 2>/dev/null || true; done
# 2) 아이콘
python3 make_ico.py $ROOT/icon-512.png build/app.ico
# 3) 실행 파일
dotnet build MultiTran.csproj -c Release -nologo -v q -clp:NoSummary -p:Version=$VER.0 -p:Personal=${MT_PERSONAL:-0} -o build/out
cp -R build/web build/out/web
cp build/app.ico build/out/app.ico
rm -f build/out/*.pdb(N) build/out/*.xml(N)
# 4) 설치 프로그램 · 휴대용 zip
[[ -n "$MT_PERSONAL" && -f $ROOT/Multi_Tran_Windows_Setup.exe ]] && mv $ROOT/Multi_Tran_Windows_Setup.exe build/public.exe # 공개용 파일을 지킨다
LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8 makensis -V2 -DVER=$VER installer.nsi
if [[ -n "$MT_PERSONAL" ]]; then mv $ROOT/Multi_Tran_Windows_Setup.exe $ROOT/개인용/Multi_Tran_Windows_Setup_개인용.exe; [[ -f build/public.exe ]] && mv build/public.exe $ROOT/Multi_Tran_Windows_Setup.exe; echo "본인용: 개인용/"; exit 0; fi
rm -rf build/Multi_Tran && cp -R build/out build/Multi_Tran
rm -f $ROOT/Multi_Tran_Windows.zip; (cd build && zip -qr ../$ROOT/Multi_Tran_Windows.zip Multi_Tran)
echo "만듦: $ROOT/Multi_Tran_Windows_Setup.exe, $ROOT/Multi_Tran_Windows.zip (버전 $VER)"
