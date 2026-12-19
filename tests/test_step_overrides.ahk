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
    dir := A_Temp "\JoystickPxg_OvTest_" A_TickCount "_" Random(1000, 9999)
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

MakeKeyAction(keyName, mode := "tap") {
    return Map(
        "type", "key",
        "key", keyName,
        "modifiers", [],
        "triggerMode", mode,
        "turboMs", 120,
        "mouseButton", "LButton",
        "steps", [],
        "syncRotation", 0
    )
}

TestConfigOverridesPersistenceAndCleanup() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)
        mBtnX := cfg.AddMapping(Map("name", "Botao X", "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "X", "enabled", 1, "action", MakeKeyAction("a")))
        mBtnY := cfg.AddMapping(Map("name", "Botao Y", "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "Y", "enabled", 1, "action", MakeKeyAction("z")))

        mRot := cfg.AddMapping(Map(
            "name", "Rotacao",
            "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "RB",
            "enabled", 1,
            "action", Map(
                "type", "macro",
                "triggerMode", "step_cycle",
                "syncRotation", 1,
                "steps", [
                    Map(
                        "kind", "tap", "key", "F1", "modifiers", [], "holdMs", 15, "delayAfterMs", 0,
                        "overrides", [
                            Map("targetMappingId", mBtnX["id"], "action", MakeKeyAction("b")),
                            Map("targetMappingId", mBtnY["id"], "action", MakeKeyAction("m"))
                        ]
                    ),
                    Map(
                        "kind", "tap", "key", "F2", "modifiers", [], "holdMs", 15, "delayAfterMs", 0,
                        "overrides", [
                            Map("targetMappingId", mBtnX["id"], "action", MakeKeyAction("c"))
                        ]
                    )
                ]
            )
        ))

        ; Recarrega do disco e verifica overrides persistidos
        cfg2 := ConfigManager(tmp)
        reloaded := cfg2.FindMappingById(mRot["id"])
        ovs1 := reloaded["action"]["steps"][1]["overrides"]
        AssertEq(ovs1.Length, 2, "Step 1 overrides persisted (2 entries)")
        AssertEq(ovs1[1]["targetMappingId"], mBtnX["id"], "Step 1 override 1 targets Botao X")
        AssertEq(ovs1[1]["action"]["key"], "b", "Step 1 override 1 action key is b")

        ; Remover Botao X (indice 1) deve limpar suas referencias nos overrides de todos os passos
        cfg2.RemoveMapping(1)
        reloadedAfter := cfg2.FindMappingById(mRot["id"])
        AssertEq(reloadedAfter["action"]["steps"][1]["overrides"].Length, 1, "RemoveMapping removes deleted button from step 1 overrides")
        AssertEq(reloadedAfter["action"]["steps"][1]["overrides"][1]["targetMappingId"], mBtnY["id"], "Remaining override in step 1 still targets Botao Y")
        AssertEq(reloadedAfter["action"]["steps"][2]["overrides"].Length, 0, "RemoveMapping removes deleted button from step 2 overrides")
    } finally {
        try DirDelete(tmp, true)
    }
}

TestExecutorDynamicStepOverridesAndSafety() {
    exec := RecordingActionExecutor()
    exec.Configure("Event", 15)

    mBtnX := Map("id", "btn_x", "name", "Botao X", "enabled", 1, "action", MakeKeyAction("a", "hold"))
    mBtnY := Map("id", "btn_y", "name", "Botao Y", "enabled", 1, "action", MakeKeyAction("z", "tap"))

    mRot := Map(
        "id", "btn_rot",
        "name", "Rotacao",
        "enabled", 1,
        "action", Map(
            "type", "macro",
            "triggerMode", "step_cycle",
            "syncRotation", 1,
            "steps", [
                Map(
                    "kind", "tap", "key", "F1", "modifiers", [], "holdMs", 15, "delayAfterMs", 0,
                    "overrides", [
                        Map("targetMappingId", "btn_x", "action", MakeKeyAction("b", "hold")),
                        Map("targetMappingId", "btn_y", "action", MakeKeyAction("m", "tap"))
                    ]
                ),
                Map(
                    "kind", "tap", "key", "F2", "modifiers", [], "holdMs", 15, "delayAfterMs", 0,
                    "overrides", [
                        Map("targetMappingId", "btn_x", "action", MakeKeyAction("c", "tap"))
                    ]
                ),
                Map(
                    "kind", "tap", "key", "F3", "modifiers", [], "holdMs", 15, "delayAfterMs", 0,
                    "overrides", []
                )
            ]
        )
    )

    changeCount := 0
    exec.overridesChangedCallback := () => (changeCount += 1)

    ; Antes de qualquer passo: Botao X envia 'a' (hold)
    exec.ClearSent()
    exec.HandleMapping(mBtnX, true)
    AssertEq(exec.sent[1], "{Blind}{a down}", "Before cycle, Botao X uses default action 'a'")

    ; Passo 1 acionado enquanto Botao X estava segurando 'a':
    ; deve soltar 'a' com seguranca, disparar F1, e ativar overrides (X -> b, Y -> m)
    exec.ClearSent()
    exec.HandleMapping(mRot, true)
    Sleep(35)
    AssertTrue(changeCount >= 1, "overridesChangedCallback fired on step 1")

    ; Verifica se '{a up}' foi enviado para nao deixar tecla presa
    releasedA := false
    for s in exec.sent {
        if (s = "{a up}" || s = "{Blind}{a up}")
            releasedA := true
    }
    AssertTrue(releasedA, "Held key 'a' safely released when override replaces Botao X")

    ; Agora Botao X envia 'b' e Botao Y envia 'm'
    ovX := exec.GetActiveOverrideAction("btn_x")
    AssertTrue(ovX is Map && ovX["key"] == "b", "GetActiveOverrideAction returns 'b' for btn_x on step 1")

    exec.ClearSent()
    exec.HandleMapping(mBtnX, true)
    AssertEq(exec.sent[1], "{Blind}{b down}", "On step 1, Botao X executes override 'b'")
    exec.HandleMapping(mBtnX, false)

    exec.ClearSent()
    exec.HandleMapping(mBtnY, true)
    Sleep(35)
    AssertEq(exec.sent[1], "{Blind}{m down}", "On step 1, Botao Y executes override 'm'")

    ; Passo 2: Botao X vira 'c', Botao Y nao esta listado -> volta para acao padrao 'z'
    exec.ClearSent()
    exec.HandleMapping(mRot, true)
    Sleep(35)
    AssertEq(exec.GetActiveOverrideAction("btn_y"), "", "On step 2, Botao Y override is cleared")

    exec.ClearSent()
    exec.HandleMapping(mBtnX, true)
    Sleep(35)
    AssertEq(exec.sent[1], "{Blind}{c down}", "On step 2, Botao X executes override 'c'")

    exec.ClearSent()
    exec.HandleMapping(mBtnY, true)
    Sleep(35)
    AssertEq(exec.sent[1], "{Blind}{z down}", "On step 2, Botao Y reverts to default action 'z'")

    ; Passo 3: sem overrides -> Botao X tambem volta para 'a'
    exec.HandleMapping(mRot, true)
    Sleep(35)
    exec.ClearSent()
    exec.HandleMapping(mBtnX, true)
    AssertEq(exec.sent[1], "{Blind}{a down}", "On step 3 (no overrides), Botao X reverts to default 'a'")
    exec.HandleMapping(mBtnX, false)

    ; 4o clique volta para Passo 1 -> Botao X volta a ser 'b'
    exec.HandleMapping(mRot, true)
    Sleep(35)
    exec.ClearSent()
    exec.HandleMapping(mBtnX, true)
    AssertEq(exec.sent[1], "{Blind}{b down}", "Cycle wrap to step 1 restores override 'b' for Botao X")
    exec.HandleMapping(mBtnX, false)

    ; ReleaseAll limpa todos os overrides ativos
    exec.ReleaseAll()
    AssertEq(exec.GetActiveOverrideAction("btn_x"), "", "ReleaseAll clears active overrides")
}

TestRotationWindowManualClickAppliesOverrides() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)
        exec := RecordingActionExecutor()
        exec.Configure("Event", 15)

        mBtnX := cfg.AddMapping(Map("name", "Botao X", "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "X", "enabled", 1, "action", MakeKeyAction("a")))
        mRot := cfg.AddMapping(Map(
            "name", "Rotacao",
            "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "RB",
            "enabled", 1,
            "action", Map(
                "type", "macro",
                "triggerMode", "step_cycle",
                "syncRotation", 1,
                "steps", [
                    Map("kind", "tap", "key", "F1", "modifiers", [], "holdMs", 15, "delayAfterMs", 0,
                        "overrides", [Map("targetMappingId", mBtnX["id"], "action", MakeKeyAction("1"))]),
                    Map("kind", "tap", "key", "F2", "modifiers", [], "holdMs", 15, "delayAfterMs", 0,
                        "overrides", [Map("targetMappingId", mBtnX["id"], "action", MakeKeyAction("2"))]),
                    Map("kind", "tap", "key", "F3", "modifiers", [], "holdMs", 15, "delayAfterMs", 0,
                        "overrides", [Map("targetMappingId", mBtnX["id"], "action", MakeKeyAction("3"))])
                ]
            )
        ))

        rw := RotationWindow(cfg, mRot["id"], exec)

        ; Clicar manualmente no circulo 2 ja deve aplicar o override do passo 2 ('2') imediatamente
        rw.SelectSlotFromUser(2)
        exec.ClearSent()
        exec.HandleMapping(mBtnX, true)
        Sleep(35)
        AssertEq(exec.sent[1], "{Blind}{2 down}", "Manual click on circle 2 immediately applies step 2 override")

        ; Proximo clique na rotacao vai para passo 3 ('3')
        exec.HandleMapping(mRot, true)
        Sleep(35)
        exec.ClearSent()
        exec.HandleMapping(mBtnX, true)
        Sleep(35)
        AssertEq(exec.sent[1], "{Blind}{3 down}", "Following rotation press advances to step 3 override")
    } finally {
        try DirDelete(tmp, true)
    }
}

TestStepOverridesDialogAndMainWindowDisplay() {
    tmp := CreateTempDir()
    mw := ""
    try {
        cfg := ConfigManager(tmp)
        exec := RecordingActionExecutor()
        mBtnX := cfg.AddMapping(Map("name", "Botao X", "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "X", "enabled", 1, "action", MakeKeyAction("a")))
        mRot := cfg.AddMapping(Map(
            "name", "Rotacao",
            "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "RB",
            "enabled", 1,
            "action", Map(
                "type", "macro",
                "triggerMode", "step_cycle",
                "syncRotation", 1,
                "steps", [
                    Map("kind", "tap", "key", "F1", "modifiers", [], "holdMs", 15, "delayAfterMs", 0,
                        "overrides", [Map("targetMappingId", mBtnX["id"], "action", MakeKeyAction("k"))])
                ]
            )
        ))

        ; Verifica construcao do ActionEditor com botao de trocas e StepOverridesDialog
        ed := ActionEditor(0, mRot, "", cfg)
        try {
            AssertTrue(ed.btnStepOverrides != "", "ActionEditor creates btnStepOverrides")
            AssertTrue(ed.btnStepOverrides.Enabled, "btnStepOverrides enabled in step_cycle mode")
            ed.ddlMacroMode.Choose(1)
            ed._UpdateModeStates()
            AssertEq(ed.btnStepOverrides.Enabled, false, "btnStepOverrides disabled outside step_cycle mode")
        } finally {
            ed.Close()
        }

        dlg := StepOverridesDialog(0, cfg, mRot["id"], 1, mRot["action"]["steps"][1]["overrides"], "")
        try {
            AssertEq(dlg.overrides.Length, 1, "StepOverridesDialog loads existing overrides")
            AssertEq(dlg.availableTargets.Length, 1, "StepOverridesDialog excludes the macro mapping itself from targets")
            AssertEq(dlg.availableTargets[1]["id"], mBtnX["id"], "Available target is Botao X")
        } finally {
            dlg.Close()
        }

        ; MainWindow atualiza texto do nó quando override fica ativo
        mw := MainWindow(cfg, exec)
        mw.RefreshUI()
        exec.HandleMapping(mRot, true)
        Sleep(35)
        col7 := mw.GetMappingDisplaySummary(mBtnX["id"])
        AssertTrue(InStr(col7, "Troca") > 0 && InStr(col7, "k") > 0, "MainWindow displays active override action in SidebarTree")

        exec.ReleaseAll()
        col7Restored := mw.GetMappingDisplaySummary(mBtnX["id"])
        AssertTrue(InStr(col7Restored, "Troca") = 0 && InStr(col7Restored, "a") > 0, "MainWindow restores default action text after ReleaseAll")
    } finally {
        if (mw) {
            try mw.sidebar.Destroy()
            try mw.gui.Destroy()
        }
        try DirDelete(tmp, true)
    }
}

TestConfigOverridesPersistenceAndCleanup()
TestExecutorDynamicStepOverridesAndSafety()
TestRotationWindowManualClickAppliesOverrides()
TestStepOverridesDialogAndMainWindowDisplay()

FileAppend("`nTotal: " gPassed " passed, " gFailed " failed`n", "*")
ExitApp(gFailed > 0 ? 1 : 0)
