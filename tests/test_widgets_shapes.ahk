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
    dir := A_Temp "\JoystickPxg_WidgetTest_" A_TickCount "_" Random(1000, 9999)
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

class ClockMockExecutor extends ActionExecutor {
    sent := []
    fakeNow := 10000

    NowMs() {
        return this.fakeNow
    }

    AdvanceMs(ms) {
        this.fakeNow += ms
    }

    _SendRaw(str) {
        this.sent.Push(str)
    }

    ClearSent() {
        this.sent := []
    }
}

TestStandaloneWidgetAndSingleActionWidget() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)
        exec := ClockMockExecutor()
        exec.Configure("Event", 15)

        ; Cria widget livre (sem controle) com acao unica: Combo Ctrl+1, forma hexagono, cooldown 30s
        wMap := ConfigManager.CreateStandaloneWidgetMapping("Revive HUD")
        wMap["action"]["type"] := "combo"
        wMap["action"]["modifiers"] := ["Ctrl"]
        wMap["action"]["key"] := "1"
        wMap["action"]["triggerMode"] := "tap"
        wMap["action"]["syncRotation"] := 1
        wMap["action"]["widgetShape"] := "hexagon"
        wMap["action"]["rotationCircleSize"] := 56
        wMap["action"]["cooldownSec"] := 30
        wMap["action"]["circleText"] := "Rev"
        m := cfg.AddMapping(wMap)

        AssertEq(m["backend"], "Widget", "Standalone widget uses backend='Widget'")
        AssertTrue(ConfigManager.IsRotationSyncedMacro(m), "Single-action key/combo widget is recognized as active widget")
        AssertEq(cfg.FindRotationSyncedMacros().Length, 1, "FindRotationSyncedMacros includes single-action widgets")

        ; Abre janela do widget de 1 simbolo
        mgr := RotationManager(cfg, exec)
        exec.stepCycleCallback := (mid, stepIdx, total) => mgr.OnMacroStepExecuted(mid, stepIdx)
        mgr.OpenAll()
        AssertEq(mgr.GetOpenCount(), 1, "RotationManager opens single-action widget")

        w := mgr.GetWindow(m["id"])
        AssertEq(w._lastLayout.circles.Length, 1, "Single-action widget renders 1 symbol")
        AssertEq(w.GetSlotLabel(1), "Rev", "Single-action widget shows custom text 'Rev'")
        AssertEq(w.GetSlotShape(1), "hexagon", "Single-action widget uses widgetShape 'hexagon'")
        AssertTrue(w._lastRenderOk, "Hexagon single-action widget rendered via UpdateLayeredWindow")

        ; Clicar no widget dispara Ctrl+1 e inicia cooldown de 30s
        exec.ClearSent()
        ok := w.SelectSlotFromUser(1)
        Sleep(35)
        AssertEq(ok, true, "Click on single-action widget succeeds")
        AssertTrue(exec.sent.Length >= 2 && exec.sent[1] == "{LCtrl down}" && exec.sent[2] == "{1 down}", "Single-action widget sends Ctrl+1")
        AssertEq(exec.GetMappingCooldownRemainingMs(m["id"]), 30000, "Single-action widget starts 30s cooldown")

        ; Novo clique durante cooldown e bloqueado
        exec.ClearSent()
        AssertEq(w.SelectSlotFromUser(1), false, "Single-action widget blocked while on cooldown")
        AssertEq(exec.sent.Length, 0, "Blocked single-action widget sends no keys")

        ; Avanca 30s -> teclado fisico Ctrl+1 sincroniza cooldown e destaque sem reenviar tecla
        exec.AdvanceMs(30000)
        ks := KeyboardSync(cfg, exec, () => true)
        ks.SyncFromConfig()
        AssertTrue(ks.HasRegisteredHotkey("~^1"), "KeyboardSync registers ~^1 for single-action widget")
        exec.ClearSent()
        ks._OnHotkeyTriggered("~^1")
        AssertEq(exec.sent.Length, 0, "External Ctrl+1 does not re-send key")
        AssertEq(exec.GetMappingCooldownRemainingMs(m["id"]), 30000, "External Ctrl+1 starts cooldown on single-action widget")
        ks.Stop()

        mgr.CloseAll()
    } finally {
        try DirDelete(tmp, true)
    }
}

TestAllSixShapesRenderingHitTestAndPerItemOverride() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)
        exec := ClockMockExecutor()

        ; Macro com 2 passos: widget padrao 'square', passo 2 sobrescreve para 'diamond'
        m := cfg.AddMapping(Map(
            "name", "Formas",
            "backend", "Widget", "deviceId", "WIDGET", "deviceName", "Widget (Tela / Teclado)",
            "inputId", "HUD_1", "inputLabel", "Somente Tela/Teclado", "enabled", 1,
            "action", Map(
                "type", "macro",
                "triggerMode", "step_cycle",
                "syncRotation", 1,
                "rotationCircleSize", 60,
                "rotationOrientation", "horizontal",
                "widgetShape", "square",
                "steps", [
                    Map("kind", "tap", "key", "F1", "modifiers", [], "holdMs", 15, "delayAfterMs", 0, "circleShape", ""),
                    Map("kind", "tap", "key", "F2", "modifiers", [], "holdMs", 15, "delayAfterMs", 0, "circleShape", "diamond")
                ]
            )
        ))

        rw := RotationWindow(cfg, m["id"], exec)
        rw.Show()

        ; Passo 1 herda 'square', passo 2 usa override 'diamond'
        AssertEq(rw.GetSlotShape(1), "square", "Slot 1 inherits widget shape 'square'")
        AssertEq(rw.GetSlotShape(2), "diamond", "Slot 2 uses per-item override 'diamond'")

        ; Hit-test: canto superior esquerdo da caixa do quadrado (left+2, top+2) acerta o square (slot 1),
        ; mas no diamond (slot 2) o canto (left+2, top+2) esta FORA do losango!
        c1 := rw._lastLayout.circles[1]
        c2 := rw._lastLayout.circles[2]
        AssertEq(rw.HitTest(Round(c1.cx - c1.radius + 2), Round(c1.cy - c1.radius + 2)), 1, "Square hit-test includes corner inside box")
        AssertEq(rw.HitTest(Round(c2.cx - c2.radius + 2), Round(c2.cy - c2.radius + 2)), 0, "Diamond hit-test excludes outer corner")
        AssertEq(rw.HitTest(Round(c2.cx), Round(c2.cy)), 2, "Diamond hit-test includes center")

        ; Testa renderizacao de todas as 6 formas via SetShape
        for sh in ["circle", "square", "rounded_square", "triangle", "diamond", "hexagon"] {
            rw.SetShape(sh)
            AssertEq(rw.GetShape(), sh, "SetShape switches widget to " sh)
            AssertTrue(rw._lastRenderOk, "UpdateLayeredWindow renders shape '" sh "' cleanly")
        }

        ; Verifica menu de contexto atualizado para Widgets + Forma
        ctx := rw._BuildContextMenu(1)
        AssertTrue(MenuContainsText(ctx, "Forma"), "Widget context menu includes Forma submenu")
        AssertTrue(MenuContainsText(ctx, "Bloquear widgets"), "Widget context menu uses 'Bloquear widgets'")

        rw.Close()
    } finally {
        try DirDelete(tmp, true)
    }
}

TestEditorsAndMainWindowWidgetsRename() {
    tmp := CreateTempDir()
    mw := ""
    try {
        cfg := ConfigManager(tmp)
        exec := ClockMockExecutor()

        ; StepStyleDialog suporta selecao de forma individual
        step := Map("kind", "tap", "key", "F1", "modifiers", [], "circleShape", "triangle")
        dlg := StepStyleDialog(0, 1, step, "")
        try {
            AssertTrue(dlg.ddlShape != "", "StepStyleDialog creates shape selector")
            AssertEq(dlg.GetSelectedShape(), "triangle", "StepStyleDialog loads circleShape 'triangle'")
            dlg._OnResetDefaults()
            AssertEq(dlg.GetSelectedShape(), "", "StepStyleDialog reset restores default shape ''")
        } finally {
            dlg.Close()
        }

        ; ActionEditor exibe controles de Widget tambem na aba Tecla Simples (aba 1)
        mKey := cfg.AddMapping(ConfigManager.CreateStandaloneWidgetMapping("Atalho F5"))
        mKey["action"]["type"] := "key"
        mKey["action"]["key"] := "F5"
        mKey["action"]["widgetShape"] := "rounded_square"
        ed := ActionEditor(0, mKey, "", cfg)
        try {
            AssertEq(ed.tab.Value, 1, "ActionEditor opens on Tecla Simples tab for key widget")
            AssertTrue(ed.chkMacroRotation.Enabled, "Exibir como Widget checkbox is enabled on Tecla Simples tab")
            AssertEq(ed.chkMacroRotation.Value, 1, "Exibir como Widget checkbox is checked")
            AssertTrue(ed.ddlWidgetShape != "" && ed.ddlWidgetShape.Enabled, "Shape dropdown enabled on Tecla Simples tab")
            AssertEq(ed.GetSelectedWidgetShape(), "rounded_square", "ActionEditor loads widgetShape 'rounded_square'")
            AssertTrue(ed.sldCircleSize.Enabled, "Size slider enabled on Tecla Simples tab")
            AssertTrue(ed.btnWidgetStyle != "" && ed.btnWidgetStyle.Enabled, "Single-action Estilo do Widget button enabled")
        } finally {
            ed.Close()
        }

        ; MainWindow menu renomeado para Widgets + botao Novo Widget
        mw := MainWindow(cfg, exec)
        mw.RefreshUI()
        hMenu := DllCall("GetMenu", "Ptr", mw.gui.Hwnd, "Ptr")
        buf := Buffer(256, 0)
        DllCall("GetMenuStringW", "Ptr", hMenu, "UInt", 0, "Ptr", buf, "Int", 128, "UInt", 0x0400, "Int")
        AssertEq(StrGet(buf, "UTF-16"), "Widgets", "Top menu bar item renamed to 'Widgets'")
        AssertTrue(MenuContainsText(mw.rotationMenu, "Novo Widget"), "Widgets submenu includes '+ Novo Widget'")
        AssertTrue(MenuContainsText(mw.rotationMenu, "Abrir todos os widgets"), "Widgets submenu uses 'Abrir todos os widgets'")
    } finally {
        if (mw) {
            try mw.rotationMgr.CloseAll()
            try mw.gui.Destroy()
        }
        try DirDelete(tmp, true)
    }
}

TestStandaloneWidgetAndSingleActionWidget()
TestAllSixShapesRenderingHitTestAndPerItemOverride()
TestEditorsAndMainWindowWidgetsRename()

FileAppend("`nTotal: " gPassed " passed, " gFailed " failed`n", "*")
ExitApp(gFailed > 0 ? 1 : 0)
