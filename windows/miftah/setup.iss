; مثبّت «مفتاح الإعلانات» لويندوز — يبنيه GitHub Actions
#define AppVer GetEnv("APP_VERSION")
#if AppVer == ""
  #define AppVer "1.3.0"
#endif

[Setup]
AppId={{3C9E2B71-58A4-4F0D-9B6E-1D2A7F4C8E53}
AppName=مفتاح الإعلانات
AppVersion={#AppVer}
AppPublisher=محمد علي المعاتيق
AppPublisherURL=https://www.almaateeq.com/miftah/
DefaultDirName={localappdata}\Programs\MiftahAds
DefaultGroupName=مفتاح الإعلانات
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=..\..\out
OutputBaseFilename=MiftahAds-Setup
SetupIconFile=app.ico
UninstallDisplayIcon={app}\MiftahAds.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern

[Languages]
#if FileExists(AddBackslash(CompilerPath) + "Languages\Arabic.isl")
Name: "ar"; MessagesFile: "compiler:Languages\Arabic.isl"
#endif
Name: "en"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "أيقونة على سطح المكتب"; Flags: checkedonce

[Files]
Source: "bin\Release\net48\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\مفتاح الإعلانات"; Filename: "{app}\MiftahAds.exe"; IconFilename: "{app}\app.ico"
Name: "{autodesktop}\مفتاح الإعلانات"; Filename: "{app}\MiftahAds.exe"; IconFilename: "{app}\app.ico"; Tasks: desktopicon

[Run]
Filename: "{app}\MiftahAds.exe"; Description: "افتح مفتاح الإعلانات الآن"; Flags: nowait postinstall skipifsilent
