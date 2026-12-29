; ALBINO-windows.zip을 푼 폴더를 설치 파일 하나로 묶는다. (docs/RELEASE.md)
; iscc /DAppDir=<폴더> /DAppVersion=0.1.0 windows\installer\albino.iss
#ifndef AppDir
  #error AppDir is required
#endif
#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif

[Setup]
; 이 값을 바꾸면 업데이트가 아니라 다른 앱으로 설치된다.
AppId={{6B0C1C5E-3B0E-4C0B-9C55-A1B1403A1B10}
AppName=ALBINO
AppVersion={#AppVersion}
AppPublisher=Albino403
AppPublisherURL=https://albino403.github.io/Albino-client/
; 관리자 권한 없이 사용자 폴더에 설치한다. 앱 옆의 server.txt도 고칠 수 있다.
PrivilegesRequired=lowest
DefaultDirName={localappdata}\Programs\ALBINO
DisableWelcomePage=yes
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
DisableFinishedPage=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
CloseApplications=yes
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\albino_client.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
OutputBaseFilename=ALBINO-setup

[Languages]
#if FileExists(CompilerPath + "Languages\Korean.isl")
Name: "ko"; MessagesFile: "compiler:Languages\Korean.isl"
#else
Name: "en"; MessagesFile: "compiler:Default.isl"
#endif

[Files]
Source: "{#AppDir}\*"; DestDir: "{app}"; Excludes: "\server.txt"; Flags: recursesubdirs ignoreversion
; 다시 설치해도 적어 둔 서버 주소를 지우지 않는다.
Source: "{#AppDir}\server.txt"; DestDir: "{app}"; Flags: onlyifdoesntexist skipifsourcedoesntexist

[Icons]
Name: "{autoprograms}\ALBINO"; Filename: "{app}\albino_client.exe"
Name: "{autodesktop}\ALBINO"; Filename: "{app}\albino_client.exe"

[Run]
Filename: "{app}\albino_client.exe"; Flags: nowait skipifsilent
