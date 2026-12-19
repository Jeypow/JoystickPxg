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

MenuContainsText(menuObj, needle) {
    hMenu := menuObj.Handle
    cnt := DllCall("GetMenuItemCount", "Ptr", hMenu, "Int")
    buf := Buffer(512, 0)
    loop cnt {
        DllCall("GetMenuStringW", "Ptr", hMenu, "UInt", A_Index - 1, "Ptr", buf, "Int", 256, "UInt", 0x0400, "Int")
        txt := StrGet(buf, "UTF-16")
        if InStr(txt, needle)
            return true
    }
    return false
}

tmpRoot := A_Temp "\JoystickPxg_export_test_" A_TickCount
installA := tmpRoot "\install_A"
installB := tmpRoot "\install_B"
installLegacy := tmpRoot "\install_legacy"
exportFile := tmpRoot "\shared_profile.json"

try {
    DirCreate(installA "\assets\buttons\skills")
    DirCreate(installA "\assets\icons\groups")
    DirCreate(installB "\assets\buttons\skills")
    DirCreate(installB "\assets\icons\groups")

    ; =========================================================================
    ; 1. Posições dos widgets salvas direto no profiles/default.json
    ; =========================================================================
    cfgA := ConfigManager(installA)
    act1 := ConfigManager.CreateDefaultAction()
    act1["type"] := "key"
    act1["key"] := "F1"
    act1["syncRotation"] := 1
    act1["circleImage"] := installA "\assets\buttons\skills\fogo.png"
    w1 := cfgA.AddMapping(Map("name", "Skill Fogo", "backend", "Widget", "icon", installA "\assets\icons\groups\w1.png", "action", act1))

    act2 := ConfigManager.CreateDefaultAction()
    act2["type"] := "macro"
    act2["triggerMode"] := "step_cycle"
    act2["syncRotation"] := 1
    act2["steps"] := [
        Map("type", "key", "key", "1", "holdMs", 35, "delayAfterMs", 100, "circleImage", installA "\assets\buttons\skills\s1.png"),
        Map("type", "key", "key", "2", "holdMs", 35, "delayAfterMs", 100, "circleImage", "")
    ]
    w2 := cfgA.AddMapping(Map("name", "Rotacao Combo", "backend", "Widget", "action", act2))

    grp := cfgA.CreateWidgetGroup("Combate")
    cfgA.SetGroupIcon(grp["id"], installA "\assets\icons\groups\combate.png")
    cfgA.SetGroupVisible(grp["id"], true)
    cfgA.MoveWidgetToGroup(w1["id"], grp["id"])
    cfgA.MoveWidgetToGroup(w2["id"], grp["id"])

    cfgA.SetRotationWindowPos(w1["id"], 310, 220)
    cfgA.SetRotationWindowPos(w2["id"], 640, 410)

    ; Confirma que widgetPositions foi gravado diretamente em profiles/default.json
    rawProfileA := Json.Parse(FileRead(installA "\profiles\default.json", "UTF-8"))
    AssertTrue(rawProfileA.Has("widgetPositions"), "profiles/default.json contem widgetPositions")
    AssertEq(rawProfileA["widgetPositions"][w1["id"]]["x"], 310, "w1.x salvo no JSON do perfil")
    AssertEq(rawProfileA["widgetPositions"][w1["id"]]["y"], 220, "w1.y salvo no JSON do perfil")
    AssertEq(rawProfileA["widgetPositions"][w2["id"]]["x"], 640, "w2.x salvo no JSON do perfil")
    AssertEq(rawProfileA["widgetPositions"][w2["id"]]["y"], 410, "w2.y salvo no JSON do perfil")

    ; =========================================================================
    ; 2. Cópia direta de profiles/default.json para outra instalação SEM settings.json
    ; =========================================================================
    DirCreate(installB "\profiles")
    FileCopy(installA "\profiles\default.json", installB "\profiles\default.json", true)
    AssertTrue(!FileExist(installB "\settings.json"), "Instalacao B começa sem settings.json")

    cfgBDirect := ConfigManager(installB)
    posB1 := cfgBDirect.GetRotationWindowPos(w1["id"])
    posB2 := cfgBDirect.GetRotationWindowPos(w2["id"])
    AssertTrue(posB1 is Map, "Instalacao B le posicao de w1 apenas do arquivo de perfil")
    AssertEq(posB1["x"], 310, "Instalacao B preserva w1.x=310")
    AssertEq(posB1["y"], 220, "Instalacao B preserva w1.y=220")
    AssertEq(posB2["x"], 640, "Instalacao B preserva w2.x=640")
    AssertEq(posB2["y"], 410, "Instalacao B preserva w2.y=410")

    ; Abre os widgets na Instalacao B e valida coordenadas reais da janela
    execB := ActionExecutor()
    rmB := RotationManager(cfgBDirect, execB)
    rmB.RestoreVisibleWidgets()
    AssertTrue(rmB.IsWindowOpen(w1["id"]), "w1 reaberto na Instalacao B")
    AssertTrue(rmB.IsWindowOpen(w2["id"]), "w2 reaberto na Instalacao B")
    b1 := rmB.windows[w1["id"]].GetBounds()
    b2 := rmB.windows[w2["id"]].GetBounds()
    AssertEq(b1.x, 310, "Janela real de w1 abriu em x=310")
    AssertEq(b1.y, 220, "Janela real de w1 abriu em y=220")
    AssertEq(b2.x, 640, "Janela real de w2 abriu em x=640")
    AssertEq(b2.y, 410, "Janela real de w2 abriu em y=410")
    rmB.CloseAll()

    ; =========================================================================
    ; 3. Migração automática de posições legadas (somente em settings.json)
    ; =========================================================================
    DirCreate(installLegacy "\profiles")
    legacyProf := Map(
        "name", "default",
        "targetWindow", "",
        "mappings", [
            Map("id", "map_leg_1", "name", "Legado", "backend", "Widget", "action", ConfigManager.CreateDefaultAction())
        ]
    )
    legacySet := Map(
        "lastProfile", "default",
        "rotationWindows", Map("map_leg_1", Map("x", 505, "y", 333))
    )
    f1 := FileOpen(installLegacy "\profiles\default.json", "w", "UTF-8-RAW")
    f1.Write(Json.Stringify(legacyProf, 2))
    f1.Close()
    f2 := FileOpen(installLegacy "\settings.json", "w", "UTF-8-RAW")
    f2.Write(Json.Stringify(legacySet, 2))
    f2.Close()

    cfgLeg := ConfigManager(installLegacy)
    posLeg := cfgLeg.GetRotationWindowPos("map_leg_1")
    AssertTrue(posLeg is Map, "Posicao legada carregada")
    AssertEq(posLeg["x"], 505, "Posicao legada x=505")
    AssertEq(posLeg["y"], 333, "Posicao legada y=333")
    rawLegAfter := Json.Parse(FileRead(installLegacy "\profiles\default.json", "UTF-8"))
    AssertTrue(rawLegAfter.Has("widgetPositions") && rawLegAfter["widgetPositions"].Has("map_leg_1"), "Posicao legada migrada para profiles/default.json")

    ; =========================================================================
    ; 4. Exportação completa -> Importação em outra instalação (com caminhos portáteis)
    ; =========================================================================
    expRes := cfgA.ExportProfile(exportFile)
    AssertTrue(expRes["ok"], "ExportProfile retorna ok=true")
    AssertEq(expRes["widgets"], 2, "ExportProfile reporta 2 widgets")
    AssertEq(expRes["groups"], 1, "ExportProfile reporta 1 grupo")
    AssertEq(expRes["positions"], 2, "ExportProfile reporta 2 posicoes salvas")
    AssertTrue(FileExist(exportFile), "Arquivo exportado criado em disco")

    exportedJson := Json.Parse(FileRead(exportFile, "UTF-8"))
    AssertEq(exportedJson["_exportFormat"], "joystickpxg-profile-v1", "Export inclui _exportFormat")
    AssertEq(exportedJson["mappings"][1]["action"]["circleImage"], "assets\buttons\skills\fogo.png", "Export converte circleImage para caminho relativo portatil")
    AssertEq(exportedJson["mappings"][1]["icon"], "assets\icons\groups\w1.png", "Export converte icon do widget para caminho relativo portatil")
    AssertEq(exportedJson["mappings"][2]["action"]["steps"][1]["circleImage"], "assets\buttons\skills\s1.png", "Export converte circleImage do passo para caminho relativo portatil")
    AssertEq(exportedJson["widgetGroups"][1]["icon"], "assets\icons\groups\combate.png", "Export converte icon do grupo para caminho relativo portatil")

    ; Importa na Instalacao B como novo perfil "perfil_amigo"
    impRes := cfgBDirect.ImportProfile(exportFile, "perfil_amigo", false)
    AssertTrue(impRes["ok"], "ImportProfile retorna ok=true")
    AssertEq(impRes["profileName"], "perfil_amigo", "ImportProfile cria perfil com nome escolhido")
    AssertEq(impRes["widgets"], 2, "ImportProfile restaura 2 widgets")
    AssertEq(impRes["groups"], 1, "ImportProfile restaura 1 grupo")
    AssertEq(impRes["positions"], 2, "ImportProfile restaura 2 posicoes")
    AssertEq(cfgBDirect.currentProfileName, "perfil_amigo", "ImportProfile ativa o perfil importado")

    ; Caminhos portáteis resolvidos para a pasta da Instalacao B
    impW1 := cfgBDirect.FindMappingById(w1["id"])
    impW2 := cfgBDirect.FindMappingById(w2["id"])
    impGrp := cfgBDirect.GetWidgetGroup(grp["id"])
    AssertEq(impW1["action"]["circleImage"], installB "\assets\buttons\skills\fogo.png", "Import resolve circleImage para pasta da Instalacao B")
    AssertEq(impW1["icon"], installB "\assets\icons\groups\w1.png", "Import resolve icon do widget para pasta da Instalacao B")
    AssertEq(impW2["action"]["steps"][1]["circleImage"], installB "\assets\buttons\skills\s1.png", "Import resolve circleImage do passo para pasta da Instalacao B")
    AssertEq(impGrp["icon"], installB "\assets\icons\groups\combate.png", "Import resolve icon do grupo para pasta da Instalacao B")

    ; Posições restauradas no perfil importado
    AssertEq(cfgBDirect.GetRotationWindowPos(w1["id"])["x"], 310, "Perfil importado preserva w1.x=310")
    AssertEq(cfgBDirect.GetRotationWindowPos(w2["id"])["y"], 410, "Perfil importado preserva w2.y=410")

    ; Proteção contra sobrescrita quando overwrite=false
    dupRes := cfgBDirect.ImportProfile(exportFile, "perfil_amigo", false)
    AssertTrue(!dupRes["ok"], "ImportProfile com overwrite=false bloqueia duplicado")
    AssertTrue(dupRes["exists"], "ImportProfile sinaliza exists=true")

    ; Erro limpo para arquivo inválido
    badFile := tmpRoot "\invalido.json"
    fb := FileOpen(badFile, "w", "UTF-8-RAW")
    fb.Write('{"foo":"bar"}')
    fb.Close()
    badRes := cfgBDirect.ImportProfile(badFile, "ruim", true)
    AssertTrue(!badRes["ok"], "ImportProfile rejeita JSON sem mappings")

    ; =========================================================================
    ; 5. Menu Perfis no MainWindow
    ; =========================================================================
    mw := MainWindow(cfgBDirect, execB)
    AssertTrue(mw.profileMenu is Menu, "MainWindow cria menu Perfis")
    AssertTrue(MenuContainsText(mw.profileMenu, "Exportar perfil atual"), "Menu Perfis contem Exportar perfil atual")
    AssertTrue(MenuContainsText(mw.profileMenu, "Importar perfil"), "Menu Perfis contem Importar perfil")
    mw.gui.Destroy()
} finally {
    try DirDelete(tmpRoot, true)
}

FileAppend("test_profile_export: " gPassed " passed, " gFailed " failed`n", "**")
ExitApp(gFailed > 0 ? 1 : 0)
