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
    dir := A_Temp "\JoystickPxg_GridTest_" A_TickCount "_" Random(1000, 9999)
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

MakeRotMacro(name, inputId, keys, circleSize := 50, orientation := "vertical") {
    steps := []
    for k in keys
        steps.Push(Map("kind", "tap", "key", k, "modifiers", [], "holdMs", 15, "delayAfterMs", 0))
    return Map(
        "name", name,
        "backend", "XInput", "deviceId", "XINPUT_0", "inputId", inputId, "inputLabel", inputId,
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

TestSnapToGridAndSiblings() {
    ; Sem vizinhos: encaixa na grade de 20px
    pGrid := RotationManager.ComputeSnappedPos(107, 193, 70, 200, [], 20, 12)
    AssertEq(pGrid.x, 100, "Snaps X to nearest 20px grid line")
    AssertEq(pGrid.y, 200, "Snaps Y to nearest 20px grid line")

    ; Vizinho em (103, 145, w=70, h=200) -> janela movida perto de topo y=151 deve alinhar EXATAMENTE no topo 145
    sibs := [{ x: 103, y: 145, w: 70, h: 200 }]
    pTop := RotationManager.ComputeSnappedPos(250, 151, 70, 120, sibs, 20, 12)
    AssertEq(pTop.y, 145, "Snaps top edge to sibling top edge (prioritized over 20px grid)")
    AssertEq(pTop.x, 260, "Unaligned X axis falls back to 20px grid")

    ; Encaixe lado a lado: esquerda da movida perto da borda direita do vizinho (103+70=173)
    pSide := RotationManager.ComputeSnappedPos(179, 147, 70, 200, sibs, 20, 12)
    AssertEq(pSide.x, 173, "Snaps left edge flush to sibling right edge")
    AssertEq(pSide.y, 145, "Simultaneously aligns top edge with sibling")

    ; Alinhamento pela base: base do vizinho = 145+200 = 345; movida com h=100 em y=240 (base=340) -> y=245
    pBot := RotationManager.ComputeSnappedPos(300, 240, 70, 100, sibs, 20, 12)
    AssertEq(pBot.y, 245, "Snaps bottom edge to sibling bottom edge")

    ; Alinhamento pela esquerda: esquerda do vizinho = 103; movida em x=109 -> x=103
    pLeft := RotationManager.ComputeSnappedPos(109, 400, 70, 100, sibs, 20, 12)
    AssertEq(pLeft.x, 103, "Snaps left edge to sibling left edge")
}

TestGridOverlayClickThroughAndAlignAll() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)
        exec := ActionExecutor()
        m1 := cfg.AddMapping(MakeRotMacro("Rot A", "A", ["F1", "F2"], 50, "vertical"))
        m2 := cfg.AddMapping(MakeRotMacro("Rot B", "B", ["1", "2"], 50, "vertical"))

        ; Posiciona propositalmente desalinhadas (y=123 e y=129)
        cfg.SetRotationWindowPos(m1["id"], 104, 123)
        cfg.SetRotationWindowPos(m2["id"], 198, 129)

        mgr := RotationManager(cfg, exec)
        mgr.OpenAll()

        ; Grid desativado por padrao
        AssertEq(mgr.IsGridEnabled(), false, "Grid starts disabled by default")

        ; Ativa grid -> GridOverlay abre com WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_NOACTIVATE | WS_EX_TOPMOST
        mgr.SetGridEnabled(true)
        AssertEq(mgr.IsGridEnabled(), true, "Grid enabled")
        AssertTrue(mgr.gridOverlay != "" && mgr.gridOverlay.IsOpen(), "GridOverlay opens when grid enabled")
        AssertTrue(mgr.gridOverlay._lastRenderOk, "GridOverlay UpdateLayeredWindow succeeded")

        ex := WinGetExStyle(mgr.gridOverlay.gui.Hwnd)
        AssertTrue((ex & 0x8) != 0, "GridOverlay is AlwaysOnTop")
        AssertTrue((ex & 0x80000) != 0, "GridOverlay is WS_EX_LAYERED")
        AssertTrue((ex & 0x20) != 0, "GridOverlay is WS_EX_TRANSPARENT (click-through)")
        AssertTrue((ex & 0x08000000) != 0, "GridOverlay is WS_EX_NOACTIVATE")

        ; Alinhar todas as janelas agora coloca m1 e m2 alinhadas no mesmo Y na grade
        mgr.AlignAllWindows()
        b1 := mgr.GetWindow(m1["id"]).GetBounds()
        b2 := mgr.GetWindow(m2["id"]).GetBounds()
        AssertEq(b1.y, b2.y, "AlignAllWindows aligns both windows to the exact same Y")
        AssertEq(Mod(b1.x, 20), 0, "AlignAllWindows snaps X to 20px grid")
        AssertEq(Mod(b1.y, 20), 0, "AlignAllWindows snaps Y to 20px grid")

        ; Menu da janela (desbloqueada) e submenu principal incluem Grid e Layouts
        ctx := mgr.GetWindow(m1["id"])._BuildContextMenu(1)
        AssertTrue(MenuContainsText(ctx, "Grid"), "Window context menu includes Grid toggle")

        sub := Menu()
        mgr.BuildMenu(sub)
        AssertTrue(MenuContainsText(sub, "Grid"), "Main Rotation submenu includes Grid")
        AssertTrue(MenuContainsText(sub, "Alinhar"), "Main Rotation submenu includes Alinhar")
        AssertTrue(MenuContainsText(sub, "Layouts"), "Main Rotation submenu includes Layouts")

        ; Desativa grid -> GridOverlay fecha
        mgr.SetGridEnabled(false)
        AssertEq(mgr.gridOverlay.IsOpen(), false, "GridOverlay closes when grid disabled")

        mgr.CloseAll()
    } finally {
        try DirDelete(tmp, true)
    }
}

TestSaveLoadSwitchAndDeleteLayouts() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)
        exec := ActionExecutor()
        m1 := cfg.AddMapping(MakeRotMacro("Rot A", "A", ["F1", "F2"], 50, "vertical"))
        m2 := cfg.AddMapping(MakeRotMacro("Rot B", "B", ["1", "2", "3"], 44, "vertical"))

        mgr := RotationManager(cfg, exec)
        mgr.OpenAll()

        ; Layout "Hunt": ambas abertas, m1 em (100, 120) vertical 50px, m2 em (200, 120) vertical 44px
        mgr.GetWindow(m1["id"]).MoveTo(100, 120)
        mgr.GetWindow(m2["id"]).MoveTo(200, 120)
        AssertTrue(mgr.SaveCurrentLayout("Hunt"), "SaveCurrentLayout('Hunt') succeeds")

        ; Layout "Boss": apenas m1 aberta em (300, 260) horizontal 64px; m2 fechada
        m1["action"]["rotationCircleSize"] := 64
        m1["action"]["rotationOrientation"] := "horizontal"
        cfg.SaveProfile()
        mgr.GetWindow(m1["id"]).SyncFromConfig()
        mgr.GetWindow(m1["id"]).MoveTo(300, 260)
        mgr.CloseWindow(m2["id"])
        AssertTrue(mgr.SaveCurrentLayout("Boss"), "SaveCurrentLayout('Boss') succeeds")

        ; Recarrega ConfigManager do disco para garantir persistencia em JSON
        mgr.CloseAll()
        cfg2 := ConfigManager(tmp)
        layouts := cfg2.ListRotationLayouts()
        AssertEq(layouts.Length, 2, "2 layouts persisted in profile JSON")

        mgr2 := RotationManager(cfg2, exec)

        ; Carrega layout "Hunt" -> reabre ambas nas posicoes/orientacoes/tamanhos de Hunt
        AssertTrue(mgr2.LoadLayout("Hunt"), "LoadLayout('Hunt') succeeds")
        AssertEq(mgr2.GetOpenCount(), 2, "Hunt layout opens both windows")
        AssertEq(mgr2.GetWindow(m1["id"]).GetBounds().x, 100, "Hunt restores m1 X=100")
        AssertEq(mgr2.GetWindow(m1["id"]).GetBounds().y, 120, "Hunt restores m1 Y=120")
        AssertEq(mgr2.GetWindow(m1["id"]).GetOrientation(), "vertical", "Hunt restores m1 vertical")
        AssertEq(mgr2.GetWindow(m1["id"]).GetCircleSize(), 50, "Hunt restores m1 circleSize=50")
        AssertEq(mgr2.GetWindow(m2["id"]).GetBounds().x, 200, "Hunt restores m2 X=200")

        ; Alterna para layout "Boss" -> fecha m2, move m1 para (300, 260), horizontal 64px
        AssertTrue(mgr2.LoadLayout("Boss"), "LoadLayout('Boss') succeeds")
        AssertEq(mgr2.GetOpenCount(), 1, "Boss layout keeps only m1 open")
        AssertEq(mgr2.IsWindowOpen(m2["id"]), false, "Boss layout closes m2")
        AssertEq(mgr2.GetWindow(m1["id"]).GetBounds().x, 300, "Boss restores m1 X=300")
        AssertEq(mgr2.GetWindow(m1["id"]).GetBounds().y, 260, "Boss restores m1 Y=260")
        AssertEq(mgr2.GetWindow(m1["id"]).GetOrientation(), "horizontal", "Boss restores m1 horizontal")
        AssertEq(mgr2.GetWindow(m1["id"]).GetCircleSize(), 64, "Boss restores m1 circleSize=64")

        ; Excluir layout "Boss"
        AssertTrue(mgr2.DeleteLayout("Boss"), "DeleteLayout('Boss') succeeds")
        AssertEq(cfg2.ListRotationLayouts().Length, 1, "Only 1 layout remains after deleting Boss")

        mgr2.CloseAll()
    } finally {
        try DirDelete(tmp, true)
    }
}

TestSnapToGridAndSiblings()
TestGridOverlayClickThroughAndAlignAll()
TestSaveLoadSwitchAndDeleteLayouts()

FileAppend("`nTotal: " gPassed " passed, " gFailed " failed`n", "*")
ExitApp(gFailed > 0 ? 1 : 0)
