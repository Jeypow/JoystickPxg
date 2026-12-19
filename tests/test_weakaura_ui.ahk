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
    if (actual == expected) {
        gPassed += 1
        FileAppend("[PASS] " msg "`n", "*")
    } else {
        gFailed += 1
        FileAppend("[FAIL] " msg " | expected='" expected "' actual='" actual "'`n", "*")
    }
}

AssertTrue(cond, msg) {
    AssertEq(cond ? 1 : 0, 1, msg)
}

CreateTempBmp(path) {
    buf := Buffer(70, 0)
    NumPut("UShort", 0x4D42, buf, 0)
    NumPut("UInt", 70, buf, 2)
    NumPut("UInt", 54, buf, 10)
    NumPut("UInt", 40, buf, 14)
    NumPut("Int", 2, buf, 18)
    NumPut("Int", 2, buf, 22)
    NumPut("UShort", 1, buf, 26)
    NumPut("UShort", 24, buf, 28)
    NumPut("UInt", 16, buf, 34)
    loop 16
        NumPut("UChar", Mod(A_Index, 3) = 2 ? 200 : 40, buf, 53 + A_Index)
    f := FileOpen(path, "w")
    f.RawWrite(buf)
    f.Close()
}

TestThemeHelperPaletteOpacityAndIcons() {
    AssertEq(ThemeHelper.COLOR_BG, "FFFFFF", "ThemeHelper uses white BG #FFFFFF")
    AssertEq(ThemeHelper.COLOR_SURFACE, "F1F5F9", "ThemeHelper uses light surface #F1F5F9")
    AssertEq(ThemeHelper.COLOR_ACCENT, "16A34A", "ThemeHelper uses green accent #16A34A")
    AssertEq(ThemeHelper.COLOR_TEXT, "1E293B", "ThemeHelper uses dark text #1E293B")

    g := Gui()
    ThemeHelper.ApplyDarkWindow(g, 88)
    AssertEq(g.BackColor, "FFFFFF", "ApplyDarkWindow sets white BackColor")
    ThemeHelper.SetWindowOpacity(g, 85)
    ThemeHelper.SetWindowOpacity(g, 100)
    g.Destroy()

    hFolder := ThemeHelper.CreateSimpleFolderIcon(20, false)
    AssertTrue(hFolder != 0, "CreateSimpleFolderIcon returns valid HICON")
    if (hFolder)
        DllCall("DestroyIcon", "Ptr", hFolder)

    hCircle := ThemeHelper.CreateSimpleCircleIcon(20, "", true)
    AssertTrue(hCircle != 0, "CreateSimpleCircleIcon returns valid HICON")
    if (hCircle)
        DllCall("DestroyIcon", "Ptr", hCircle)

    tmpDir := A_Temp "\jpxg_theme_" A_TickCount "_" Random(1000, 9999)
    DirCreate(tmpDir)
    imgPath := tmpDir "\icon_test.bmp"
    try {
        CreateTempBmp(imgPath)
        hImg := ThemeHelper.CreateImageIcon(imgPath, 20)
        AssertTrue(hImg != 0, "CreateImageIcon loads custom image into HICON")
        if (hImg)
            DllCall("DestroyIcon", "Ptr", hImg)

        FileDelete(imgPath)
        AssertTrue(!FileExist(imgPath), "CreateImageIcon does not lock source file on disk")

        hInvalid := ThemeHelper.CreateImageIcon(tmpDir "\missing.png", 20)
        AssertEq(hInvalid, 0, "CreateImageIcon returns 0 for nonexistent file")
    } finally {
        try DirDelete(tmpDir, true)
    }
}

TestSidebarTreeHierarchyFilterAndDragDrop() {
    dir := A_Temp "\jpxg_tree_" A_TickCount "_" Random(1000, 9999)
    DirCreate(dir)
    g := ""
    tree := ""
    mgr := ""
    try {
        cfg := ConfigManager(dir)
        exec := ActionExecutor()
        mgr := RotationManager(cfg, exec)

        m1 := ConfigManager.CreateStandaloneWidgetMapping("Combo Fogo")
        m1["id"] := "w1"
        m1["action"]["key"] := "F1"
        cfg.AddMapping(m1)

        m2 := ConfigManager.CreateStandaloneWidgetMapping("Potion Vida")
        m2["id"] := "w2"
        m2["action"]["key"] := "F2"
        cfg.AddMapping(m2)

        gHunt := cfg.CreateWidgetGroup("Hunt")
        gPvp := cfg.CreateWidgetGroup("PvP")
        cfg.MoveWidgetToGroup("w1", gHunt["id"])

        g := Gui()
        ThemeHelper.ApplyDarkWindow(g, 90)
        tree := SidebarTree(g, cfg, mgr, exec, Map())
        tree.Refresh(false)

        AssertTrue(tree._groupNodeById.Has(gHunt["id"]), "SidebarTree renders Hunt group node")
        AssertTrue(tree._groupNodeById.Has(gPvp["id"]), "SidebarTree renders PvP group node")
        AssertTrue(tree._widgetNodeById.Has("w1") && tree._widgetNodeById.Has("w2"), "SidebarTree renders grouped and ungrouped widgets")
        AssertTrue(tree._ungroupedRootId != 0, "SidebarTree renders Sem Grupo root node")

        ; Drag-and-drop: arrastar w2 (solto) para cima do grupo Hunt
        AssertTrue(tree.HandleDropOnNode("w2", tree._groupNodeById[gHunt["id"]]), "Drop w2 onto Hunt moves w2 into Hunt")
        AssertEq(cfg.FindWidgetGroupId("w2"), gHunt["id"], "Config persisted w2 inside Hunt")

        ; Drag-and-drop: arrastar w2 para cima de si mesmo -> no-op
        AssertTrue(!tree.HandleDropOnNode("w2", tree._widgetNodeById["w2"]), "Dropping widget onto itself is safe no-op")

        ; Drag-and-drop: arrastar w1 para cima do grupo PvP
        AssertTrue(tree.HandleDropOnNode("w1", tree._groupNodeById[gPvp["id"]]), "Drop w1 onto PvP moves w1 from Hunt to PvP")
        AssertEq(cfg.FindWidgetGroupId("w1"), gPvp["id"], "w1 moved exclusively to PvP")

        ; Drag-and-drop: arrastar w1 para Sem Grupo -> retira do grupo
        AssertTrue(tree.HandleDropOnNode("w1", tree._ungroupedRootId), "Drop w1 onto Sem Grupo ungroups w1")
        AssertEq(cfg.FindWidgetGroupId("w1"), "", "w1 is now ungrouped")

        ; Busca/filtro
        tree.SetFilter("Potion")
        AssertTrue(tree._widgetNodeById.Has("w2"), "Filter 'Potion' keeps w2 visible")
        AssertTrue(!tree._widgetNodeById.Has("w1"), "Filter 'Potion' hides w1")
        tree.SetFilter("")
        AssertTrue(tree._widgetNodeById.Has("w1") && tree._widgetNodeById.Has("w2"), "Clearing filter restores both widgets")

        ; Destaque de botao pressionado
        tree.SetPressedHighlight("w1", true)
        AssertTrue(InStr(tree.GetMappingNodeLabel("w1"), "▶") > 0, "Pressed highlight adds live indicator prefix to node label")
        tree.SetPressedHighlight("w1", false)
        AssertTrue(InStr(tree.GetMappingNodeLabel("w1"), "▶") = 0, "Releasing pressed highlight clears indicator prefix")
    } finally {
        if (tree)
            try tree.Destroy()
        if (mgr)
            try mgr.CloseAll()
        if (g)
            try g.Destroy()
        try DirDelete(dir, true)
    }
}

TestInspectorPanelGroupAndWidgetModes() {
    dir := A_Temp "\jpxg_insp_" A_TickCount "_" Random(1000, 9999)
    DirCreate(dir)
    g := ""
    insp := ""
    mgr := ""
    try {
        cfg := ConfigManager(dir)
        exec := ActionExecutor()
        mgr := RotationManager(cfg, exec)

        m1 := ConfigManager.CreateStandaloneWidgetMapping("Escudo")
        m1["id"] := "w1"
        m1["action"]["key"] := "F4"
        m1["action"]["widgetWidth"] := 70
        m1["action"]["widgetHeight"] := 52
        m1["action"]["widgetLockRatio"] := 0
        m1["action"]["widgetOpacity"] := 75
        m1["action"]["cooldownSec"] := 12
        m1["action"]["cooldownDisplayMode"] := "fade_in_during_cd"
        m1["action"]["fadeDurationMs"] := 350
        cfg.AddMapping(m1)

        grp := cfg.CreateWidgetGroup("Defesa")
        cfg.MoveWidgetToGroup("w1", grp["id"])

        g := Gui()
        ThemeHelper.ApplyDarkWindow(g, 88)
        insp := InspectorPanel(g, cfg, mgr, exec, Map())

        AssertEq(insp.currentMode, "empty", "Inspector starts in empty mode")

        ; Modo Grupo
        insp.ShowGroup(grp["id"])
        AssertEq(insp.currentMode, "group", "ShowGroup switches to group mode")
        AssertEq(insp.edtGrpName.Value, "Defesa", "Group name loaded into inspector")
        AssertEq(insp.sldGrpScale.Value, 100, "Group scale loaded as 100")

        ; Alterar escala no slider do grupo
        insp.sldGrpScale.Value := 140
        insp._OnGroupScaleChanged()
        AssertEq(cfg.GetWidgetGroup(grp["id"])["scale"], 140, "Group scale slider persists 140% in ConfigManager")

        ; Modo Widget
        insp.ShowWidget("w1")
        AssertEq(insp.currentMode, "widget", "ShowWidget switches to widget mode")
        AssertEq(insp.sldWidW.Value, 70, "Widget width loaded as 70")
        AssertEq(insp.sldWidH.Value, 52, "Widget height loaded as 52")
        AssertEq(insp.sldWidOpacity.Value, 75, "Widget opacity loaded as 75")
        AssertEq(insp.ddlCdMode.Value, 3, "fade_in_during_cd selects option 3 in ddlCdMode")
        AssertEq(insp.edtCdVal.Value, "12", "Cooldown 12s loaded")
        AssertEq(insp.edtFadeMs.Value, "350", "Fade duration 350ms loaded")

        ; Alterar largura, opacidade e modo de cooldown pelo inspetor
        insp.chkWidLockRatio.Value := 0
        insp.sldWidW.Value := 110
        insp._OnWidthSliderChanged()
        insp.sldWidOpacity.Value := 90
        insp._OnOpacityChanged()
        insp.ddlCdMode.Choose(2) ; only_when_ready
        insp._SaveTimerFields()

        mSaved := cfg.FindMappingById("w1")
        AssertEq(mSaved["action"]["widgetWidth"], 110, "Width 110 saved from inspector")
        AssertEq(mSaved["action"]["widgetHeight"], 52, "Height stays 52 when lockRatio is off")
        AssertEq(mSaved["action"]["widgetOpacity"], 90, "Opacity 90 saved from inspector")
        AssertEq(mSaved["action"]["cooldownDisplayMode"], "only_when_ready", "Cooldown display mode saved as only_when_ready")

        ; Teste regressao: adicionar passo de macro pelo InspectorPanel salva delayAfterMs e holdMs
        insp.ddlMacroMode.Choose(1) ; once
        insp.ddlStepKind.Choose(1)  ; tap
        insp.edtStepKey.Value := "F1"
        insp.edtStepMs.Value := "450"
        insp._AddStep()

        insp.ddlStepKind.Choose(5)  ; mouse
        insp.edtStepMs.Value := "250"
        insp._AddStep()

        stepsSaved := cfg.FindMappingById("w1")["action"]["steps"]
        AssertEq(stepsSaved.Length, 2, "InspectorPanel._AddStep adds 2 steps")
        AssertEq(stepsSaved[1].Get("delayAfterMs", -1), 450, "Tap step saves delayAfterMs=450 for ActionExecutor")
        AssertEq(stepsSaved[1].Get("holdMs", -1), 35, "Tap step saves holdMs=35")
        AssertEq(stepsSaved[2].Get("delayAfterMs", -1), 250, "Mouse step saves delayAfterMs=250 for ActionExecutor")
        AssertTrue(InStr(insp.lvSteps.GetText(1, 4), "450 ms") > 0, "lvSteps displays 450 ms for step 1")

        ; Fallback em ActionExecutor para passos salvos anteriormente com chave 'ms'
        AssertEq(ActionExecutor._GetStepDelayAfterMs(Map("kind", "tap", "key", "a", "delayAfterMs", 320), 0), 320, "ActionExecutor reads delayAfterMs")
        AssertEq(ActionExecutor._GetStepDelayAfterMs(Map("kind", "tap", "key", "a", "ms", 600), 0), 600, "ActionExecutor falls back to legacy 'ms' key")

        ; Trocar atraso de TODOS os passos da macro de uma vez (tap, mouse e wait)
        insp.ddlStepKind.Choose(2) ; wait
        insp.edtStepMs.Value := "120"
        insp._AddStep()

        updatedCnt := insp.ApplyDelayToAllSteps(180)
        AssertEq(updatedCnt, 3, "ApplyDelayToAllSteps updates all 3 steps")
        stepsAfterBulk := cfg.FindMappingById("w1")["action"]["steps"]
        AssertEq(stepsAfterBulk[1]["delayAfterMs"], 180, "Bulk delay updates tap step delayAfterMs to 180")
        AssertEq(stepsAfterBulk[2]["delayAfterMs"], 180, "Bulk delay updates mouse step delayAfterMs to 180")
        AssertEq(stepsAfterBulk[3]["ms"], 180, "Bulk delay updates wait step ms to 180")
        AssertEq(insp.edtStepMs.Value, "180", "Bulk delay syncs edtStepMs input to 180")
        AssertTrue(InStr(insp.lvSteps.GetText(1, 4), "180 ms") > 0, "lvSteps shows updated 180 ms for step 1")
        AssertTrue(InStr(insp.lvSteps.GetText(3, 4), "180 ms") > 0, "lvSteps shows updated 180 ms for wait step 3")

        ; Passar 0ms zera delayAfterMs nos passos de acao mas preserva minimo 10ms em wait
        insp.ApplyDelayToAllSteps(0)
        AssertEq(stepsAfterBulk[1]["delayAfterMs"], 0, "Bulk delay 0 sets tap delayAfterMs=0")
        AssertEq(stepsAfterBulk[3]["ms"], 10, "Bulk delay 0 keeps safe minimum 10ms on wait step")
    } finally {
        if (insp)
            try insp.CloseSubDialogs()
        if (mgr)
            try mgr.CloseAll()
        if (g)
            try g.Destroy()
        try DirDelete(dir, true)
    }
}

TestMainWindowWeakAuraIntegrationAndRestore() {
    dir := A_Temp "\jpxg_mw_" A_TickCount "_" Random(1000, 9999)
    DirCreate(dir)
    mw := ""
    try {
        cfg := ConfigManager(dir)
        m1 := ConfigManager.CreateStandaloneWidgetMapping("Skill 1")
        m1["id"] := "w1"
        m1["action"]["key"] := "1"
        cfg.AddMapping(m1)
        g1 := cfg.CreateWidgetGroup("GrupoDefault")
        cfg.MoveWidgetToGroup("w1", g1["id"])
        cfg.SetGroupVisible(g1["id"], true)

        ; Cria segundo perfil com outro grupo visivel
        cfg.CreateProfile("Boss")
        m2 := ConfigManager.CreateStandaloneWidgetMapping("Ult Boss")
        m2["id"] := "w2"
        m2["action"]["key"] := "F5"
        cfg.AddMapping(m2)
        g2 := cfg.CreateWidgetGroup("GrupoBoss")
        cfg.MoveWidgetToGroup("w2", g2["id"])
        cfg.SetGroupVisible(g2["id"], true)

        ; Volta ao perfil default antes de abrir MainWindow
        cfg.LoadProfile("default")
        exec := ActionExecutor()
        mw := MainWindow(cfg, exec)

        AssertEq(mw.gui.BackColor, "FFFFFF", "MainWindow uses white BackColor with dark font")
        AssertEq(mw.sldWinOpacity.Value, 88, "MainWindow initializes transparency slider at 88%")

        ; Show() reabre automaticamente grupo visivel do perfil default
        mw.Show()
        AssertTrue(mw.rotationMgr.IsWindowOpen("w1"), "MainWindow.Show() automatically restores visible group widget w1")
        AssertEq(mw.inspector.currentMode, "group", "MainWindow selects first group and opens group inspector")

        ; Selecionar widget na sidebar muda inspector para modo widget
        mw.sidebar.SelectItem("widget", "w1")
        mw._OnSidebarSelect("widget", "w1")
        AssertEq(mw.inspector.currentMode, "widget", "Selecting widget in sidebar switches inspector to widget mode")

        ; Alterar transparencia da janela principal
        mw.sldWinOpacity.Value := 80
        mw._OnWindowOpacityChanged()
        AssertEq(cfg.GetMainWindowOpacity(), 80, "MainWindow transparency slider persists 80%")

        ; Troca de perfil fecha w1 e reabre w2 automaticamente
        mw.ddlProfile.Choose("Boss")
        mw._OnProfileChanged()
        AssertTrue(!mw.rotationMgr.IsWindowOpen("w1"), "Profile switch closes previous profile overlay w1")
        AssertTrue(mw.rotationMgr.IsWindowOpen("w2"), "Profile switch auto-restores new profile visible group widget w2")
    } finally {
        if (mw) {
            try mw.rotationMgr.CloseAll()
            try mw.inspector.CloseSubDialogs()
            try mw.sidebar.Destroy()
            try mw.gui.Destroy()
        }
        try DirDelete(dir, true)
    }
}

TestThemeHelperPaletteOpacityAndIcons()
TestSidebarTreeHierarchyFilterAndDragDrop()
TestInspectorPanelGroupAndWidgetModes()
TestMainWindowWeakAuraIntegrationAndRestore()

FileAppend("`nTotal: " gPassed " passed, " gFailed " failed`n", "*")
ExitApp(gFailed > 0 ? 1 : 0)
