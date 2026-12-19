#Requires AutoHotkey v2.0
#SingleInstance Force

OnError((err, mode) => (
    FileAppend("[ERROR] " err.Message " (" err.What " at " err.File ":" err.Line ")`n", "**"),
    ExitApp(1)
))

#Include "..\src\utils\Json.ahk"
#Include "..\src\input\HidRawInput.ahk"
#Include "..\src\input\XInputEngine.ahk"
#Include "..\src\input\WinMMJoystick.ahk"
#Include "..\src\input\KeyboardSync.ahk"
#Include "..\src\core\ConfigManager.ahk"
#Include "..\src\core\UpdateManager.ahk"
#Include "..\src\core\ActionExecutor.ahk"
#Include "..\src\core\InputManager.ahk"
#Include "..\src\ui\ThemeHelper.ahk"
#Include "..\src\ui\DetectDialog.ahk"
#Include "..\src\ui\StepStyleDialog.ahk"
#Include "..\src\ui\StepOverridesDialog.ahk"
#Include "..\src\ui\ActionEditor.ahk"
#Include "..\src\ui\DeviceMonitor.ahk"
#Include "..\src\ui\GridOverlay.ahk"
#Include "..\src\ui\RotationWindow.ahk"
#Include "..\src\ui\WidgetPacksDialog.ahk"
#Include "..\src\ui\RotationManager.ahk"
#Include "..\src\ui\SidebarTree.ahk"
#Include "..\src\ui\InspectorPanel.ahk"
#Include "..\src\ui\MainWindow.ahk"

global gPassed := 0
global gFailed := 0

AssertEq(actual, expected, msg) {
    global gPassed, gFailed
    if (actual = expected) {
        gPassed += 1
    } else {
        gFailed += 1
        FileAppend("[FAIL] " msg " | expected='" expected "' actual='" actual "'`n", "**")
    }
}

AssertTrue(cond, msg) {
    global gPassed, gFailed
    if (cond) {
        gPassed += 1
    } else {
        gFailed += 1
        FileAppend("[FAIL] " msg "`n", "**")
    }
}

WriteFileUtf8(path, content) {
    SplitPath(path, , &parent)
    if (parent != "" && !DirExist(parent))
        DirCreate(parent)
    f := FileOpen(path, "w", "UTF-8-RAW")
    f.Write(content)
    f.Close()
}

; =============================================================================
; 1. Normalização e Comparação Semântica de Versões
; =============================================================================
AssertEq(UpdateManager.NormalizeVersion("v1.2.3"), "1.2.3", "NormalizeVersion remove prefixo v")
AssertEq(UpdateManager.NormalizeVersion("  V2.0.1 "), "2.0.1", "NormalizeVersion remove V e espaços")

AssertEq(UpdateManager.CompareVersions("1.0.0", "1.0.0"), 0, "Versões iguais")
AssertEq(UpdateManager.CompareVersions("v1.0.0", "1.0.1"), -1, "Patch mais novo remoto")
AssertEq(UpdateManager.CompareVersions("1.0.9", "1.1.0"), -1, "Minor mais novo remoto")
AssertEq(UpdateManager.CompareVersions("1.9.9", "2.0.0"), -1, "Major mais novo remoto")
AssertEq(UpdateManager.CompareVersions("1.2.0", "1.1.9"), 1, "Local mais novo que remoto")
AssertEq(UpdateManager.CompareVersions("1.0", "1.0.1"), -1, "Segmentos diferentes (1.0 < 1.0.1)")
AssertEq(UpdateManager.CompareVersions("1.0.0-beta", "1.0.0"), -1, "Pre-release menor que release final")
AssertEq(UpdateManager.CompareVersions("1.0.0", "1.0.0-beta"), 1, "Release final maior que pre-release")

; =============================================================================
; 2. Parsing de Manifesto JSON
; =============================================================================
mOk := UpdateManager.ParseManifestJson('{"version":"v1.1.0","channel":"main","notes":"Fix cooldown","downloadUrl":"https://example.com/app.zip"}')
AssertTrue(mOk is Map, "ParseManifestJson retorna Map válido")
AssertEq(mOk["version"], "1.1.0", "Manifesto normaliza versão")
AssertEq(mOk["channel"], "main", "Manifesto lê channel")
AssertEq(mOk["notes"], "Fix cooldown", "Manifesto lê notes")
AssertEq(mOk["downloadUrl"], "https://example.com/app.zip", "Manifesto lê downloadUrl")

AssertEq(UpdateManager.ParseManifestJson('{"notes":"sem versao"}'), "", "Manifesto sem version retorna vazio")
AssertEq(UpdateManager.ParseManifestJson('{json quebrado'), "", "JSON inválido retorna vazio")

; =============================================================================
; 3. Proteção de Caminhos de Dados do Usuário
; =============================================================================
AssertTrue(UpdateManager.IsProtectedRelativePath("profiles"), "profiles protegido")
AssertTrue(UpdateManager.IsProtectedRelativePath("profiles\default.json"), "profiles\\default.json protegido")
AssertTrue(UpdateManager.IsProtectedRelativePath("profiles/meu_perfil.json"), "profiles/meu_perfil.json protegido")
AssertTrue(UpdateManager.IsProtectedRelativePath("assets"), "assets protegido")
AssertTrue(UpdateManager.IsProtectedRelativePath("assets\buttons\skills\fire.png"), "assets\\buttons\\... protegido")
AssertTrue(UpdateManager.IsProtectedRelativePath("settings.json"), "settings.json protegido")
AssertTrue(UpdateManager.IsProtectedRelativePath(".git\HEAD"), ".git protegido")
AssertTrue(UpdateManager.IsProtectedRelativePath("crash.log"), "*.log protegido")

AssertTrue(!UpdateManager.IsProtectedRelativePath("JoystickPxg.ahk"), "JoystickPxg.ahk pode ser atualizado")
AssertTrue(!UpdateManager.IsProtectedRelativePath("src\core\UpdateManager.ahk"), "src\\*.ahk pode ser atualizado")
AssertTrue(!UpdateManager.IsProtectedRelativePath("version.json"), "version.json pode ser atualizado")
AssertTrue(!UpdateManager.IsProtectedRelativePath("installer\JoystickPxg.iss"), "installer\\* pode ser atualizado")
AssertTrue(!UpdateManager.IsProtectedRelativePath("scripts\build_release.ps1"), "scripts\\* pode ser atualizado")

; =============================================================================
; 4. Teste End-to-End de Atualização Segura (Preservação de Dados)
; =============================================================================
tmpRoot := A_Temp "\JoystickPxg_updater_test_" A_TickCount
targetDir := tmpRoot "\user_install"
sourceExtractDir := tmpRoot "\downloaded_extract"
sourceNested := sourceExtractDir "\JoystickPxg-teste"

try {
    ; Estado atual do usuário (v1.0.0 + perfis + imagens + settings personalizados)
    WriteFileUtf8(targetDir "\JoystickPxg.ahk", "; OLD ENGINE 1.0.0")
    WriteFileUtf8(targetDir "\version.json", '{"version":"1.0.0"}')
    WriteFileUtf8(targetDir "\src\core\Dummy.ahk", "; OLD DUMMY")
    WriteFileUtf8(targetDir "\profiles\default.json", '{"name":"default","custom":"MEU_PERFIL_PADRAO"}')
    WriteFileUtf8(targetDir "\profiles\meu_personagem.json", '{"name":"meu_personagem","macros":[1,2,3]}')
    WriteFileUtf8(targetDir "\assets\buttons\skills\minha_skill.png", "PNG_BINARIO_DO_USUARIO_12345")
    WriteFileUtf8(targetDir "\assets\README.md", "README CUSTOMIZADO PELO USUARIO")
    WriteFileUtf8(targetDir "\settings.json", '{"lastProfile":"meu_personagem","rotationLocked":1}')

    ; Pacote extraído do GitHub (v1.0.1 contendo também arquivos stock em profiles/assets/settings)
    WriteFileUtf8(sourceNested "\JoystickPxg.ahk", "; NEW ENGINE 1.0.1")
    WriteFileUtf8(sourceNested "\version.json", '{"version":"1.0.1","notes":"Bugfix"}')
    WriteFileUtf8(sourceNested "\README.md", "# NEW README 1.0.1")
    WriteFileUtf8(sourceNested "\src\core\Dummy.ahk", "; NEW DUMMY 1.0.1")
    WriteFileUtf8(sourceNested "\src\core\NewFeature.ahk", "; NEW MODULE 1.0.1")
    WriteFileUtf8(sourceNested "\profiles\default.json", '{"name":"default","custom":"ESTOQUE_NAO_DEVE_SOBRESCREVER"}')
    WriteFileUtf8(sourceNested "\assets\buttons\skills\minha_skill.png", "ESTOQUE_NAO_DEVE_SOBRESCREVER")
    WriteFileUtf8(sourceNested "\assets\README.md", "ESTOQUE_README_NAO_DEVE_SOBRESCREVER")
    WriteFileUtf8(sourceNested "\settings.json", '{"lastProfile":"default","rotationLocked":0}')

    ; Localização de raiz aninhada
    foundRoot := UpdateManager.FindExtractedAppRoot(sourceExtractDir)
    AssertEq(foundRoot, sourceNested, "FindExtractedAppRoot detecta pasta aninhada do GitHub")

    ; Aplica atualização segura
    res := UpdateManager.ApplySafeUpdateFromDir(sourceExtractDir, targetDir)
    AssertTrue(res["ok"], "ApplySafeUpdateFromDir retorna ok=true")
    AssertTrue(res["updatedFiles"] >= 5, "Pelo menos 5 arquivos do motor atualizados")

    ; Verifica que o MOTOR foi atualizado
    AssertEq(FileRead(targetDir "\JoystickPxg.ahk", "UTF-8"), "; NEW ENGINE 1.0.1", "JoystickPxg.ahk atualizado")
    AssertEq(FileRead(targetDir "\src\core\Dummy.ahk", "UTF-8"), "; NEW DUMMY 1.0.1", "src\\core\\Dummy.ahk atualizado")
    AssertEq(FileRead(targetDir "\src\core\NewFeature.ahk", "UTF-8"), "; NEW MODULE 1.0.1", "Novo módulo copiado")
    AssertEq(FileRead(targetDir "\README.md", "UTF-8"), "# NEW README 1.0.1", "README.md atualizado")
    umAfter := UpdateManager(targetDir)
    AssertEq(umAfter.GetLocalVersion(), "1.0.1", "version.json atualizado para 1.0.1")

    ; Verifica que TODOS os DADOS DO USUÁRIO foram preservados intactos
    AssertEq(FileRead(targetDir "\profiles\default.json", "UTF-8"), '{"name":"default","custom":"MEU_PERFIL_PADRAO"}', "profiles\\default.json preservado intacto")
    AssertEq(FileRead(targetDir "\profiles\meu_personagem.json", "UTF-8"), '{"name":"meu_personagem","macros":[1,2,3]}', "Perfil customizado preservado intacto")
    AssertEq(FileRead(targetDir "\assets\buttons\skills\minha_skill.png", "UTF-8"), "PNG_BINARIO_DO_USUARIO_12345", "Imagem do usuário em assets/ preservada intacta")
    AssertEq(FileRead(targetDir "\assets\README.md", "UTF-8"), "README CUSTOMIZADO PELO USUARIO", "assets/README.md não sobrescrito")
    AssertEq(FileRead(targetDir "\settings.json", "UTF-8"), '{"lastProfile":"meu_personagem","rotationLocked":1}', "settings.json preservado intacto")

    ; Verifica que subpastas ausentes de assets/ foram garantidas automaticamente
    AssertTrue(DirExist(targetDir "\assets\icons\widgets"), "Subpasta assets\\icons\\widgets criada automaticamente")
    AssertTrue(DirExist(targetDir "\assets\buttons\teleports"), "Subpasta assets\\buttons\\teleports criada automaticamente")

    ; Diretório inválido retorna erro limpo
    badRes := UpdateManager.ApplySafeUpdateFromDir(tmpRoot "\inexistente", targetDir)
    AssertTrue(!badRes["ok"], "Diretório de origem inválido retorna ok=false")

    ; =========================================================================
    ; 5. Integração com ConfigManager e MainWindow
    ; =========================================================================
    cfg := ConfigManager(targetDir)
    AssertEq(cfg.settings.Get("checkUpdatesOnStartup", -1), 1, "checkUpdatesOnStartup padrão é 1")

    ex := ActionExecutor()
    mw := MainWindow(cfg, ex)
    AssertTrue(mw.updater is UpdateManager, "MainWindow instancia UpdateManager")
    AssertEq(mw.updater.GetLocalVersion(), "1.0.1", "MainWindow lê versão local do version.json")
    AssertTrue(mw.updateMenu is Menu, "MainWindow cria menu Atualizações")

    mw._ToggleAutoUpdateCheck()
    AssertEq(cfg.settings.Get("checkUpdatesOnStartup", -1), 0, "Toggle desativa checkUpdatesOnStartup")
    cfgReloaded := ConfigManager(targetDir)
    AssertEq(cfgReloaded.settings.Get("checkUpdatesOnStartup", -1), 0, "checkUpdatesOnStartup=0 persistido em settings.json")

    mw._ToggleAutoUpdateCheck()
    AssertEq(cfg.settings.Get("checkUpdatesOnStartup", -1), 1, "Toggle reativa checkUpdatesOnStartup")

    mw.gui.Destroy()
} finally {
    try DirDelete(tmpRoot, true)
}

FileAppend("test_updater: " gPassed " passed, " gFailed " failed`n", "**")
ExitApp(gFailed > 0 ? 1 : 0)
