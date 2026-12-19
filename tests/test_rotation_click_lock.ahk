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
    dir := A_Temp "\JoystickPxg_ClickLock_" A_TickCount "_" Random(1000, 9999)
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

class RecordingActionExecutor extends ActionExecutor {
    sent := []

    _SendRaw(str) {
        this.sent.Push(str)
    }

    ClearSent() {
        this.sent := []
    }
}

MakeKeyAction(keyName) {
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
        "rotationOrientation", "vertical"
    )
}

TestClickCircleExecutesActionAndRespectsTargetWindow() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)
        exec := RecordingActionExecutor()
        exec.Configure("Event", 15)

        mBtnX := cfg.AddMapping(Map("name", "Botao X", "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "X", "enabled", 1, "action", MakeKeyAction("a")))
        mRot := cfg.AddMapping(Map(
            "name", "Rotacao HUD",
            "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "RB",
            "enabled", 1,
            "action", Map(
                "type", "macro",
                "triggerMode", "step_cycle",
                "syncRotation", 1,
                "rotationCircleSize", 50,
                "rotationOrientation", "vertical",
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

        ; Clicar no circulo 2 (modo global sem targetWindow) deve:
        ; 1) executar F2 no executor, 2) ativar circulo 2, 3) aplicar override '2', 4) preparar proximo clique para F3
        exec.ClearSent()
        rw.SelectSlotFromUser(2)
        Sleep(35)
        AssertEq(rw.activeSlot, 2, "Click on circle 2 activates circle 2")
        AssertTrue(exec.sent.Length >= 1 && exec.sent[1] == "{Blind}{F2 down}", "Click on circle 2 sends F2 action")

        ; Override do passo 2 ja esta ativo no Botao X
        exec.ClearSent()
        exec.HandleMapping(mBtnX, true)
        Sleep(35)
        AssertEq(exec.sent[1], "{Blind}{2 down}", "Click on circle 2 applies step 2 override")

        ; Proximo clique no controle continua para passo 3 (F3)
        exec.ClearSent()
        exec.HandleMapping(mRot, true)
        Sleep(35)
        AssertEq(exec.sent[1], "{Blind}{F3 down}", "Following controller press advances to F3")

        ; Quando targetWindow esta configurada para uma janela inexistente, nao envia tecla para janela errada
        cfg.currentProfile["targetWindow"] := "JanelaInexistente_XYZ_999999"
        exec.ClearSent()
        resMissing := rw.SelectSlotFromUser(1)
        Sleep(35)
        AssertEq(resMissing, false, "SelectSlotFromUser returns false when configured targetWindow is not found")
        AssertEq(exec.sent.Length, 0, "Does not send keys when configured targetWindow does not exist")

        ; Quando targetWindow existe (criamos uma janela dummy), ativa-a e envia F1
        dummy := Gui(, "AlvoDummy_JoystickPxg_Test")
        try {
            dummy.Show("w120 h60")
            cfg.currentProfile["targetWindow"] := "AlvoDummy_JoystickPxg_Test"
            exec.ClearSent()
            resFound := rw.SelectSlotFromUser(1)
            Sleep(35)
            AssertEq(resFound, true, "SelectSlotFromUser succeeds when targetWindow exists")
            AssertTrue(exec.sent.Length >= 1 && exec.sent[1] == "{Blind}{F1 down}", "Sends F1 to targetWindow")
            AssertEq(rw.activeSlot, 1, "Activates circle 1 after triggering targetWindow")
        } finally {
            try dummy.Destroy()
        }
    } finally {
        try DirDelete(tmp, true)
    }
}

TestNoActivateAndGlobalLockMode() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)
        exec := RecordingActionExecutor()
        exec.Configure("Event", 15)

        mRot := cfg.AddMapping(Map(
            "name", "Rotacao Lock",
            "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "A",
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

        ; Trava inicia desativada por padrao e persiste em settings.json
        AssertEq(cfg.IsRotationLocked(), false, "Rotation lock defaults to false")
        mgr := RotationManager(cfg, exec)
        mgr.OpenAll()
        w := mgr.GetWindow(mRot["id"])

        ; Verifica estilo WS_EX_NOACTIVATE (0x08000000) para nao roubar foco do jogo
        exStyle := WinGetExStyle(w.gui.Hwnd)
        AssertTrue((exStyle & 0x08000000) != 0, "RotationWindow has WS_EX_NOACTIVATE (does not steal focus)")

        ; Menu da janela (desbloqueada) e submenu principal incluem opcao Bloquear
        ctxUnlocked := w._BuildContextMenu(1)
        AssertTrue(MenuContainsText(ctxUnlocked, "Bloquear"), "Unlocked window context menu includes Bloquear")

        mainSub := Menu()
        mgr.BuildMenu(mainSub)
        AssertTrue(MenuContainsText(mainSub, "Bloquear"), "Main Rotation submenu includes Bloquear")

        ; Ativa bloqueio global e verifica persistencia
        mgr.SetLocked(true)
        AssertEq(cfg.IsRotationLocked(), true, "SetLocked(true) updates config")
        AssertEq(w.IsLocked(), true, "RotationWindow reflects locked state")

        cfgReload := ConfigManager(tmp)
        AssertEq(cfgReload.IsRotationLocked(), true, "Locked state persists in settings.json")

        ; Quando bloqueado, clique direito deve ser bloqueado (nao abre menu)
        AssertEq(w.CanOpenContextMenu(), false, "Context menu is blocked while locked")
        AssertEq(w.CanDragWindow(), false, "Dragging is blocked while locked")

        ; Desbloquear libera novamente
        mgr.ToggleLocked()
        AssertEq(cfg.IsRotationLocked(), false, "ToggleLocked unlocks rotations")
        AssertEq(w.CanOpenContextMenu(), true, "Context menu allowed after unlock")
        AssertEq(w.CanDragWindow(), true, "Dragging allowed after unlock")

        mgr.CloseAll()
    } finally {
        try DirDelete(tmp, true)
    }
}

TestClickCircleExecutesActionAndRespectsTargetWindow()
TestNoActivateAndGlobalLockMode()

FileAppend("`nTotal: " gPassed " passed, " gFailed " failed`n", "*")
ExitApp(gFailed > 0 ? 1 : 0)
