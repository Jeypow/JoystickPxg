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
    dir := A_Temp "\JoystickPxg_CdTest_" A_TickCount "_" Random(1000, 9999)
    DirCreate(dir)
    return dir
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

TestCooldownFormatting() {
    AssertEq(ConfigManager.FormatCooldownShort(0), "", "0s formats empty")
    AssertEq(ConfigManager.FormatCooldownShort(45), "45s", "45s formats as 45s")
    AssertEq(ConfigManager.FormatCooldownShort(180), "3m", "180s formats as 3m")
    AssertEq(ConfigManager.FormatCooldownShort(150), "2m30s", "150s formats as 2m30s")

    AssertEq(ConfigManager.FormatCooldownRemaining(0), "", "0ms remaining formats empty")
    AssertEq(ConfigManager.FormatCooldownRemaining(179100), "3:00", "179.1s rounds up to 3:00")
    AssertEq(ConfigManager.FormatCooldownRemaining(125000), "2:05", "125s formats as 2:05")
    AssertEq(ConfigManager.FormatCooldownRemaining(44200), "45s", "44.2s rounds up to 45s")
    AssertEq(ConfigManager.FormatCooldownRemaining(500), "1s", "0.5s rounds up to 1s")
}

TestGeneralButtonCooldown() {
    exec := ClockMockExecutor()
    exec.Configure("Event", 15)

    m := Map(
        "id", "btn_revive",
        "name", "Revive",
        "enabled", 1,
        "action", Map(
            "type", "key",
            "key", "F9",
            "modifiers", [],
            "triggerMode", "hold",
            "cooldownSec", 180
        )
    )

    ; 1o clique dispara normalmente e inicia cooldown de 3 minutos (180000ms)
    exec.ClearSent()
    exec.HandleMapping(m, true)
    AssertEq(exec.sent.Length, 1, "1st press executes key down")
    AssertEq(exec.sent[1], "{Blind}{F9 down}", "1st press sends F9 down")
    AssertEq(exec.GetMappingCooldownRemainingMs("btn_revive"), 180000, "Cooldown starts at 180000ms")

    ; Soltar o botao (key-up) continua permitido mesmo em cooldown para nunca prender tecla
    exec.ClearSent()
    exec.HandleMapping(m, false)
    AssertEq(exec.sent.Length, 1, "Key-up still fires during cooldown")
    AssertEq(exec.sent[1], "{Blind}{F9 up}", "Key-up releases F9 safely")

    ; Apos 60s ainda esta em cooldown -> bloqueia novo clique
    exec.AdvanceMs(60000)
    AssertEq(exec.GetMappingCooldownRemainingMs("btn_revive"), 120000, "120000ms remaining after 1 minute")
    exec.ClearSent()
    exec.HandleMapping(m, true)
    AssertEq(exec.sent.Length, 0, "Press blocked while cooldown is active")

    ; Apos completar os 3 minutos (+120000ms) -> fica ativo novamente
    exec.AdvanceMs(120000)
    AssertEq(exec.GetMappingCooldownRemainingMs("btn_revive"), 0, "Cooldown reaches 0 after 3 minutes")
    exec.ClearSent()
    exec.HandleMapping(m, true)
    AssertEq(exec.sent.Length, 1, "Press succeeds again once cooldown expires")
    AssertEq(exec.sent[1], "{Blind}{F9 down}", "Sends F9 again after cooldown")

    ; ReleaseAll limpa cooldowns
    exec.ReleaseAll()
    AssertEq(exec.GetMappingCooldownRemainingMs("btn_revive"), 0, "ReleaseAll clears active cooldowns")
}

TestPerStepCooldownAndRotationWindowVisual() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)
        exec := ClockMockExecutor()
        exec.Configure("Event", 15)

        m := cfg.AddMapping(Map(
            "name", "Skills CD",
            "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "A",
            "enabled", 1,
            "action", Map(
                "type", "macro",
                "triggerMode", "step_cycle",
                "syncRotation", 1,
                "rotationCircleSize", 52,
                "rotationOrientation", "vertical",
                "cooldownSec", 0,
                "steps", [
                    Map("kind", "tap", "key", "F1", "modifiers", [], "holdMs", 15, "delayAfterMs", 0, "cooldownSec", 180),
                    Map("kind", "tap", "key", "F2", "modifiers", [], "holdMs", 15, "delayAfterMs", 0, "cooldownSec", 30)
                ]
            )
        ))

        rw := RotationWindow(cfg, m["id"], exec)
        exec.stepCycleCallback := (mid, stepIdx, total) => rw.OnMacroStepExecuted(mid, stepIdx)

        ; 1o clique no controle executa F1 (CD 180s)
        exec.ClearSent()
        exec.HandleMapping(m, true)
        Sleep(35)
        AssertEq(exec.sent[1], "{Blind}{F1 down}", "1st cycle click sends F1")
        AssertEq(exec.GetStepCooldownRemainingMs(m["id"], 1), 180000, "Step 1 starts 180s cooldown")

        ; Clique direto no circulo 1 enquanto em cooldown deve ser bloqueado
        exec.ClearSent()
        resBlocked := rw.SelectSlotFromUser(1)
        Sleep(30)
        AssertEq(resBlocked, false, "Direct click on circle 1 blocked while on cooldown")
        AssertEq(exec.sent.Length, 0, "Blocked circle click sends no key")

        ; 2o clique no controle executa F2 (CD 30s)
        exec.ClearSent()
        exec.HandleMapping(m, true)
        Sleep(35)
        AssertEq(exec.sent[1], "{Blind}{F2 down}", "2nd cycle click sends F2")
        AssertEq(exec.GetStepCooldownRemainingMs(m["id"], 2), 30000, "Step 2 starts 30s cooldown")

        ; Ambos em cooldown -> 3o clique no controle nao dispara nada
        exec.ClearSent()
        exec.HandleMapping(m, true)
        Sleep(30)
        AssertEq(exec.sent.Length, 0, "Cycle press blocked when all steps are on cooldown")

        ; Avanca 30s -> F2 fica pronto enquanto F1 ainda tem 150s -> proximo clique pula F1 e executa F2!
        exec.AdvanceMs(30000)
        AssertEq(exec.GetStepCooldownRemainingMs(m["id"], 1), 150000, "Step 1 still has 150s remaining")
        AssertEq(exec.GetStepCooldownRemainingMs(m["id"], 2), 0, "Step 2 is ready after 30s")

        exec.ClearSent()
        exec.HandleMapping(m, true)
        Sleep(35)
        AssertEq(exec.sent[1], "{Blind}{F2 down}", "Cycle skips step 1 on cooldown and fires ready step 2")

        ; Renderizacao visual da janela com cooldown ativo
        rw.Show()
        AssertTrue(rw._lastRenderOk, "RotationWindow renders cooldown overlay cleanly")
        cdInfo := rw.GetSlotCooldownInfo(1)
        AssertEq(cdInfo.remainingMs, 150000, "RotationWindow reports 150000ms remaining for circle 1")
        AssertEq(cdInfo.totalMs, 180000, "RotationWindow reports 180000ms total for circle 1")
        rw.Close()
    } finally {
        try DirDelete(tmp, true)
    }
}

TestCooldownEditorsUI() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)
        step := Map("kind", "tap", "key", "F1", "modifiers", [], "holdMs", 15, "delayAfterMs", 0, "cooldownSec", 180)
        m := cfg.AddMapping(Map(
            "name", "Buff",
            "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "A",
            "enabled", 1,
            "action", Map(
                "type", "macro",
                "triggerMode", "step_cycle",
                "syncRotation", 1,
                "cooldownSec", 120,
                "steps", [step]
            )
        ))

        ; ActionEditor carrega 120s como 2 min
        ed := ActionEditor(0, m, "", cfg)
        try {
            AssertEq(ed.edtCooldown.Value, "2", "ActionEditor displays 120s as 2")
            AssertEq(ed.ddlCooldownUnit.Value, 2, "ActionEditor selects min (2) for 120s")
            col4 := ed.lvSteps.GetText(1, 4)
            AssertTrue(InStr(col4, "CD 3m") > 0, "ActionEditor step list displays step cooldown 'CD 3m'")
        } finally {
            ed.Close()
        }

        ; StepStyleDialog carrega 180s como 3 min e reset zera para 0
        dlg := StepStyleDialog(0, 1, step, "")
        try {
            AssertEq(dlg.edtCooldown.Value, "3", "StepStyleDialog displays 180s as 3")
            AssertEq(dlg.ddlCooldownUnit.Value, 2, "StepStyleDialog selects min (2) for 180s")
            dlg._OnResetDefaults()
            AssertEq(dlg.edtCooldown.Value, "0", "StepStyleDialog reset clears cooldown to 0")
        } finally {
            dlg.Close()
        }
    } finally {
        try DirDelete(tmp, true)
    }
}

TestCooldownFormatting()
TestGeneralButtonCooldown()
TestPerStepCooldownAndRotationWindowVisual()
TestCooldownEditorsUI()

FileAppend("`nTotal: " gPassed " passed, " gFailed " failed`n", "*")
ExitApp(gFailed > 0 ? 1 : 0)
