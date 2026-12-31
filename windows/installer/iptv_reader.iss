; Windows installer, made with Inno Setup 6 after "flutter build windows --release":
;   ISCC /DAppVersion=1.0.0 "/DCrtDir=<Visual Studio>\VC\Redist\MSVC\<version>\x64\Microsoft.VC142.CRT" windows\installer\iptv_reader.iss
; The result goes to build\installer.

#ifndef AppVersion
  #error AppVersion is missing
#endif
#ifndef CrtDir
  #error CrtDir is missing: the Visual C++ runtime is not on every PC
#endif
#define Release "..\..\build\windows\x64\runner\Release"
#define Exe "IPTV Reader.exe"

[Setup]
; Never change it: updates and the uninstaller recognise the app by it.
AppId={{7B0B7C1E-5C0E-4D0B-9C53-2E6A8F1D4A97}
AppName=IPTV Reader
AppVersion={#AppVersion}
AppVerName=IPTV Reader {#AppVersion}
AppPublisher=IPTV Reader
VersionInfoVersion={#AppVersion}
; For the current user only: no administrator password.
PrivilegesRequired=lowest
DefaultDirName={autopf}\IPTV Reader
DisableProgramGroupPage=yes
DisableDirPage=auto
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
CloseApplications=yes
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#Exe}
UninstallDisplayName=IPTV Reader
WizardStyle=modern
; Follows the language of Windows without asking.
ShowLanguageDialog=auto
Compression=lzma2/max
SolidCompression=yes
OutputDir=..\..\build\installer
OutputBaseFilename=IPTV-Reader-{#AppVersion}-Setup

[Languages]
Name: "fr"; MessagesFile: "compiler:Languages\French.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[InstallDelete]
; Files that a newer version no longer has.
Type: filesandordirs; Name: "{app}\data\flutter_assets"

[Files]
Source: "{#Release}\opliplayer.exe"; DestDir: "{app}"; DestName: "{#Exe}"; Flags: ignoreversion
Source: "{#Release}\*"; Excludes: "opliplayer.exe"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs
Source: "{#CrtDir}\msvcp140.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#CrtDir}\vcruntime140.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#CrtDir}\vcruntime140_1.dll"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\IPTV Reader"; Filename: "{app}\{#Exe}"
Name: "{autodesktop}\IPTV Reader"; Filename: "{app}\{#Exe}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#Exe}"; Description: "{cm:LaunchProgram,IPTV Reader}"; Flags: nowait postinstall skipifsilent
