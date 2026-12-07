; Inno Setup 6 script for the Russian PoB PoE2. Built by build-release.ps1, which passes
; AppVersion, SourceDir (the staged release folder), OutputDir and OutputName.
;
; Installs per user (no admin rights) into %APPDATA%, like the official installer:
; the built-in updater has to be able to overwrite the program files.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef SourceDir
  #error SourceDir is not set; run tools/release/build-release.ps1
#endif
#ifndef OutputDir
  #define OutputDir "."
#endif
#ifndef OutputName
  #define OutputName "PathOfBuilding-PoE2-RU-Setup"
#endif

#define AppName "Path of Building PoE2 RU"
#define AppExe "Path of Building-PoE2.exe"

[Setup]
; Never change AppId: upgrades and uninstall find the installed copy by it.
AppId={{6F3C2B8E-5A1D-4E7B-9C42-1D8E7A0B5F31}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=legendaryguides
AppPublisherURL=https://github.com/legendaryguides/ru-pob
AppSupportURL=https://github.com/legendaryguides/ru-pob/issues
DefaultDirName={userappdata}\Path of Building PoE2 RU
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir={#OutputDir}
OutputBaseFilename={#OutputName}
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=yes
LicenseFile={#SourceDir}\LICENSE.md

[Languages]
Name: "ru"; MessagesFile: "compiler:Languages\Russian.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"; WorkingDir: "{app}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; WorkingDir: "{app}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
; The updater adds and replaces files the installer doesn't know about. Builds and settings
; are not here: in installed mode they live in Documents\Path of Building (PoE2).
Type: filesandordirs; Name: "{app}"

[Code]
procedure CurStepChanged(CurStep: TSetupStep);
begin
  // installed.cfg switches PoB to installed mode: builds and settings go to Documents
  // instead of the program folder.
  if CurStep = ssPostInstall then
    SaveStringToFile(ExpandConstant('{app}\installed.cfg'), '', False);
end;
