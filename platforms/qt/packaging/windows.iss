; Inno Setup: a per-user installer, no administrator needed. Unsigned: Windows will say it doesn't know who made it.
;   iscc /DAppDir=<deployed folder> /DOutDir=<where to> /DVersion=<x.y.z> windows.iss
[Setup]
AppId={{6E0B7B52-0C1D-4E0B-9C1C-9B5A5C1C7E21}
AppName=brwsr
AppVersion={#Version}
AppPublisher=A System of Cells
AppPublisherURL=https://github.com/mbaliga/brwsr
DefaultDirName={autopf}\brwsr
DisableProgramGroupPage=yes
DisableDirPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
Compression=lzma2/max
SolidCompression=yes
OutputDir={#OutDir}
OutputBaseFilename=brwsr-{#Version}-windows-x64-unsigned
SetupIconFile=brwsr.ico
UninstallDisplayIcon={app}\brwsr.exe
WizardStyle=modern

[Files]
Source: "{#AppDir}\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{autoprograms}\brwsr"; Filename: "{app}\brwsr.exe"

; Lets Windows offer brwsr in its own "default browser" setting. Nothing is changed without you.
[Registry]
Root: HKA; Subkey: "Software\Classes\brwsr.url"; ValueType: string; ValueData: "Web address"; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\brwsr.url"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKA; Subkey: "Software\Classes\brwsr.url\shell\open\command"; ValueType: string; ValueData: """{app}\brwsr.exe"" ""%1"""
Root: HKA; Subkey: "Software\Clients\StartMenuInternet\brwsr"; ValueType: string; ValueData: "brwsr"; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Clients\StartMenuInternet\brwsr\Capabilities"; ValueType: string; ValueName: "ApplicationName"; ValueData: "brwsr"
Root: HKA; Subkey: "Software\Clients\StartMenuInternet\brwsr\Capabilities"; ValueType: string; ValueName: "ApplicationDescription"; ValueData: "A minimal, private web browser"
Root: HKA; Subkey: "Software\Clients\StartMenuInternet\brwsr\Capabilities\URLAssociations"; ValueType: string; ValueName: "http"; ValueData: "brwsr.url"
Root: HKA; Subkey: "Software\Clients\StartMenuInternet\brwsr\Capabilities\URLAssociations"; ValueType: string; ValueName: "https"; ValueData: "brwsr.url"
Root: HKA; Subkey: "Software\Clients\StartMenuInternet\brwsr\shell\open\command"; ValueType: string; ValueData: """{app}\brwsr.exe"""
Root: HKA; Subkey: "Software\RegisteredApplications"; ValueType: string; ValueName: "brwsr"; ValueData: "Software\Clients\StartMenuInternet\brwsr\Capabilities"; Flags: uninsdeletevalue

[Run]
Filename: "{app}\brwsr.exe"; Description: "Open brwsr"; Flags: nowait postinstall skipifsilent
