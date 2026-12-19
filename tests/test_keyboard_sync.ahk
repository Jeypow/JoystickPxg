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
    dir := A_Temp "\JoystickPxg_KbdSync_" A_TickCount "_" Random(1000, 9999)
    DirCreate(dir)
    return dir
}

class ClockMockExecutor extends ActionExecutor {
    sent := []
    fakeNow := 5000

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

MakeKeyAction(keyName, cdSec := 0) {
    return Map(
        "type", "key",
        "key", keyName,
        "modifiers", [],
        "triggerMode", "tap",
        "turboMs", 120,
        "mouseButton", "LButton",
        "steps", [],
        "syncRotation", 0,
        "rotationCircleSize", 50,
        "rotationOrientation", "vertical",
        "cooldownSec", cdSec
    )
}

TestBuildHotkeyString() {
    AssertEq(KeyboardSync.BuildHotkeyString("1", ["Ctrl"]), "~^1", "Ctrl+1 maps to ~^1")
    AssertEq(KeyboardSync.BuildHotkeyString("F2", ["Shift", "Ctrl"]), "~^+F2", "Shift+Ctrl+F2 normalizes modifier order to ~^+F2")
    AssertEq(KeyboardSync.BuildHotkeyString("q", ["Alt"]), "~!q", "Alt+q maps to ~!q")
    AssertEq(KeyboardSync.BuildHotkeyString("{F1}", []), "~F1", "Strips braces from {F1}")
    AssertEq(KeyboardSync.BuildHotkeyString("LButton", []), "", "Ignores mouse buttons like LButton")
    AssertEq(KeyboardSync.BuildHotkeyString("", ["Ctrl"]), "", "Rejects empty primary key")
}

TestKeyboardSyncRotationOverridesAndCooldown() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)
        exec := ClockMockExecutor()
        exec.Configure("Event", 15)

        mBtnX := cfg.AddMapping(Map(
            "name", "Botao X",
            "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "X",
            "enabled", 1,
            "action", MakeKeyAction("a", 0)
        ))
        mRevive := cfg.AddMapping(Map(
            "name", "Revive",
            "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "Y",
            "enabled", 1,
            "action", MakeKeyAction("F9", 180)
        ))
        mRot := cfg.AddMapping(Map(
            "name", "Rotacao Ctrl",
            "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "RB",
            "enabled", 1,
            "action", Map(
                "type", "macro",
                "triggerMode", "step_cycle",
                "syncRotation", 1,
                "rotationCircleSize", 50,
                "rotationOrientation", "vertical",
                "cooldownSec", 0,
                "steps", [
                    Map("kind", "tap", "key", "1", "modifiers", ["Ctrl"], "holdMs", 15, "delayAfterMs", 0, "cooldownSec", 60,
                        "overrides", [Map("targetMappingId", mBtnX["id"], "action", MakeKeyAction("b"))]),
                    Map("kind", "tap", "key", "2", "modifiers", ["Ctrl"], "holdMs", 15, "delayAfterMs", 0, "cooldownSec", 0,
                        "overrides", [Map("targetMappingId", mBtnX["id"], "action", MakeKeyAction("c"))]),
                    Map("kind", "tap", "key", "3", "modifiers", ["Ctrl"], "holdMs", 15, "delayAfterMs", 0, "cooldownSec", 0,
                        "overrides", [])
                ]
            )
        ))

        rw := RotationWindow(cfg, mRot["id"], exec)
        exec.stepCycleCallback := (mid, stepIdx, total) => rw.OnMacroStepExecuted(mid, stepIdx)

        allowSync := true
        ks := KeyboardSync(cfg, exec, () => allowSync)
        ks.SyncFromConfig()

        ; Deve registrar hotkeys ~^1, ~^2, ~^3 (passos) e ~F9 (botao simples com cooldown)
        AssertTrue(ks.HasRegisteredHotkey("~^1"), "Registered ~^1 for Ctrl+1 step")
        AssertTrue(ks.HasRegisteredHotkey("~^2"), "Registered ~^2 for Ctrl+2 step")
        AssertTrue(ks.HasRegisteredHotkey("~^3"), "Registered ~^3 for Ctrl+3 step")
        AssertTrue(ks.HasRegisteredHotkey("~F9"), "Registered ~F9 for simple button with cooldown")
        AssertEq(ks.HasRegisteredHotkey("~a"), false, "Did not register ~a for simple button without cooldown")

        ; Simula usuario apertando Ctrl+1 fisicamente no teclado:
        ; 1) NAO reenvia Ctrl+1 (exec.sent fica vazio)
        ; 2) Ativa circulo 1 na RotationWindow
        ; 3) Aplica override do passo 1 (Botao X vira 'b')
        ; 4) Inicia cooldown de 60s do passo 1
        ; 5) Proximo clique no controle vai para passo 2 (Ctrl+2)
        exec.ClearSent()
        ks._OnHotkeyTriggered("~^1")
        AssertEq(exec.sent.Length, 0, "External keyboard press does NOT re-send Ctrl+1")
        AssertEq(rw.activeSlot, 1, "External Ctrl+1 activates circle 1 in RotationWindow")
        AssertEq(exec.GetStepCooldownRemainingMs(mRot["id"], 1), 60000, "External Ctrl+1 starts 60s step cooldown")

        exec.ClearSent()
        exec.HandleMapping(mBtnX, true)
        Sleep(30)
        AssertEq(exec.sent[1], "{Blind}{b down}", "External Ctrl+1 applied step 1 override to Botao X")

        ; Proximo clique no controle continua da acao 2 (Ctrl+2)
        exec.ClearSent()
        exec.HandleMapping(mRot, true)
        Sleep(35)
        AssertEq(rw.activeSlot, 2, "Next controller press advances to circle 2")
        AssertTrue(exec.sent.Length >= 2 && exec.sent[1] == "{LCtrl down}" && exec.sent[2] == "{2 down}", "Next controller press sends Ctrl+2")

        ; Simula usuario apertando F9 fisicamente -> inicia cooldown de 180s no botao Revive sem reenviar F9
        exec.ClearSent()
        ks._OnHotkeyTriggered("~F9")
        AssertEq(exec.sent.Length, 0, "External F9 press does NOT re-send F9")
        AssertEq(exec.GetMappingCooldownRemainingMs(mRevive["id"]), 180000, "External F9 starts 180s cooldown on Revive button")

        ; Quando allowSync=false (pausado ou fora da targetWindow), ignora teclado fisico
        allowSync := false
        ks._OnHotkeyTriggered("~^3")
        AssertEq(rw.activeSlot, 2, "Ignores keyboard press when paused or outside target window")

        ; Stop() desregistra todas as hotkeys
        ks.Stop()
        AssertEq(ks.GetRegisteredCount(), 0, "Stop() unregisters all hotkeys cleanly")
    } finally {
        try DirDelete(tmp, true)
    }
}

TestBuildHotkeyString()
TestKeyboardSyncRotationOverridesAndCooldown()

FileAppend("`nTotal: " gPassed " passed, " gFailed " failed`n", "*")
ExitApp(gFailed > 0 ? 1 : 0)
