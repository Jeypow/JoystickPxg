#Requires AutoHotkey v2.0
#SingleInstance Force

OnError((err, mode) => (
    FileAppend("[ERROR] " err.Message " (" err.What " at " err.File ":" err.Line ")`n", "**"),
    ExitApp(1)
))

#Include "..\src\utils\Json.ahk"
#Include "..\src\core\ConfigManager.ahk"
#Include "..\src\core\ActionExecutor.ahk"
#Include "..\src\ui\ThemeHelper.ahk"
#Include "..\src\ui\StepStyleDialog.ahk"
#Include "..\src\ui\GridOverlay.ahk"
#Include "..\src\ui\RotationWindow.ahk"
#Include "..\src\ui\RotationManager.ahk"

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

AssertNear(actual, expected, tol, msg) {
    AssertTrue(Abs(actual - expected) <= tol, msg " (actual=" actual ", expected=" expected ")")
}

CreateTempDir(tag) {
    dir := A_Temp "\jpxg_" tag "_" A_TickCount "_" Random(1000, 9999)
    DirCreate(dir)
    return dir
}

TestCooldownVisualStateModes() {
    ; 1) Modo always
    stAlwaysCd := RotationWindow.ComputeCooldownVisualState({ remainingMs: 4000, totalMs: 8000 }, "always", 0.5, 300, 0)
    AssertNear(stAlwaysCd.opacityFactor, 1.0, 0.001, "always in CD keeps opacityFactor=1.0")
    AssertTrue(stAlwaysCd.showCooldownOverlay, "always in CD shows dark cooldown overlay")
    AssertTrue(stAlwaysCd.showTimerText, "always in CD shows timer text")
    AssertTrue(!stAlwaysCd.isHidden, "always in CD is not hidden")

    stAlwaysReady := RotationWindow.ComputeCooldownVisualState({ remainingMs: 0, totalMs: 0 }, "always", 0.5, 300, 9999)
    AssertNear(stAlwaysReady.opacityFactor, 1.0, 0.001, "always when ready has opacityFactor=1.0")
    AssertTrue(!stAlwaysReady.showCooldownOverlay && !stAlwaysReady.showTimerText, "always when ready has no CD overlay or text")

    ; 2) Modo only_when_ready
    stReadyCd := RotationWindow.ComputeCooldownVisualState({ remainingMs: 2500, totalMs: 5000 }, "only_when_ready", 0.8, 400, 0)
    AssertNear(stReadyCd.opacityFactor, 0.0, 0.001, "only_when_ready in CD sets opacityFactor=0.0")
    AssertTrue(stReadyCd.isHidden, "only_when_ready in CD marks isHidden=true")
    AssertTrue(!stReadyCd.showTimerText && !stReadyCd.showCooldownOverlay, "only_when_ready in CD draws neither text nor overlay")

    stReadyFadeHalf := RotationWindow.ComputeCooldownVisualState({ remainingMs: 0, totalMs: 0 }, "only_when_ready", 0.8, 400, 200)
    AssertNear(stReadyFadeHalf.opacityFactor, 0.5, 0.01, "only_when_ready fades in halfway at 200/400ms after ready")
    AssertTrue(!stReadyFadeHalf.isHidden, "only_when_ready is visible during fade-in")

    stReadyDone := RotationWindow.ComputeCooldownVisualState({ remainingMs: 0, totalMs: 0 }, "only_when_ready", 0.8, 400, 500)
    AssertNear(stReadyDone.opacityFactor, 1.0, 0.001, "only_when_ready reaches opacityFactor=1.0 after fadeDurationMs")

    ; 3) Modo fade_in_during_cd (some ao acionar e reaparece em fade + contagem regressiva)
    stFadeStart := RotationWindow.ComputeCooldownVisualState({ remainingMs: 10000, totalMs: 10000 }, "fade_in_during_cd", 0.7, 300, 0)
    AssertNear(stFadeStart.opacityFactor, 0.0, 0.001, "fade_in_during_cd starts at opacityFactor=0.0")
    AssertTrue(stFadeStart.isHidden, "fade_in_during_cd is hidden at 0% progress")

    stFadeMid := RotationWindow.ComputeCooldownVisualState({ remainingMs: 5000, totalMs: 10000 }, "fade_in_during_cd", 0.7, 300, 0)
    AssertNear(stFadeMid.opacityFactor, 0.5, 0.01, "fade_in_during_cd at 50% CD has opacityFactor=0.5")
    AssertTrue(!stFadeMid.showCooldownOverlay, "fade_in_during_cd does not darken with cooldown overlay")
    AssertTrue(stFadeMid.showTimerText, "fade_in_during_cd shows countdown timer text during fade")
    AssertTrue(!stFadeMid.isHidden, "fade_in_during_cd is visible at 50% progress")

    ; Seguranca com totalMs=0
    stFadeZero := RotationWindow.ComputeCooldownVisualState({ remainingMs: 500, totalMs: 0 }, "fade_in_during_cd", 0.7, 300, 0)
    AssertTrue(stFadeZero.opacityFactor >= 0.0 && stFadeZero.opacityFactor <= 1.0, "fade_in_during_cd handles totalMs=0 safely without division by zero")
}

TestDimensionsGroupScaleOpacityAndHitTest() {
    dir := CreateTempDir("dim_scale")
    try {
        cfg := ConfigManager(dir)
        exec := ActionExecutor()

        m := ConfigManager.CreateStandaloneWidgetMapping("Retangulo")
        m["id"] := "w_rect"
        m["action"]["key"] := "F1"
        m["action"]["widgetShape"] := "square"
        m["action"]["widgetWidth"] := 90
        m["action"]["widgetHeight"] := 44
        m["action"]["widgetLockRatio"] := 0
        m["action"]["widgetOpacity"] := 80
        cfg.AddMapping(m)

        grp := cfg.CreateWidgetGroup("GrupoEscala")
        cfg.MoveWidgetToGroup("w_rect", grp["id"])

        rw := RotationWindow(cfg, "w_rect", exec)
        dims := rw.GetWidgetDimensions()
        AssertEq(dims.w, 90, "Independent widgetWidth=90")
        AssertEq(dims.h, 44, "Independent widgetHeight=44")
        AssertEq(rw.GetWidgetOpacity(), 80, "Custom widgetOpacity=80")

        layout := rw.ComputeLayout()
        AssertTrue(layout.width > layout.height, "Rectangular 90x44 widget produces wider window than tall")
        AssertEq(layout.circles[1].w, 90, "Slot 1 has w=90")
        AssertEq(layout.circles[1].h, 44, "Slot 1 has h=44")

        ; Escala do grupo em 150%
        cfg.SetGroupScale(grp["id"], 150)
        dimsScaled := rw.GetWidgetDimensions()
        AssertEq(dimsScaled.w, 135, "Group scale 150% scales width 90 -> 135")
        AssertEq(dimsScaled.h, 66, "Group scale 150% scales height 44 -> 66")

        ; Piso minimo seguro >= 16px mesmo com widget pequeno e escala 40%
        m["action"]["widgetWidth"] := 22
        m["action"]["widgetHeight"] := 22
        cfg.SetGroupScale(grp["id"], 40)
        dimsMin := rw.GetWidgetDimensions()
        AssertTrue(dimsMin.w >= 16 && dimsMin.h >= 16, "Minimum scaled dimension respects safe floor >= 16px")

        ; Ao sair do grupo, volta ao tamanho base (100%)
        cfg.MoveWidgetToGroup("w_rect", "")
        dimsBase := rw.GetWidgetDimensions()
        AssertEq(dimsBase.w, 22, "Leaving group restores base width without rounding drift")
    } finally {
        try DirDelete(dir, true)
    }
}

TestManagerGroupOperationsDragAndRestore() {
    dir := CreateTempDir("mgr_grp")
    try {
        cfg := ConfigManager(dir)
        exec := ActionExecutor()
        mgr := RotationManager(cfg, exec)

        ; w1 widget standalone, w2 botao de controle com syncRotation=0 (compatível -> promovido ao abrir grupo)
        m1 := ConfigManager.CreateStandaloneWidgetMapping("W1")
        m1["id"] := "w1"
        m1["action"]["key"] := "1"
        m1["action"]["widgetWidth"] := 60
        m1["action"]["widgetHeight"] := 60
        cfg.AddMapping(m1)

        m2 := Map(
            "id", "w2", "name", "BtnCtrl", "backend", "XInput", "deviceId", "XINPUT_0",
            "deviceName", "XInput", "inputId", "A", "enabled", 1,
            "action", ConfigManager.CreateDefaultAction()
        )
        m2["action"]["key"] := "2"
        m2["action"]["syncRotation"] := 0
        cfg.AddMapping(m2)

        ; w3 macro nao step_cycle (nao deve abrir overlay)
        m3 := Map(
            "id", "w3", "name", "MacroOnce", "backend", "XInput", "deviceId", "XINPUT_0",
            "deviceName", "XInput", "inputId", "B", "enabled", 1,
            "action", ConfigManager.CreateDefaultAction()
        )
        m3["action"]["type"] := "macro"
        m3["action"]["triggerMode"] := "once"
        m3["action"]["steps"] := [Map("kind", "tap", "key", "3", "modifiers", [], "ms", 50)]
        cfg.AddMapping(m3)

        ; w4 widget solto visivel para testar RestoreVisibleWidgets
        m4 := ConfigManager.CreateStandaloneWidgetMapping("W4Solto")
        m4["id"] := "w4"
        m4["action"]["key"] := "4"
        m4["widgetVisible"] := 1
        cfg.AddMapping(m4)

        grp := cfg.CreateWidgetGroup("Hunt")
        cfg.MoveWidgetToGroup("w1", grp["id"])
        cfg.MoveWidgetToGroup("w2", grp["id"])
        cfg.MoveWidgetToGroup("w3", grp["id"])

        cfg.SetRotationWindowPos("w1", 100, 120)
        cfg.SetRotationWindowPos("w2", 200, 120)
        cfg.SetRotationWindowPos("w4", 350, 220)

        ; OpenGroup abre w1 e promove+abre w2, ignorando w3 (macro once)
        opened := mgr.OpenGroup(grp["id"])
        AssertEq(opened, 2, "OpenGroup opens 2 compatible widgets (promotes w2, skips macro once w3)")
        AssertTrue(mgr.IsWindowOpen("w1") && mgr.IsWindowOpen("w2"), "w1 and w2 are open")
        AssertTrue(!mgr.IsWindowOpen("w3"), "Non-step_cycle macro w3 is not opened")
        AssertEq(cfg.FindMappingById("w2")["action"]["syncRotation"], 1, "Compatible control button promoted to syncRotation=1")
        AssertEq(cfg.GetWidgetGroup(grp["id"])["visible"], 1, "OpenGroup marks group visible=1")

        ; SetGroupScale re-renderiza e altera dimensoes ao vivo
        bBefore := mgr.GetWindow("w1").GetBounds()
        AssertTrue(mgr.SetGroupScale(grp["id"], 150), "SetGroupScale(150) succeeds")
        bAfter := mgr.GetWindow("w1").GetBounds()
        AssertTrue(bAfter.w > bBefore.w, "SetGroupScale(150) grows live open window bounds")

        ; MoveGroupByDelta desloca todo o grupo mantendo distancia relativa
        mgr.GetWindow("w1").MoveTo(100, 120, true)
        mgr.GetWindow("w2").MoveTo(200, 120, true)
        moved := mgr.MoveGroupByDelta(grp["id"], 45, -20, true)
        AssertEq(moved, 2, "MoveGroupByDelta moves both open widgets in group")
        AssertEq(mgr.GetWindow("w1").GetBounds().x, 145, "w1 shifted by dx=+45")
        AssertEq(mgr.GetWindow("w1").GetBounds().y, 100, "w1 shifted by dy=-20")
        AssertEq(mgr.GetWindow("w2").GetBounds().x, 245, "w2 shifted by dx=+45 preserving relative spacing")
        AssertEq(mgr.GetWindow("w2").GetBounds().y, 100, "w2 shifted by dy=-20")

        ; Teste Alt + Arrastar (inverte modo de arraste em grupo para mover somente 1 widget)
        AssertTrue(RotationManager.ShouldMoveGroupTogether(true, false), "dragTogether=1 without Alt moves whole group")
        AssertTrue(!RotationManager.ShouldMoveGroupTogether(true, true), "dragTogether=1 WITH Alt moves only 1 widget")
        AssertTrue(!RotationManager.ShouldMoveGroupTogether(false, false), "dragTogether=0 without Alt moves only 1 widget")
        AssertTrue(RotationManager.ShouldMoveGroupTogether(false, true), "dragTogether=0 WITH Alt moves whole group")

        ; Com dragTogether=1 + Alt segurado (invertModifier=true), w2 NAO deve se mover ao arrastar w1
        mgr._OnWindowDragDelta("w1", 50, 50, true, true)
        AssertEq(mgr.GetWindow("w2").GetBounds().x, 245, "Alt+Drag with dragTogether=1 leaves sibling w2 untouched (moves only 1 widget)")

        ; Com dragTogether=0 sem Alt, w2 tambem nao se move; com Alt, w2 se move junto
        cfg.SetGroupDragTogether(grp["id"], false)
        mgr._OnWindowDragDelta("w1", 30, 0, true, false)
        AssertEq(mgr.GetWindow("w2").GetBounds().x, 245, "Drag with dragTogether=0 leaves sibling w2 untouched")
        mgr._OnWindowDragDelta("w1", 30, 0, true, true)
        AssertEq(mgr.GetWindow("w2").GetBounds().x, 275, "Alt+Drag with dragTogether=0 moves sibling w2 together")
        cfg.SetGroupDragTogether(grp["id"], true)

        ; RestoreVisibleWidgets reabre grupo visible=1 + widget solto widgetVisible=1
        mgr.CloseAll()
        AssertEq(mgr.GetOpenCount(), 0, "All windows closed before restore test")
        restored := mgr.RestoreVisibleWidgets()
        AssertEq(restored, 3, "RestoreVisibleWidgets reopens group widgets (w1,w2) and visible standalone widget (w4)")
        AssertTrue(mgr.IsWindowOpen("w1") && mgr.IsWindowOpen("w2") && mgr.IsWindowOpen("w4"), "w1, w2, w4 reopened automatically")

        ; CloseGroup fecha somente os widgets do grupo, mantendo w4 solto aberto
        closed := mgr.CloseGroup(grp["id"])
        AssertEq(closed, 2, "CloseGroup closes 2 widgets of Hunt")
        AssertTrue(!mgr.IsWindowOpen("w1") && !mgr.IsWindowOpen("w2"), "w1 and w2 closed")
        AssertTrue(mgr.IsWindowOpen("w4"), "Standalone w4 stays open")
        AssertEq(cfg.GetWidgetGroup(grp["id"])["visible"], 0, "CloseGroup marks group visible=0")

        mgr.CloseAll()
    } finally {
        try DirDelete(dir, true)
    }
}

TestCooldownVisualStateModes()
TestDimensionsGroupScaleOpacityAndHitTest()
TestManagerGroupOperationsDragAndRestore()

FileAppend("`nTotal: " gPassed " passed, " gFailed " failed`n", "*")
ExitApp(gFailed > 0 ? 1 : 0)
