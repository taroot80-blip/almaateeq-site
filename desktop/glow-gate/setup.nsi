; مثبّت برنامج بوابة الدخول Glow Gate. البناء: desktop/glow-gate/build.sh
Unicode true
!include MUI2.nsh
!include LogicLib.nsh
!ifndef VER
  !error "VER"
!endif
Name "Glow Gate"
OutFile "${OUT}"
InstallDir "$LOCALAPPDATA\GlowGate"
RequestExecutionLevel user
SetCompressor /SOLID lzma
BrandingText "Glow Fitness ${VER}"
VIProductVersion "${VER}.0.0"
VIAddVersionKey "ProductName" "Glow Gate"
VIAddVersionKey "FileDescription" "Glow Gate Setup"
VIAddVersionKey "FileVersion" "${VER}"
VIAddVersionKey "ProductVersion" "${VER}"
VIAddVersionKey "CompanyName" "Mohammad Ali Almaateeq"
VIAddVersionKey "LegalCopyright" "(c) 2026 Mohammad Ali Almaateeq. All rights reserved."
!define UK "Software\Microsoft\Windows\CurrentVersion\Uninstall\GlowGate"
!define MUI_ICON "${SRC}/glow.ico"
!define MUI_UNICON "${SRC}/glow.ico"
!define MUI_ABORTWARNING
!define MUI_COMPONENTSPAGE_NODESC
!define MUI_FINISHPAGE_RUN
!define MUI_FINISHPAGE_RUN_TEXT "تشغيل بوابة الدخول الآن"
!define MUI_FINISHPAGE_RUN_FUNCTION RunGate
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "Arabic"

!macro Running un
Function ${un}CheckRunning
  again:
  FindWindow $0 "" "Glow Fitness - Gate"
  ${If} $0 != 0
    MessageBox MB_RETRYCANCEL|MB_ICONEXCLAMATION|MB_RTLREADING|MB_RIGHT "برنامج البوابة يعمل الآن. أغلقي نافذته السوداء، ثم اضغطي «إعادة المحاولة»." /SD IDCANCEL IDRETRY again
    Abort
  ${EndIf}
FunctionEnd
!macroend
!insertmacro Running ""
!insertmacro Running "un."
Function .onInit
  Call CheckRunning
FunctionEnd
Function un.onInit
  Call un.CheckRunning
FunctionEnd
Function RunGate
  ExecShell "open" "$INSTDIR\Start-GlowGate.bat" "" SW_SHOWMINIMIZED
FunctionEnd

Section "برنامج البوابة" S1
  SectionIn RO
  SetOutPath "$INSTDIR"
  SetOverwrite on
  File "${SRC}/GlowGate.ps1"
  File "${SRC}/ui.html"
  File "${SRC}/Start-GlowGate.bat"
  File "${SRC}/README-AR.txt"
  File "${SRC}/glow.ico"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateShortcut "$SMPROGRAMS\Glow Gate.lnk" "$INSTDIR\Start-GlowGate.bat" "" "$INSTDIR\glow.ico" 0 SW_SHOWMINIMIZED
  WriteRegStr HKCU "${UK}" "DisplayName" "Glow Gate"
  WriteRegStr HKCU "${UK}" "DisplayIcon" "$INSTDIR\glow.ico"
  WriteRegStr HKCU "${UK}" "Publisher" "Mohammad Ali Almaateeq"
  WriteRegStr HKCU "${UK}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UK}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegDWORD HKCU "${UK}" "NoModify" 1
  WriteRegDWORD HKCU "${UK}" "NoRepair" 1
SectionEnd
Section "أيقونة على سطح المكتب" S2
  CreateShortcut "$DESKTOP\Glow Gate.lnk" "$INSTDIR\Start-GlowGate.bat" "" "$INSTDIR\glow.ico" 0 SW_SHOWMINIMIZED
SectionEnd
Section /o "التشغيل تلقائيًا مع ويندوز" S3
  CreateShortcut "$SMSTARTUP\Glow Gate.lnk" "$INSTDIR\Start-GlowGate.bat" "" "$INSTDIR\glow.ico" 0 SW_SHOWMINIMIZED
SectionEnd

Section "Uninstall"
  Delete "$DESKTOP\Glow Gate.lnk"
  Delete "$SMPROGRAMS\Glow Gate.lnk"
  Delete "$SMSTARTUP\Glow Gate.lnk"
  !macro Prog dir
    Delete "${dir}\GlowGate.ps1"
    Delete "${dir}\ui.html"
    Delete "${dir}\Start-GlowGate.bat"
    Delete "${dir}\README-AR.txt"
    Delete "${dir}\glow.ico"
  !macroend
  !insertmacro Prog "$INSTDIR"
  !insertmacro Prog "$INSTDIR\backup"
  !insertmacro Prog "$INSTDIR\update-new"
  RMDir "$INSTDIR\backup"
  RMDir "$INSTDIR\update-new"
  Delete "$INSTDIR\Uninstall.exe"
  MessageBox MB_YESNO|MB_ICONQUESTION|MB_DEFBUTTON2|MB_RTLREADING|MB_RIGHT "هل تُحذف أيضًا قائمة المشتركات وإعدادات الربط من هذا الكمبيوتر؟$\r$\nاختاري «لا» إن كنتِ ستثبّتين البرنامج عليه من جديد." /SD IDNO IDNO keep
  Delete "$INSTDIR\members.json"
  Delete "$INSTDIR\gate-config.json"
  Delete "$INSTDIR\gate-log.txt"
  keep:
  RMDir "$INSTDIR"
  DeleteRegKey HKCU "${UK}"
SectionEnd
