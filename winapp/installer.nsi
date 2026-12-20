; Multi_Tran Windows 설치 프로그램 (관리자 권한 없이 현재 사용자에게 설치)
Unicode true
!ifndef VER
  !define VER "0"
!endif
Name "Multi_Tran ${VER}"
OutFile "..\Multi_Tran_Windows_Setup.exe"
InstallDir "$LOCALAPPDATA\Programs\Multi_Tran"
RequestExecutionLevel user
SetCompressor /SOLID lzma
BrandingText "Multi_Tran ${VER}"
VIProductVersion "${VER}.0.0"
VIAddVersionKey "ProductName" "Multi_Tran"
VIAddVersionKey "FileDescription" "Multi_Tran 설치"
VIAddVersionKey "FileVersion" "${VER}"
VIAddVersionKey "ProductVersion" "${VER}"
VIAddVersionKey "LegalCopyright" "Multi_Tran"

!include "MUI2.nsh"
!define MUI_ICON "build\app.ico"
!define MUI_UNICON "build\app.ico"
!define MUI_WELCOMEPAGE_TITLE "Multi_Tran ${VER} 설치"
!define MUI_WELCOMEPAGE_TEXT "글을 고르고 Ctrl+C를 두 번 누르면 마우스 옆에 원문과 번역이 함께 뜨는 무료 다국어 번역기입니다.$\r$\n$\r$\n관리자 권한 없이 이 사용자 계정에만 설치됩니다. 인터넷 연결이 필요합니다."
!define MUI_FINISHPAGE_RUN "$INSTDIR\Multi_Tran.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Multi_Tran 지금 실행"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "Korean"

!define UNINST "Software\Microsoft\Windows\CurrentVersion\Uninstall\Multi_Tran"

Section "Multi_Tran"
  ; 실행 중이면 닫고 덮어쓴다
  nsExec::Exec 'taskkill /IM Multi_Tran.exe /F'
  Sleep 500
  SetOutPath "$INSTDIR"
  File /r "build\out\*.*"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateShortcut "$SMPROGRAMS\Multi_Tran.lnk" "$INSTDIR\Multi_Tran.exe" "" "$INSTDIR\app.ico"
  CreateShortcut "$DESKTOP\Multi_Tran.lnk" "$INSTDIR\Multi_Tran.exe" "" "$INSTDIR\app.ico"
  ; 처음 설치할 때만 Windows 시작 시 자동 실행을 켠다(업데이트 때는 사용자가 정한 값을 그대로 둔다)
  ReadRegStr $1 HKCU "${UNINST}" "DisplayName"
  StrCmp $1 "" 0 +2
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "Multi_Tran" '"$INSTDIR\Multi_Tran.exe" --background'
  WriteRegStr HKCU "${UNINST}" "DisplayName" "Multi_Tran"
  WriteRegStr HKCU "${UNINST}" "DisplayVersion" "${VER}"
  WriteRegStr HKCU "${UNINST}" "Publisher" "Multi_Tran"
  WriteRegStr HKCU "${UNINST}" "DisplayIcon" "$INSTDIR\app.ico"
  WriteRegStr HKCU "${UNINST}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNINST}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegDWORD HKCU "${UNINST}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINST}" "NoRepair" 1
  ; 화면을 그리는 Microsoft Edge WebView2 런타임 확인(Windows 11과 대부분의 Windows 10에는 이미 있음)
  ReadRegStr $0 HKLM "SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}" "pv"
  StrCmp $0 "" 0 +2
  ReadRegStr $0 HKLM "SOFTWARE\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}" "pv"
  StrCmp $0 "" 0 +2
  ReadRegStr $0 HKCU "Software\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}" "pv"
  StrCmp $0 "" webview_missing
  StrCmp $0 "0.0.0.0" webview_missing webview_ok
  webview_missing:
  MessageBox MB_YESNO|MB_ICONINFORMATION "화면을 그리는 'Microsoft Edge WebView2 런타임'이 이 컴퓨터에 없는 것 같습니다.$\r$\nMicrosoft 공식 페이지에서 무료로 받아 설치해야 Multi_Tran이 실행됩니다.$\r$\n지금 받는 곳을 열까요?" IDNO webview_ok
  ExecShell "open" "https://developer.microsoft.com/microsoft-edge/webview2/"
  webview_ok:
SectionEnd

Section "Uninstall"
  nsExec::Exec 'taskkill /IM Multi_Tran.exe /F'
  Sleep 2000
  Delete "$SMPROGRAMS\Multi_Tran.lnk"
  Delete "$DESKTOP\Multi_Tran.lnk"
  DeleteRegValue HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "Multi_Tran"
  DeleteRegKey HKCU "${UNINST}"
  RMDir /r "$INSTDIR"
  ; 설정·기록·화면 저장소까지 남김없이 지운다
  RMDir /r "$APPDATA\Multi_Tran"
  RMDir /r "$LOCALAPPDATA\Multi_Tran"
SectionEnd
