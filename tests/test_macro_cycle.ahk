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
#Include "..\src\ui\StepOverridesDialog.ahk"
#Include "..\src\ui\ActionEditor.ahk"
#Include "..\src\ui\RotationWindow.ahk"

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

class RecordingActionExecutor extends ActionExecutor {
    sent := []

    _SendRaw(str) {
        this.sent.Push(str)
    }

    ClearSent() {
        this.sent := []
    }
}

TestFormatAndEditorMapping() {
    AssertEq(ConfigManager.FormatTriggerMode("step_cycle"), "Ciclo por Clique", "FormatTriggerMode formats step_cycle")
    AssertEq(ActionEditor._MacroModeToIdx("step_cycle"), 4, "_MacroModeToIdx maps step_cycle to 4")
    AssertEq(ActionEditor._IdxToMacroMode(4), "step_cycle", "_IdxToMacroMode maps 4 to step_cycle")

    mapping := Map(
        "id", "m_cycle_ui",
        "name", "Combo Ciclo",
        "backend", "XInput",
        "deviceId", "XINPUT_0",
        "deviceName", "Controle",
        "inputId", "A",
        "inputLabel", "A",
        "enabled", 1,
        "action", Map(
            "type", "macro",
            "triggerMode", "step_cycle",
            "steps", [
                Map("kind", "tap", "key", "F1", "modifiers", [], "holdMs", 15, "delayAfterMs", 0),
                Map("kind", "tap", "key", "F2", "modifiers", [], "holdMs", 15, "delayAfterMs", 0)
            ]
        )
    )

    ed := ActionEditor(0, mapping, "")
    try {
        AssertEq(ed.ddlMacroMode.Value, 4, "ActionEditor selects option 4 for step_cycle")
    } finally {
        ed.Close()
    }
}

TestStepCycleExecutionOrderAndWrap() {
    exec := RecordingActionExecutor()
    exec.Configure("Event", 15)

    mapping := Map(
        "id", "m_cycle_1",
        "name", "Rotacao Macro",
        "enabled", 1,
        "action", Map(
            "type", "macro",
            "triggerMode", "step_cycle",
            "steps", [
                Map("kind", "tap", "key", "F1", "modifiers", [], "holdMs", 15, "delayAfterMs", 0),
                Map("kind", "wait", "ms", 100),
                Map("kind", "tap", "key", "F2", "modifiers", ["Ctrl"], "holdMs", 15, "delayAfterMs", 0),
                Map("kind", "mouse", "mouseButton", "RButton", "holdMs", 15, "delayAfterMs", 0)
            ]
        )
    )

    ; 1o clique -> F1
    exec.ClearSent()
    exec.HandleMapping(mapping, true)
    Sleep(40)
    AssertEq(exec.sent.Length, 2, "1st click sends down+up for F1")
    if (exec.sent.Length >= 2) {
        AssertEq(exec.sent[1], "{Blind}{F1 down}", "1st click presses F1")
        AssertEq(exec.sent[2], "{F1 up}", "1st click releases F1")
    }

    ; Soltar o botao nao deve disparar nem avancar
    exec.ClearSent()
    exec.HandleMapping(mapping, false)
    Sleep(30)
    AssertEq(exec.sent.Length, 0, "Key-up does not execute or advance cycle")

    ; 2o clique -> pula wait e executa Ctrl+F2
    exec.ClearSent()
    exec.HandleMapping(mapping, true)
    Sleep(40)
    AssertEq(exec.sent.Length, 4, "2nd click skips wait and sends Ctrl+F2 down+up")
    if (exec.sent.Length >= 4) {
        AssertEq(exec.sent[1], "{LCtrl down}", "2nd click presses LCtrl")
        AssertEq(exec.sent[2], "{F2 down}", "2nd click presses F2")
        AssertEq(exec.sent[3], "{F2 up}", "2nd click releases F2")
        AssertEq(exec.sent[4], "{LCtrl up}", "2nd click releases LCtrl")
    }

    ; 3o clique -> clique direito do mouse (RButton)
    exec.ClearSent()
    exec.HandleMapping(mapping, true)
    Sleep(40)
    AssertEq(exec.sent.Length, 2, "3rd click sends RButton down+up")
    if (exec.sent.Length >= 2) {
        AssertEq(exec.sent[1], "{Blind}{RButton down}", "3rd click presses RButton")
        AssertEq(exec.sent[2], "{RButton up}", "3rd click releases RButton")
    }

    ; 4o clique -> volta para a 1a acao (F1)
    exec.ClearSent()
    exec.HandleMapping(mapping, true)
    Sleep(40)
    AssertEq(exec.sent.Length, 2, "4th click wraps back to 1st action (F1)")
    if (exec.sent.Length >= 1)
        AssertEq(exec.sent[1], "{Blind}{F1 down}", "4th click presses F1 again")

    ; ReleaseAll reinicia o indice para o passo 1
    exec.ReleaseAll()
    exec.ClearSent()
    exec.HandleMapping(mapping, true)
    Sleep(40)
    AssertEq(exec.sent.Length, 2, "After ReleaseAll, next click starts from 1st action")
    if (exec.sent.Length >= 1)
        AssertEq(exec.sent[1], "{Blind}{F1 down}", "After ReleaseAll, 1st action is F1")
}

CreateTempDir() {
    dir := A_Temp "\JoystickPxg_MacroTest_" A_TickCount "_" Random(1000, 9999)
    DirCreate(dir)
    return dir
}

TestRotationSyncedMacroAndEditor() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)

        steps6 := [
            Map("kind", "tap", "key", "F1", "modifiers", [], "holdMs", 15, "delayAfterMs", 0),
            Map("kind", "tap", "key", "F2", "modifiers", [], "holdMs", 15, "delayAfterMs", 0),
            Map("kind", "tap", "key", "F3", "modifiers", [], "holdMs", 15, "delayAfterMs", 0),
            Map("kind", "tap", "key", "F4", "modifiers", [], "holdMs", 15, "delayAfterMs", 0),
            Map("kind", "tap", "key", "F5", "modifiers", [], "holdMs", 15, "delayAfterMs", 0),
            Map("kind", "tap", "key", "F6", "modifiers", [], "holdMs", 15, "delayAfterMs", 0)
        ]

        mA := cfg.AddMapping(Map(
            "name", "Macro A",
            "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "A",
            "enabled", 1,
            "action", Map("type", "macro", "triggerMode", "step_cycle", "syncRotation", 1, "steps", steps6)
        ))

        found := cfg.FindRotationSyncedMacro()
        AssertTrue(found is Map && found["id"] == mA["id"], "FindRotationSyncedMacro finds synced macro A")

        ; Adicionar segunda macro com syncRotation=1 mantém ambas ativas (múltiplas janelas de rotação)
        mB := cfg.AddMapping(Map(
            "name", "Macro B",
            "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "B",
            "enabled", 1,
            "action", Map("type", "macro", "triggerMode", "step_cycle", "syncRotation", 1, "steps", [
                Map("kind", "tap", "key", "1", "modifiers", [], "holdMs", 15, "delayAfterMs", 0),
                Map("kind", "tap", "key", "2", "modifiers", [], "holdMs", 15, "delayAfterMs", 0)
            ])
        ))
        allSynced := cfg.FindRotationSyncedMacros()
        AssertEq(allSynced.Length, 2, "Multiple macros can be synced with rotation windows simultaneously")
        reloadedA := cfg.FindMappingById(mA["id"])
        AssertEq(reloadedA["action"].Get("syncRotation", 0), 1, "First synced macro remains active")

        ; ActionEditor: checkbox habilitado apenas no modo step_cycle e sem limite fixo de 6 ações
        ed := ActionEditor(0, mB, "")
        try {
            AssertEq(ed.chkMacroRotation.Value, 1, "ActionEditor checks syncRotation checkbox for synced macro")
            AssertTrue(ed.chkMacroRotation.Enabled, "syncRotation checkbox is enabled in step_cycle mode")
            ed.ddlMacroMode.Choose(1)
            ed._UpdateModeStates()
            AssertEq(ed.chkMacroRotation.Enabled, false, "syncRotation checkbox is disabled outside step_cycle mode")
            ed.ddlMacroMode.Choose(4)
            ed._UpdateModeStates()
            AssertTrue(ed.chkMacroRotation.Enabled, "syncRotation checkbox re-enables in step_cycle mode")

            ; Sem limite de 6 acoes
            ed.macroSteps := ConfigManager.DeepClone(steps6)
            AssertTrue(ed.CanAddActionableStep(), "Can add >6 actionable steps in rotation macro")
        } finally {
            ed.Close()
        }
    } finally {
        try DirDelete(tmp, true)
    }
}

TestMacroRotationEndToEndSync() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)
        exec := RecordingActionExecutor()
        exec.Configure("Event", 15)

        steps6 := []
        loop 6
            steps6.Push(Map("kind", "tap", "key", "F" A_Index, "modifiers", [], "holdMs", 15, "delayAfterMs", 0))

        m := cfg.AddMapping(Map(
            "name", "Rotacao 6",
            "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "A",
            "enabled", 1,
            "action", Map("type", "macro", "triggerMode", "step_cycle", "syncRotation", 1, "steps", steps6)
        ))

        rw := RotationWindow(cfg, "", exec)
        exec.stepCycleCallback := (mappingId, executedIdx, total) => rw.OnMacroStepExecuted(mappingId, executedIdx)

        ; Rotulos nos circulos 1..6 devem refletir os passos F1..F6 da macro sincronizada
        AssertEq(rw.GetSlotLabel(1), "F1", "Circle 1 shows step 1 label F1")
        AssertEq(rw.GetSlotLabel(6), "F6", "Circle 6 shows step 6 label F6")

        ; Cliques 1..6 avancam tecla e circulo juntos
        loop 6 {
            expectedKey := "{Blind}{F" A_Index " down}"
            exec.ClearSent()
            exec.HandleMapping(m, true)
            Sleep(35)
            AssertEq(rw.activeSlot, A_Index, "Click " A_Index " activates circle " A_Index)
            AssertTrue(exec.sent.Length >= 1 && exec.sent[1] == expectedKey, "Click " A_Index " sends F" A_Index)
        }

        ; 7o clique volta para F1 e circulo 1
        exec.ClearSent()
        exec.HandleMapping(m, true)
        Sleep(35)
        AssertEq(rw.activeSlot, 1, "7th click wraps circle back to 1")
        AssertTrue(exec.sent.Length >= 1 && exec.sent[1] == "{Blind}{F1 down}", "7th click wraps key back to F1")

        ; Clique manual no circulo 4 sincroniza o proximo clique do controle para F5 (circulo 5)
        rw.SelectSlotFromUser(4)
        AssertEq(rw.activeSlot, 4, "Manual click activates circle 4")
        exec.ClearSent()
        exec.HandleMapping(m, true)
        Sleep(35)
        AssertEq(rw.activeSlot, 5, "Next controller click after selecting circle 4 activates circle 5")
        AssertTrue(exec.sent.Length >= 1 && exec.sent[1] == "{Blind}{F5 down}", "Next controller click after selecting circle 4 sends F5")

        ; Clique manual no ultimo circulo (6) faz proximo clique voltar para F1 (circulo 1)
        rw.SelectSlotFromUser(6)
        exec.ClearSent()
        exec.HandleMapping(m, true)
        Sleep(35)
        AssertEq(rw.activeSlot, 1, "Next controller click after selecting circle 6 wraps to circle 1")
        AssertTrue(exec.sent.Length >= 1 && exec.sent[1] == "{Blind}{F1 down}", "Next controller click after selecting circle 6 sends F1")
    } finally {
        try DirDelete(tmp, true)
    }
}

TestFormatAndEditorMapping()
TestStepCycleExecutionOrderAndWrap()
TestRotationSyncedMacroAndEditor()
TestMacroRotationEndToEndSync()

FileAppend("`nTotal: " gPassed " passed, " gFailed " failed`n", "*")
ExitApp(gFailed > 0 ? 1 : 0)
