; =============================================================================
; JoystickPxg — Script do Instalador Inno Setup 6
; =============================================================================
; Estratégia de atualização segura:
; - Atualiza apenas o motor do aplicativo (JoystickPxg.ahk, src/, version.json, docs).
; - NUNCA sobrescreve nem remove os dados do usuário:
;     * profiles\     (perfis, mapeamentos, grupos, macros e atalhos)
;     * assets\       (imagens dos botões e ícones personalizados)
;     * settings.json (preferências locais e posições das janelas)
; - Instala em {localappdata}\JoystickPxg sem exigir privilégios de administrador.
; =============================================================================

#ifndef AppVersion
  #define AppVersion "1.1.2-beta-novo-layout"
#endif

#define AppName "JoystickPxg Beta Novo Layout"
#define AppDirName "JoystickPxg-Beta-NovoLayout"
#define AppPublisher "Jeypow"
#define AppURL "https://github.com/Jeypow/JoystickPxg"
#define AppMainFile "JoystickPxg.ahk"

[Setup]
AppId={{C3E91A42-5D87-4F12-B8C3-7A14E29B6D55}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} "v{#AppVersion}"
VersionInfoVersion=1.1.2.0
VersionInfoDescription={#AppName} "v{#AppVersion}" Setup
VersionInfoProductName={#AppName} "v{#AppVersion}"
AppPublisher={#AppPublisher}
AppPublisherURL={#AppURL}
AppSupportURL={#AppURL}/issues
AppUpdatesURL={#AppURL}/releases
DefaultDirName={localappdata}\{#AppDirName}
DefaultGroupName={#AppName}
PrivilegesRequired=lowest
DisableProgramGroupPage=yes
OutputDir=v{#AppVersion}
OutputBaseFilename=JoystickPxg-Setup-v{#AppVersion}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
WizardImageFile=wizard_banner.bmp
WizardSmallImageFile=wizard_small.bmp
CloseApplications=yes
SetupIconFile=..\src\assets\app_icon.ico
UninstallDisplayName={#AppName} "v{#AppVersion}"
UninstallDisplayIcon={app}\src\assets\app_icon.ico

[Languages]
Name: "brazilianportuguese"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Dirs]
; Pastas de dados do usuário: criadas se não existirem e NUNCA removidas na desinstalação
Name: "{app}\profiles"; Flags: uninsneveruninstall
Name: "{app}\assets"; Flags: uninsneveruninstall
Name: "{app}\assets\buttons"; Flags: uninsneveruninstall
Name: "{app}\assets\buttons\skills"; Flags: uninsneveruninstall
Name: "{app}\assets\buttons\items"; Flags: uninsneveruninstall
Name: "{app}\assets\buttons\teleports"; Flags: uninsneveruninstall
Name: "{app}\assets\buttons\custom"; Flags: uninsneveruninstall
Name: "{app}\assets\icons"; Flags: uninsneveruninstall
Name: "{app}\assets\icons\groups"; Flags: uninsneveruninstall
Name: "{app}\assets\icons\widgets"; Flags: uninsneveruninstall

[Files]
; Motor do programa (sempre atualizado nas novas versões)
Source: "..\JoystickPxg.ahk"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\version.json"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\README.pt-BR.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\src\*"; DestDir: "{app}\src"; Flags: ignoreversion recursesubdirs createallsubdirs

; Documentação da pasta assets (só copia se ainda não existir; nunca sobrescreve dados do usuário)
Source: "..\assets\README.md"; DestDir: "{app}\assets"; Flags: onlyifdoesntexist uninsneveruninstall

; NOTA: profiles\*.json, assets\buttons\*, assets\icons\* e settings.json
; NÃO são empacotados aqui de propósito, garantindo que atualizações jamais
; sobrescrevam as configurações, macros ou imagens do usuário.

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppMainFile}"; WorkingDir: "{app}"; IconFilename: "{app}\src\assets\app_icon.ico"
Name: "{group}\Desinstalar {#AppName}"; Filename: "{uninstallexe}"; IconFilename: "{app}\src\assets\app_icon.ico"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppMainFile}"; WorkingDir: "{app}"; IconFilename: "{app}\src\assets\app_icon.ico"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppMainFile}"; Description: "Executar {#AppName} agora"; Flags: shellexec postinstall skipifsilent
