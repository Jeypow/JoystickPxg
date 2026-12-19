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
        FileAppend("[FAIL] " msg " | expected='" String(expected) "' actual='" String(actual) "'`n", "*")
    }
}

AssertTrue(cond, msg) {
    AssertEq(!!cond, true, msg)
}

CreateTempDir() {
    dir := A_Temp "\JoystickPxg_Test_" A_TickCount "_" Random(1000, 9999)
    DirCreate(dir)
    return dir
}

MenuContainsText(menuObj, needle) {
    cnt := DllCall("GetMenuItemCount", "Ptr", menuObj.Handle, "Int")
    buf := Buffer(512, 0)
    loop cnt {
        len := DllCall("GetMenuStringW", "Ptr", menuObj.Handle, "UInt", A_Index - 1, "Ptr", buf, "Int", 256, "UInt", 0x0400, "Int")
        if (len > 0 && InStr(StrGet(buf, "UTF-16"), needle))
            return true
    }
    return false
}

TestConfigRotationPersistence() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)
        slots := cfg.GetRotationSlots()
        AssertEq(slots.Length, 6, "GetRotationSlots returns 6 slots by default")
        AssertEq(slots[1], "", "Slot 1 starts empty")
        AssertEq(slots[6], "", "Slot 6 starts empty")

        m1 := cfg.AddMapping(Map("name", "Botao A", "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "A", "enabled", 1, "action", ConfigManager.CreateDefaultAction()))
        m2 := cfg.AddMapping(Map("name", "Botao B", "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "B", "enabled", 1, "action", ConfigManager.CreateDefaultAction()))

        AssertTrue(cfg.SetRotationSlot(1, m1["id"]), "SetRotationSlot(1) succeeds")
        AssertTrue(cfg.SetRotationSlot(4, m2["id"]), "SetRotationSlot(4) succeeds")
        AssertEq(cfg.SetRotationSlot(0, m1["id"]), false, "SetRotationSlot rejects index 0")
        AssertEq(cfg.SetRotationSlot(7, m1["id"]), false, "SetRotationSlot rejects index 7")

        ; Recarrega do disco para confirmar persistência em JSON
        cfg2 := ConfigManager(tmp)
        reloaded := cfg2.GetRotationSlots()
        AssertEq(reloaded.Length, 6, "Reloaded rotation slots has length 6")
        AssertEq(reloaded[1], m1["id"], "Slot 1 persisted mapping ID")
        AssertEq(reloaded[4], m2["id"], "Slot 4 persisted mapping ID")

        found := cfg2.FindMappingById(m2["id"])
        AssertTrue(found is Map && found["name"] == "Botao B", "FindMappingById finds persisted mapping")

        ; Remover mapeamento limpa automaticamente o slot que apontava para ele
        cfg2.RemoveMapping(1)
        afterRemove := cfg2.GetRotationSlots()
        AssertEq(afterRemove[1], "", "RemoveMapping clears rotation slot pointing to removed mapping")
        AssertEq(afterRemove[4], m2["id"], "RemoveMapping preserves unaffected rotation slot")

        ; Limpar slot manualmente
        cfg2.ClearRotationSlot(4)
        AssertEq(cfg2.GetRotationSlots()[4], "", "ClearRotationSlot clears slot 4")

        ; Persistência de geometria da janela de rotação em settings
        cfg2.SetRotationWindowRect(120, 80, 96, 420)
        cfg3 := ConfigManager(tmp)
        rect := cfg3.GetRotationWindowRect()
        AssertTrue(rect is Map, "GetRotationWindowRect returns Map after save")
        AssertEq(rect["x"], 120, "Saved rect x")
        AssertEq(rect["y"], 80, "Saved rect y")
        AssertEq(rect["w"], 96, "Saved rect w")
        AssertEq(rect["h"], 420, "Saved rect h")
    } finally {
        try DirDelete(tmp, true)
    }
}

TestInputManagerMappingTriggerCallback() {
    tmp := CreateTempDir()
    g := Gui()
    try {
        cfg := ConfigManager(tmp)
        exec := ActionExecutor()
        mgr := InputManager(g.Hwnd, cfg, exec)
        mgr.SetActive(false) ; Não envia teclas reais durante o teste

        mEnabled := cfg.AddMapping(Map("name", "Atk 1", "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "A", "enabled", 1, "action", ConfigManager.CreateDefaultAction()))
        mDisabled := cfg.AddMapping(Map("name", "Atk 2", "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "B", "enabled", 0, "action", ConfigManager.CreateDefaultAction()))

        triggered := []
        mgr.mappingTriggerCallback := (m) => triggered.Push(m["id"])

        ; Evento key-down em botão habilitado deve disparar callback
        mgr._OnInputEvent({ backend: "XInput", deviceId: "XINPUT_0", inputId: "A", isDown: true })
        ; Evento key-up não deve disparar
        mgr._OnInputEvent({ backend: "XInput", deviceId: "XINPUT_0", inputId: "A", isDown: false })
        ; Evento key-down em botão desabilitado não deve disparar
        mgr._OnInputEvent({ backend: "XInput", deviceId: "XINPUT_0", inputId: "B", isDown: true })

        Sleep(50)
        AssertEq(triggered.Length, 1, "mappingTriggerCallback fired once for enabled key-down")
        if (triggered.Length >= 1)
            AssertEq(triggered[1], mEnabled["id"], "mappingTriggerCallback passed matching mapping")
    } finally {
        try g.Destroy()
        try DirDelete(tmp, true)
    }
}

TestRotationWindowBehavior() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)
        steps := []
        loop 6
            steps.Push(Map("kind", "tap", "key", "F" A_Index, "modifiers", [], "holdMs", 15, "delayAfterMs", 0))

        m := cfg.AddMapping(Map(
            "name", "Rotacao 6",
            "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "A",
            "enabled", 1,
            "action", Map(
                "type", "macro",
                "triggerMode", "step_cycle",
                "syncRotation", 1,
                "rotationCircleSize", 50,
                "rotationOrientation", "vertical",
                "steps", steps
            )
        ))

        rw := RotationWindow(cfg, m["id"])

        ; Layout padrão deve gerar 6 círculos de 50px empilhados verticalmente
        layoutDefault := rw.ComputeLayout()
        AssertEq(layoutDefault.circles.Length, 6, "Layout has 6 circles")
        AssertEq(layoutDefault.baseDiameter, 50, "Default base diameter is 50px")
        AssertTrue(layoutDefault.circles[2].cy > layoutDefault.circles[1].cy, "Circles arranged vertically top-to-bottom")
        AssertEq(layoutDefault.circles[1].diameter, 50, "Inactive circle has base diameter 50px")

        ; Ativação exclusiva
        AssertEq(rw.activeSlot, 0, "Starts with no active circle")
        AssertTrue(rw.ActivateSlot(2), "ActivateSlot(2) succeeds")
        AssertEq(rw.activeSlot, 2, "Active slot is 2")

        layoutActive2 := rw.ComputeLayout()
        AssertEq(layoutActive2.circles[2].diameter, 55, "Active circle grows by +5px (55px)")
        AssertEq(layoutActive2.circles[5].diameter, 50, "Other circles stay at base diameter (50px)")

        ; Disparar passo 5 desativa 2 e ativa 5
        AssertTrue(rw.OnMacroStepExecuted(m["id"], 5), "OnMacroStepExecuted activates slot 5")
        AssertEq(rw.activeSlot, 5, "Previous slot 2 deactivated and slot 5 activated")

        layoutActive5 := rw.ComputeLayout()
        AssertEq(layoutActive5.circles[2].diameter, 50, "Former active circle 2 returns to 50px")
        AssertEq(layoutActive5.circles[5].diameter, 55, "New active circle 5 grows to 55px")

        ; Rótulos dos círculos
        AssertEq(rw.GetSlotLabel(1), "F1", "Slot 1 shows step 1 key F1")
        AssertEq(rw.GetSlotLabel(6), "F6", "Slot 6 shows step 6 key F6")

        ; Hit-test e ciclo real da GUI transparente + GDI+ UpdateLayeredWindow
        rw.Show()
        AssertTrue(rw.IsOpen(), "RotationWindow is open after Show()")
        AssertTrue(rw._lastRenderOk, "UpdateLayeredWindow rendered transparent surface")
        c2 := rw._lastLayout.circles[2]
        AssertEq(rw.HitTest(Round(c2.cx), Round(c2.cy)), 2, "HitTest detects circle 2 center")
        AssertEq(rw.HitTest(1, 1), 0, "HitTest returns 0 outside circles")

        ; Verifica estilo AlwaysOnTop (WS_EX_TOPMOST = 0x8), WS_EX_LAYERED (0x80000),
        ; sem barra de título nem borda branca
        exStyle := WinGetExStyle(rw.gui.Hwnd)
        AssertTrue((exStyle & 0x8) != 0, "RotationWindow has WS_EX_TOPMOST (AlwaysOnTop)")
        AssertTrue((exStyle & 0x80000) != 0, "RotationWindow has WS_EX_LAYERED (transparent)")
        style := WinGetStyle(rw.gui.Hwnd)
        AssertEq((style & 0x00C00000), 0, "RotationWindow has no title bar (WS_CAPTION removed)")
        AssertEq((style & 0x00800000), 0, "RotationWindow has no WS_BORDER")
        AssertEq((style & 0x00040000), 0, "RotationWindow has no WS_THICKFRAME white border")
        AssertEq(rw.HasOwnProp("_hoverSlot"), false, "RotationWindow has no hover tooltip state")

        ; Menu de contexto deve oferecer Orientação Vertical/Horizontal e Fechar
        ctx := rw._BuildContextMenu(2)
        AssertTrue(ctx is Menu, "Context menu builds")
        AssertTrue(MenuContainsText(ctx, "Vertical"), "Context menu includes Vertical orientation")
        AssertTrue(MenuContainsText(ctx, "Horizontal"), "Context menu includes Horizontal orientation")
        AssertTrue(MenuContainsText(ctx, "Fechar"), "Context menu includes Fechar")

        rw.Close()
        AssertEq(rw.IsOpen(), false, "RotationWindow is closed after Close()")
        savedPos := cfg.GetRotationWindowPos(m["id"])
        AssertTrue(savedPos is Map && savedPos.Has("x") && savedPos.Has("y"), "Close() persists window position")
    } finally {
        try DirDelete(tmp, true)
    }
}

TestMainWindowRotationIntegration() {
    tmp := CreateTempDir()
    mw := ""
    try {
        cfg := ConfigManager(tmp)
        exec := ActionExecutor()
        m := cfg.AddMapping(Map(
            "name", "Combo Rot",
            "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "X",
            "enabled", 1,
            "action", Map(
                "type", "macro",
                "triggerMode", "step_cycle",
                "syncRotation", 1,
                "rotationCircleSize", 50,
                "rotationOrientation", "vertical",
                "steps", [
                    Map("kind", "tap", "key", "F1", "modifiers", [], "holdMs", 15, "delayAfterMs", 0),
                    Map("kind", "tap", "key", "F2", "modifiers", [], "holdMs", 15, "delayAfterMs", 0)
                ]
            )
        ))

        mw := MainWindow(cfg, exec)
        mgr := InputManager(mw.gui.Hwnd, cfg, exec)
        mgr.SetActive(false)
        mw.AttachInputManager(mgr)

        hMenu := DllCall("GetMenu", "Ptr", mw.gui.Hwnd, "Ptr")
        AssertTrue(hMenu != 0, "MainWindow has a MenuBar attached")

        mw.rotationMgr.OpenWindow(m["id"])
        AssertTrue(mw.rotationMgr.IsWindowOpen(m["id"]), "MainWindow RotationManager opens RotationWindow")

        mw._OnMacroStepExecuted(m["id"], 2, 2)
        AssertEq(mw.rotationMgr.GetWindow(m["id"]).activeSlot, 2, "Macro step execution activates circle 2")

        mw.rotationMgr.CloseAll()
        AssertEq(mw.rotationMgr.GetOpenCount(), 0, "RotationManager closes cleanly")
    } finally {
        if (mw) {
            try mw.rotationMgr.CloseAll()
            try mw.gui.Destroy()
        }
        try DirDelete(tmp, true)
    }
}

TestConfigRotationPersistence()
TestInputManagerMappingTriggerCallback()
TestRotationWindowBehavior()
TestMainWindowRotationIntegration()

FileAppend("`nTotal: " gPassed " passed, " gFailed " failed`n", "*")
ExitApp(gFailed > 0 ? 1 : 0)
