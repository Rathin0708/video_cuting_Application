; MediaSplit Pro Windows installer (Phase 15 — docs/MEDIASPLIT_PRO_MASTER_SPEC.md §11.1).
; Direct-download distribution (§1), so this bundles the full GPL FFmpeg build
; with no app-store codec restrictions. Build the Release configuration first:
;   flutter build windows --release
; then compile this script:
;   "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" windows\installer\installer.iss
; Output lands in windows\installer\dist\.

#define MyAppName "MediaSplit Pro"
#define MyAppVersion "1.0.0"
#define MyAppPublisher "RathTech"
#define MyAppExeName "mediasplit_pro.exe"
#define ReleaseDir "..\..\build\windows\x64\runner\Release"

[Setup]
AppId={{B2C5F3F0-6C0E-4C9E-9C7A-0B9B7E4F2E3D}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
OutputDir=dist
OutputBaseFilename=MediaSplitPro-Setup-{#MyAppVersion}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
; Original PRD §45: no command-line/FFmpeg knowledge required. A per-user
; install (no admin prompt) keeps first-run friction to a minimum.
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop shortcut"; GroupDescription: "Additional shortcuts:"

[Files]
; Everything flutter build windows --release produces, including the
; bundled ffmpeg.exe/ffprobe.exe copied in by windows/CMakeLists.txt (§11.1).
Source: "{#ReleaseDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\Uninstall {#MyAppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Launch {#MyAppName}"; Flags: nowait postinstall skipifsilent
