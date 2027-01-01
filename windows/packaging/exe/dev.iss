; Dev is user-local and never owns the production bilibili:// protocol.
[Setup]
AppId={{0EEE1DF9-064F-45FD-83C1-0BE2E64BAB96}
AppName=Yuri Dev
AppVersion={#DevVersion}
AppPublisher=SanshanHyO
AppMutex=Local\io.github.sanshanhyo.expiliplus.dev
DefaultDirName={localappdata}\Programs\Yuri Dev
UsePreviousAppDir=yes
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=yes
RestartApplications=no
SetupIconFile=..\..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\yuri_dev.exe
OutputDir={#OutputPath}
OutputBaseFilename=Yuri-Dev-{#DevVersion}-Windows-x64-Setup
WizardStyle=modern
Compression=lzma
SolidCompression=yes

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "chinesesimplified"; MessagesFile: "ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; Flags: unchecked

[Files]
Source: "{#BundlePath}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{userprograms}\Yuri Dev"; Filename: "{app}\yuri_dev.exe"
Name: "{userdesktop}\Yuri Dev"; Filename: "{app}\yuri_dev.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\yuri_dev.exe"; Description: "{cm:LaunchProgram,Yuri Dev}"; Flags: nowait postinstall skipifsilent
