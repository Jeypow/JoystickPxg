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
        FileAppend("[FAIL] " msg " | expected='" String(expected) "' actual='" String(actual) "'`n", "*")
    }
}

AssertTrue(cond, msg) {
    AssertEq(!!cond, true, msg)
}

CreateTempDir() {
    dir := A_Temp "\JoystickPxg_MultiRot_" A_TickCount "_" Random(1000, 9999)
    DirCreate(dir)
    return dir
}

class RecordingActionExecutor extends ActionExecutor {
    sent := []

    _SendRaw(str) {
        this.sent.Push(str)
    }

    ClearSent() {
        this.sent := []
    }
}

MakeCycleMacro(name, inputId, keys, circleSize := 50, orientation := "vertical") {
    steps := []
    for k in keys
        steps.Push(Map("kind", "tap", "key", k, "modifiers", [], "holdMs", 15, "delayAfterMs", 0))
    return Map(
        "name", name,
        "backend", "XInput",
        "deviceId", "XINPUT_0",
        "inputId", inputId,
        "inputLabel", inputId,
        "enabled", 1,
        "action", Map(
            "type", "macro",
            "triggerMode", "step_cycle",
            "syncRotation", 1,
            "rotationCircleSize", circleSize,
            "rotationOrientation", orientation,
            "steps", steps
        )
    )
}

TestConfigMultipleSyncedMacrosAndPositions() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)
        m1 := cfg.AddMapping(MakeCycleMacro("Rot 2", "A", ["F1", "F2"], 40, "vertical"))
        m2 := cfg.AddMapping(MakeCycleMacro("Rot 8", "B", ["1", "2", "3", "4", "5", "6", "7", "8"], 64, "horizontal"))
        m3 := cfg.AddMapping(MakeCycleMacro("Rot 3", "X", ["q", "w", "e"], 50, "vertical"))

        synced := cfg.FindRotationSyncedMacros()
        AssertEq(synced.Length, 3, "ConfigManager allows multiple synced rotation macros simultaneously")

        ; Verifica que m1 nao foi desmarcado quando m2 e m3 foram adicionados
        AssertEq(cfg.FindMappingById(m1["id"])["action"]["syncRotation"], 1, "First macro keeps syncRotation=1")
        AssertEq(cfg.FindMappingById(m2["id"])["action"]["rotationCircleSize"], 64, "Persisted circleSize=64")
        AssertEq(cfg.FindMappingById(m2["id"])["action"]["rotationOrientation"], "horizontal", "Persisted orientation=horizontal")

        ; Persistencia individual de posicao por mappingId
        cfg.SetRotationWindowPos(m1["id"], 120, 140)
        cfg.SetRotationWindowPos(m2["id"], 320, 200)

        cfg2 := ConfigManager(tmp)
        p1 := cfg2.GetRotationWindowPos(m1["id"])
        p2 := cfg2.GetRotationWindowPos(m2["id"])
        AssertTrue(p1 is Map && p1["x"] == 120 && p1["y"] == 140, "Window pos for m1 persisted")
        AssertTrue(p2 is Map && p2["x"] == 320 && p2["y"] == 200, "Window pos for m2 persisted")

        ; Remover m1 limpa sua posicao salva
        cfg2.RemoveMapping(1)
        AssertEq(cfg2.GetRotationWindowPos(m1["id"]), "", "RemoveMapping clears saved window pos for deleted mapping")
        AssertEq(cfg2.FindRotationSyncedMacros().Length, 2, "Remaining synced macros count is 2")
    } finally {
        try DirDelete(tmp, true)
    }
}

TestActionEditorSliderOrientationAndNoSixLimit() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)
        m := cfg.AddMapping(MakeCycleMacro("Rot 8", "A", ["1", "2", "3", "4", "5", "6", "7", "8"], 66, "horizontal"))

        ed := ActionEditor(0, m, "", cfg)
        try {
            AssertEq(ed.chkMacroRotation.Value, 1, "Editor checks rotation checkbox")
            AssertEq(ed.sldCircleSize.Value, 66, "Editor slider loads saved circleSize=66")
            AssertEq(ed.ddlRotationOrientation.Value, 2, "Editor loads horizontal orientation (2)")
            AssertTrue(ed.sldCircleSize.Enabled, "Slider enabled when step_cycle + syncRotation checked")
            AssertTrue(ed.ddlRotationOrientation.Enabled, "Orientation dropdown enabled when step_cycle + syncRotation checked")

            ; Sem limite fixo de 6 acoes
            AssertTrue(ed.macroSteps.Length = 8, "Editor supports >6 actions in rotation macro")

            ; Desmarcar checkbox desabilita slider e orientacao
            ed.chkMacroRotation.Value := 0
            ed._UpdateModeStates()
            AssertEq(ed.sldCircleSize.Enabled, false, "Slider disables when rotation checkbox unchecked")
            AssertEq(ed.ddlRotationOrientation.Enabled, false, "Orientation disables when rotation checkbox unchecked")
        } finally {
            ed.Close()
        }
    } finally {
        try DirDelete(tmp, true)
    }
}

TestTransparentLayeredWindowVerticalHorizontalAndMultiple() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)
        exec := RecordingActionExecutor()
        exec.Configure("Event", 15)

        mVert2 := cfg.AddMapping(MakeCycleMacro("Botao 2", "A", ["F1", "F2"], 44, "vertical"))
        mHoriz4 := cfg.AddMapping(MakeCycleMacro("Botao 4", "B", ["1", "2", "3", "4"], 60, "horizontal"))
        mVert8 := cfg.AddMapping(MakeCycleMacro("Botao 8", "X", ["a", "b", "c", "d", "e", "f", "g", "h"], 36, "vertical"))

        mgr := RotationManager(cfg, exec)
        exec.stepCycleCallback := (mid, stepIdx, total) => mgr.OnMacroStepExecuted(mid, stepIdx)

        ; Abre todas simultaneamente
        mgr.OpenAll()
        AssertEq(mgr.GetOpenCount(), 3, "RotationManager opens all 3 rotation windows simultaneously")

        w2 := mgr.GetWindow(mVert2["id"])
        w4 := mgr.GetWindow(mHoriz4["id"])
        w8 := mgr.GetWindow(mVert8["id"])

        ; Verifica quantidade dinamica de circulos e tamanho configurado
        AssertEq(w2._lastLayout.circles.Length, 2, "2-action macro renders exactly 2 circles")
        AssertEq(w2._lastLayout.baseDiameter, 44, "w2 uses configured circle size 44px")
        AssertTrue(w2._lastLayout.height > w2._lastLayout.width, "Vertical window is taller than wide")

        AssertEq(w4._lastLayout.circles.Length, 4, "4-action macro renders exactly 4 circles")
        AssertEq(w4._lastLayout.baseDiameter, 60, "w4 uses configured circle size 60px")
        AssertTrue(w4._lastLayout.width > w4._lastLayout.height, "Horizontal window is wider than tall")
        AssertTrue(w4._lastLayout.circles[2].cx > w4._lastLayout.circles[1].cx, "Horizontal circles advance left-to-right")

        AssertEq(w8._lastLayout.circles.Length, 8, "8-action macro renders exactly 8 circles")
        AssertEq(w8._lastLayout.baseDiameter, 36, "w8 uses configured circle size 36px")

        ; Verifica WS_EX_TOPMOST (0x8), WS_EX_LAYERED (0x80000) e sucesso real do UpdateLayeredWindow
        ex2 := WinGetExStyle(w2.gui.Hwnd)
        AssertTrue((ex2 & 0x8) != 0, "Transparent RotationWindow is AlwaysOnTop")
        AssertTrue((ex2 & 0x80000) != 0, "Transparent RotationWindow uses WS_EX_LAYERED")
        AssertTrue(w2._lastRenderOk, "UpdateLayeredWindow succeeded for transparent window")

        ; Verifica independencia de estado entre as 3 janelas simultaneas
        exec.HandleMapping(mVert2, true)
        Sleep(30)
        AssertEq(w2.activeSlot, 1, "Pressing mVert2 activates circle 1 in w2")
        AssertEq(w4.activeSlot, 0, "Pressing mVert2 does not affect w4")
        AssertEq(w2._lastLayout.circles[1].diameter, 49, "Active circle in w2 grows +5px (44 -> 49)")

        exec.HandleMapping(mHoriz4, true)
        exec.HandleMapping(mHoriz4, true)
        Sleep(30)
        AssertEq(w4.activeSlot, 2, "Two presses on mHoriz4 activate circle 2 in w4")
        AssertEq(w4._lastLayout.circles[2].diameter, 65, "Active circle in w4 grows +5px (60 -> 65)")
        AssertEq(w2.activeSlot, 1, "Pressing mHoriz4 does not reset w2")

        ; Alternar orientacao dinamicamente em w2 (vertical -> horizontal)
        w2.SetOrientation("horizontal")
        AssertTrue(w2._lastLayout.width > w2._lastLayout.height, "SetOrientation switches w2 to horizontal live")
        AssertEq(cfg.FindMappingById(mVert2["id"])["action"]["rotationOrientation"], "horizontal", "SetOrientation persists in profile")

        ; Fechar uma janela nao fecha as outras nem desliga GDI+
        mgr.CloseWindow(mVert2["id"])
        AssertEq(mgr.GetOpenCount(), 2, "Closing 1 window leaves the other 2 open")
        exec.HandleMapping(mHoriz4, true)
        Sleep(30)
        AssertEq(w4.activeSlot, 3, "Remaining window w4 continues rendering after closing w2")

        mgr.CloseAll()
        AssertEq(mgr.GetOpenCount(), 0, "CloseAll closes all windows")
    } finally {
        try DirDelete(tmp, true)
    }
}

TestMainWindowMultiRotationSubmenu() {
    tmp := CreateTempDir()
    mw := ""
    try {
        cfg := ConfigManager(tmp)
        exec := RecordingActionExecutor()
        m1 := cfg.AddMapping(MakeCycleMacro("Skill A", "A", ["F1", "F2"], 50, "vertical"))
        m2 := cfg.AddMapping(MakeCycleMacro("Skill B", "B", ["1", "2", "3"], 45, "horizontal"))

        mw := MainWindow(cfg, exec)
        mw.RefreshUI()

        mw.rotationMgr.OpenAll()
        AssertEq(mw.rotationMgr.GetOpenCount(), 2, "MainWindow RotationManager opens both windows")

        ; Remover m1 deve fechar automaticamente a janela de m1 mantendo m2 aberta
        cfg.RemoveMapping(1)
        mw._RefreshMappingsList()
        AssertEq(mw.rotationMgr.GetOpenCount(), 1, "Removing mapping closes its rotation window automatically")
        AssertTrue(mw.rotationMgr.IsWindowOpen(m2["id"]), "Unaffected rotation window stays open")

        mw.rotationMgr.CloseAll()
    } finally {
        if (mw) {
            try mw.rotationMgr.CloseAll()
            try mw.gui.Destroy()
        }
        try DirDelete(tmp, true)
    }
}

TestConfigMultipleSyncedMacrosAndPositions()
TestActionEditorSliderOrientationAndNoSixLimit()
TestTransparentLayeredWindowVerticalHorizontalAndMultiple()
TestMainWindowMultiRotationSubmenu()

FileAppend("`nTotal: " gPassed " passed, " gFailed " failed`n", "*")
ExitApp(gFailed > 0 ? 1 : 0)
