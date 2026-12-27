; Private installer candidate for the verified 4.3 companion.
; This distribution does not change or uninstall the existing companion.
[Setup]
AppId={{A1CE9B28-79CB-4D53-85D1-CA9FC12D30A7}
AppName=ReDeck Legacy 4.3
AppVersion=4.3.2
VersionInfoVersion=4.3.2.0
DefaultDirName={localappdata}\Programs\ReDeck Legacy 4.3
DefaultGroupName=ReDeck Legacy 4.3
DisableDirPage=yes
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
AppMutex=Local\PCDeckCompanion390
CloseApplications=no
RestartApplications=no
UninstallDisplayIcon={app}\ReDeckLegacy43.exe
SetupIconFile=redeck.ico
WizardStyle=modern
InfoBeforeFile=INSTALL-NOTES.txt
OutputDir=out
OutputBaseFilename=ReDeckLegacy432-Setup-test
Compression=lzma2
SolidCompression=yes

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Shortcuts:"
Name: "autostart"; Description: "Start ReDeck 4.3 when I sign in (after initial setup)"; GroupDescription: "Optional startup:"; Flags: unchecked; Check: CanEnableAutostart

[Files]
Source: "bundle\ReDeckLegacy43.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "bundle\_internal\*"; DestDir: "{app}\_internal"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "INSTALL-NOTES.txt"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\ReDeck Legacy 4.3"; Filename: "{app}\ReDeckLegacy43.exe"; WorkingDir: "{app}"
Name: "{group}\Installation notes"; Filename: "{app}\INSTALL-NOTES.txt"
Name: "{userdesktop}\ReDeck Legacy 4.3"; Filename: "{app}\ReDeckLegacy43.exe"; WorkingDir: "{app}"; Tasks: desktopicon
Name: "{userstartup}\ReDeck Legacy 4.3"; Filename: "{app}\ReDeckLegacy43.exe"; Parameters: "--autostart"; WorkingDir: "{app}"; Tasks: autostart; Check: CanEnableAutostart

[InstallDelete]
; Only the installer-managed 4.3 optional Startup shortcut, not the old Run entry.
Type: files; Name: "{userstartup}\ReDeck Legacy 4.3.lnk"; Check: ShouldRemoveStartupShortcut

[Run]
Filename: "{app}\ReDeckLegacy43.exe"; Description: "Open ReDeck Legacy 4.3"; Flags: postinstall nowait skipifsilent unchecked

[Code]
function CanEnableAutostart: Boolean;
begin
  { Never overwrite or compete with the legacy per-user Run registration. }
  Result := not RegValueExists(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Run', 'PCDeck');
end;

function ShouldRemoveStartupShortcut: Boolean;
begin
  Result := (not WizardIsTaskSelected('autostart')) or (not CanEnableAutostart());
end;
