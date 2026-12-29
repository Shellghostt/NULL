; Compile using approved Inno Setup 7.1.1. No signing credentials in this file.
#ifndef BundleDir
  #error BundleDir must point to a complete Flutter Windows release bundle
#endif
#ifndef OutputDir
  #error OutputDir is required
#endif
#ifndef AppVersion
  #error AppVersion is required
#endif

[Setup]
AppId={{619C876E-6EA7-4DBD-9170-7F2BEFB68CA0}
AppName=NULL
AppVersion={#AppVersion}
AppPublisher=Shellghostt
DefaultDirName={localappdata}\Programs\NULL
DefaultGroupName=NULL
AllowNoIcons=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.22000
OutputDir={#OutputDir}
OutputBaseFilename=NULL-{#AppVersion}-windows-x64-preview-setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
UninstallDisplayIcon={app}\null_vault.exe
SetupIconFile=..\..\app\windows\runner\resources\app_icon.ico
CloseApplications=yes
RestartApplications=no

[Files]
Source: "{#BundleDir}\*"; DestDir: "{app}"; Excludes: "*.sqlite,*.sqlite-*,*.db,*.p12,*.jks,*.keystore,.env,.dev.vars"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\NULL"; Filename: "{app}\null_vault.exe"

; Deliberately no UninstallDelete entries for vault/application-support data.
; Install/uninstall validation must use an isolated test Windows account.
