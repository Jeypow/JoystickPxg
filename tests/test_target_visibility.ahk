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
#Include "..\src\ui\StepStyleDialog.ahk"
#Include "..\src\ui\StepOverridesDialog.ahk"
#Include "..\src\ui\ActionEditor.ahk"
#Include "..\src\ui\DetectDialog.ahk"
#Include "..\src\ui\DeviceMonitor.ahk"
#Include "..\src\ui\GridOverlay.ahk"
#Include "..\src\ui\RotationWindow.ahk"
#Include "..\src\ui\RadialRingWindow.ahk"
#Include "..\src\ui\GroupAnchorWindow.ahk"
#Include "..\src\ui\WidgetPacksDialog.ahk"
#Include "..\src\ui\RotationManager.ahk"

global gPass := 0
global gFail := 0

AssertTrue(cond, msg) {
    global gPass, gFail
    if (cond) {
        gPass += 1
        FileAppend("  [PASS] " msg "`n", "*")
    } else {
        gFail += 1
        FileAppend("  [FAIL] " msg "`n", "*")
    }
}

AssertEq(actual, expected, msg) {
    AssertTrue(actual == expected, msg " (actual=" actual ", expected=" expected ")")
}

IsWinVisible(hwnd) {
    return !!DllCall("IsWindowVisible", "Ptr", hwnd, "Int")
}

TestShouldDisplayOverlaysTruthTable() {
    FileAppend("=== TestShouldDisplayOverlaysTruthTable ===`n", "*")

    ; Modo global (sem targetWindow): sempre exibe
    AssertEq(RotationManager.ShouldDisplayOverlays("", true, false, false), true, "Global target always shows when onlyOnTarget=true")
    AssertEq(RotationManager.ShouldDisplayOverlays("   ", true, false, false), true, "Whitespace target always shows")
    AssertEq(RotationManager.ShouldDisplayOverlays("", false, false, false), true, "Global target always shows when onlyOnTarget=false")

    ; Opcao desativada: sempre exibe mesmo com targetWindow configurada e fora do foco
    AssertEq(RotationManager.ShouldDisplayOverlays("pxgme.exe", false, false, false), true, "Disabled filter always shows outside target")

    ; Opcao ativada com targetWindow configurada:
    AssertEq(RotationManager.ShouldDisplayOverlays("pxgme.exe", true, true, false), true, "Shows when targetWindow is active")
    AssertEq(RotationManager.ShouldDisplayOverlays("pxgme.exe", true, false, true), true, "Shows when JoystickPxg itself is active")
    AssertEq(RotationManager.ShouldDisplayOverlays("pxgme.exe", true, true, true), true, "Shows when both active")
    AssertEq(RotationManager.ShouldDisplayOverlays("pxgme.exe", true, false, false), false, "Hides on Alt+Tab to another app")
}

TestConfigPersistence() {
    FileAppend("=== TestConfigPersistence ===`n", "*")
    tmpDir := A_Temp "\JoystickPxg_TargetVis_Cfg_" A_TickCount
    try {
        cfg := ConfigManager(tmpDir)
        AssertEq(cfg.IsOnlyShowWidgetsOnTargetWindow(), true, "Default onlyShowWidgetsOnTargetWindow is enabled (true)")

        cfg.SetOnlyShowWidgetsOnTargetWindow(false)
        AssertEq(cfg.IsOnlyShowWidgetsOnTargetWindow(), false, "Setting false updates in memory")

        cfg2 := ConfigManager(tmpDir)
        AssertEq(cfg2.IsOnlyShowWidgetsOnTargetWindow(), false, "Setting false persists to settings.json")

        cfg2.SetOnlyShowWidgetsOnTargetWindow(true)
        cfg3 := ConfigManager(tmpDir)
        AssertEq(cfg3.IsOnlyShowWidgetsOnTargetWindow(), true, "Setting true persists to settings.json")
    } finally {
        try DirDelete(tmpDir, true)
    }
}

TestLiveOverlayHideAndRestoreOnAltTab() {
    FileAppend("=== TestLiveOverlayHideAndRestoreOnAltTab ===`n", "*")
    tmpDir := A_Temp "\JoystickPxg_TargetVis_Live_" A_TickCount
    mgr := ""
    try {
        cfg := ConfigManager(tmpDir)
        cfg.currentProfile["targetWindow"] := "pxgme.exe"
        cfg.SaveProfile()

        m1 := cfg.AddMapping(Map(
            "id", "w_one",
            "name", "Skill 1",
            "enabled", 1,
            "backend", "Widget",
            "action", Map("type", "key", "key", "F1", "syncRotation", 1, "widgetShape", "circle")
        ))
        m2 := cfg.AddMapping(Map(
            "id", "w_two",
            "name", "Skill 2",
            "enabled", 1,
            "backend", "Widget",
            "action", Map("type", "key", "key", "F2", "syncRotation", 1, "widgetShape", "square")
        ))
        grp := cfg.CreateWidgetGroup("Combate")
        cfg.MoveWidgetToGroup(m1["id"], grp["id"])
        cfg.SetGroupRadialConfig(grp["id"], Map("radialEnabled", 1))

        exec := ActionExecutor()
        mgr := RotationManager(cfg, exec)

        state := { targetActive: true, ownActive: false }
        mgr.targetActiveCheckFn := (t) => state.targetActive
        mgr.ownProcessCheckFn := () => state.ownActive

        mgr.OpenWindow(m1["id"], 120, 120)
        mgr.SyncGroupAnchors()
        mgr.SetGridEnabled(true)

        w1 := mgr.GetWindow(m1["id"])
        anc := mgr.groupAnchors[grp["id"]]

        ; 1. Com pxgme.exe ativo, tudo deve estar visivel
        AssertEq(mgr.CheckTargetVisibility(), true, "Visible when target app is active")
        AssertEq(mgr.IsOverlaysHiddenByTarget(), false, "Not hidden when target app is active")
        AssertEq(IsWinVisible(w1.gui.Hwnd), true, "Widget 1 HWND is visible on target")
        AssertEq(IsWinVisible(anc.gui.Hwnd), true, "Group anchor HWND is visible on target")
        AssertEq(IsWinVisible(mgr.gridOverlay.gui.Hwnd), true, "GridOverlay HWND is visible on target")

        ; Abre roda radial OPie enquanto no alvo
        mgr.OpenRadialForGroup(grp["id"], "toggle_click", 300, 300)
        AssertEq(mgr.radialRing.IsOpen(), true, "OPie radial opens while target is active")

        ; 2. Simula Alt+Tab para outro programa (Chrome/Discord)
        state.targetActive := false
        state.ownActive := false
        AssertEq(mgr.CheckTargetVisibility(), false, "Returns false after Alt+Tab away")
        AssertEq(mgr.IsOverlaysHiddenByTarget(), true, "Marks overlays hidden by target")
        AssertEq(mgr.IsWindowOpen(m1["id"]), true, "Widget remains logically open (not destroyed)")
        AssertEq(w1.IsTargetHidden(), true, "Widget reports targetHidden=true")
        AssertEq(IsWinVisible(w1.gui.Hwnd), false, "Widget 1 HWND is hidden after Alt+Tab")
        AssertEq(IsWinVisible(anc.gui.Hwnd), false, "Group anchor HWND is hidden after Alt+Tab")
        AssertEq(IsWinVisible(mgr.gridOverlay.gui.Hwnd), false, "GridOverlay HWND is hidden after Alt+Tab")
        AssertEq(mgr.radialRing.IsOpen(), false, "Open OPie radial ring closes on Alt+Tab")

        ; 3. Abrir um novo widget enquanto esta fora do alvo nao deve piscar na tela
        mgr.OpenWindow(m2["id"], 220, 120)
        w2 := mgr.GetWindow(m2["id"])
        AssertEq(mgr.IsWindowOpen(m2["id"]), true, "Newly opened widget is tracked as open")
        AssertEq(w2.IsTargetHidden(), true, "Newly opened widget inherits targetHidden=true")
        AssertEq(IsWinVisible(w2.gui.Hwnd), false, "Newly opened widget starts hidden without flashing")

        ; 4. Alternar foco para o proprio JoystickPxg (configuracao): volta a mostrar tudo
        state.ownActive := true
        AssertEq(mgr.CheckTargetVisibility(), true, "Returns true when JoystickPxg window is active")
        AssertEq(IsWinVisible(w1.gui.Hwnd), true, "Widget 1 reappears when editing in JoystickPxg")
        AssertEq(IsWinVisible(w2.gui.Hwnd), true, "Widget 2 appears for first time when JoystickPxg active")
        AssertEq(IsWinVisible(anc.gui.Hwnd), true, "Group anchor reappears when JoystickPxg active")
        AssertEq(IsWinVisible(mgr.gridOverlay.gui.Hwnd), true, "GridOverlay reappears when JoystickPxg active")

        ; 5. Alt+Tab de novo e desliga opcao "So no alvo" -> deve voltar imediatamente
        state.ownActive := false
        mgr.CheckTargetVisibility()
        AssertEq(IsWinVisible(w1.gui.Hwnd), false, "Hidden again on second Alt+Tab")

        mgr.SetOnlyShowOnTargetWindow(false)
        AssertEq(mgr.IsOverlaysHiddenByTarget(), false, "Turning off option un-hides overlays immediately")
        AssertEq(IsWinVisible(w1.gui.Hwnd), true, "Widget 1 visible outside target when option disabled")

        ; 6. Religa opcao (volta a ocultar), depois limpa targetWindow (Global) -> deve voltar
        mgr.SetOnlyShowOnTargetWindow(true)
        AssertEq(IsWinVisible(w1.gui.Hwnd), false, "Re-enabling option hides widget again outside target")

        cfg.currentProfile["targetWindow"] := ""
        mgr.CheckTargetVisibility()
        AssertEq(mgr.IsOverlaysHiddenByTarget(), false, "Clearing targetWindow switches to global visibility")
        AssertEq(IsWinVisible(w1.gui.Hwnd), true, "Widget 1 visible when targetWindow is cleared")
    } finally {
        if (mgr) {
            mgr.StopTargetMonitor()
            mgr.CloseAll()
        }
        try DirDelete(tmpDir, true)
    }
}

TestShouldDisplayOverlaysTruthTable()
TestConfigPersistence()
TestLiveOverlayHideAndRestoreOnAltTab()

FileAppend("`nTotal: " gPass " passed, " gFail " failed`n", "*")
ExitApp(gFail > 0 ? 1 : 0)
