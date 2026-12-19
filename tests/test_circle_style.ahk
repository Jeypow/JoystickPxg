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
    dir := A_Temp "\JoystickPxg_StyleTest_" A_TickCount "_" Random(1000, 9999)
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

TestCircleStyleResolutionAndPersistence() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)
        steps := [
            Map(
                "kind", "tap", "key", "F1", "modifiers", [], "holdMs", 15, "delayAfterMs", 0,
                "circleText", "Fogo",
                "circleColor", "EF4444",
                "circleActiveColor", "",
                "circleTextColor", ""
            ),
            Map(
                "kind", "tap", "key", "F2", "modifiers", [], "holdMs", 15, "delayAfterMs", 0,
                "circleText", "Raio",
                "circleColor", "FACC15",
                "circleActiveColor", "3B82F6",
                "circleTextColor", ""
            ),
            Map(
                "kind", "tap", "key", "F3", "modifiers", [], "holdMs", 15, "delayAfterMs", 0,
                "circleText", "",
                "circleColor", "",
                "circleActiveColor", "",
                "circleTextColor", "FF00FF"
            )
        ]

        m := cfg.AddMapping(Map(
            "name", "Time",
            "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "A",
            "enabled", 1,
            "action", Map(
                "type", "macro",
                "triggerMode", "step_cycle",
                "syncRotation", 1,
                "rotationCircleSize", 54,
                "rotationOrientation", "vertical",
                "steps", steps
            )
        ))

        ; Recarrega do disco para confirmar persistência de estilo no JSON
        cfg2 := ConfigManager(tmp)
        rw := RotationWindow(cfg2, m["id"])

        ; Texto personalizado vs fallback automático
        AssertEq(rw.GetSlotLabel(1), "Fogo", "Slot 1 uses custom circleText 'Fogo'")
        AssertEq(rw.GetSlotLabel(2), "Raio", "Slot 2 uses custom circleText 'Raio'")
        AssertEq(rw.GetSlotLabel(3), "F3", "Slot 3 falls back to key 'F3' when circleText is empty")

        ; Cores inativas em 50% de opacidade (alpha = 0x80)
        s1Inact := rw.ResolveStepColors(1, false)
        AssertEq(s1Inact.fill, 0x80EF4444, "Slot 1 inactive fill is custom red at 50% alpha (0x80EF4444)")

        ; Cor ativa automática quando tem cor personalizada mantém base vibrante com alpha maior e borda clara
        s1Act := rw.ResolveStepColors(1, true)
        AssertTrue((s1Act.fill >> 24) >= 0x80, "Slot 1 active fill preserves translucency/visibility")
        AssertTrue(s1Act.fill != s1Inact.fill, "Slot 1 active fill differs visually from inactive")

        ; Contraste automático do texto em cor clara (amarelo FACC15) escolhe texto escuro
        s2Inact := rw.ResolveStepColors(2, false)
        AssertEq(s2Inact.fill, 0x80FACC15, "Slot 2 inactive fill is yellow at 50% alpha")
        AssertEq(s2Inact.text & 0x00FFFFFF, 0x0F172A, "Light yellow circle auto-selects dark text for contrast")

        ; Cor ativa explícita (azul 3B82F6) em slot 2
        s2Act := rw.ResolveStepColors(2, true)
        AssertEq(s2Act.fill & 0x00FFFFFF, 0x3B82F6, "Slot 2 active fill uses explicit circleActiveColor")

        ; Cor do texto explícita (FF00FF) em slot 3
        s3Inact := rw.ResolveStepColors(3, false)
        AssertEq(s3Inact.text & 0x00FFFFFF, 0xFF00FF, "Slot 3 uses explicit circleTextColor")
        AssertEq(s3Inact.fill, RotationWindow.COLOR_INACTIVE_FILL, "Slot 3 without custom color keeps default inactive fill")

        ; Renderização real com cores customizadas + item no menu direito
        rw.Show()
        AssertTrue(rw._lastRenderOk, "UpdateLayeredWindow renders custom styled circles cleanly")
        ctx := rw._BuildContextMenu(1)
        AssertTrue(MenuContainsText(ctx, "Estilo"), "Context menu on circle includes Estilo option")
        rw.Close()
    } finally {
        try DirDelete(tmp, true)
    }
}

TestStepStyleDialogAndActionEditor() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)
        step := Map(
            "kind", "tap", "key", "F1", "modifiers", [], "holdMs", 15, "delayAfterMs", 0,
            "circleText", "Agua",
            "circleColor", "3B82F6",
            "circleActiveColor", "22C55E",
            "circleTextColor", "FFFFFF"
        )
        m := cfg.AddMapping(Map(
            "name", "Macro Estilo",
            "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "A",
            "enabled", 1,
            "action", Map(
                "type", "macro",
                "triggerMode", "step_cycle",
                "syncRotation", 1,
                "rotationCircleSize", 50,
                "rotationOrientation", "vertical",
                "steps", [step]
            )
        ))

        ; Testa carregamento e Reset no StepStyleDialog
        savedStyle := ""
        dlg := StepStyleDialog(0, 1, step, (st) => (savedStyle := st))
        try {
            AssertEq(dlg.edtText.Value, "Agua", "StepStyleDialog loads circleText")
            AssertEq(dlg.circleColor, "3B82F6", "StepStyleDialog loads circleColor")
            AssertEq(dlg.activeColor, "22C55E", "StepStyleDialog loads circleActiveColor")
            AssertEq(dlg.textColor, "FFFFFF", "StepStyleDialog loads circleTextColor")

            dlg._OnResetDefaults()
            AssertEq(dlg.edtText.Value, "", "Reset clears custom text")
            AssertEq(dlg.circleColor, "", "Reset clears custom circleColor")
            AssertEq(dlg.activeColor, "", "Reset clears custom activeColor")
            AssertEq(dlg.textColor, "", "Reset clears custom textColor")
        } finally {
            dlg.Close()
        }

        ; Testa normalização de hex no StepStyleDialog
        AssertEq(StepStyleDialog.NormalizeHex("#ef4444"), "EF4444", "NormalizeHex strips # and uppercases")
        AssertEq(StepStyleDialog.NormalizeHex("invalid"), "", "NormalizeHex rejects invalid hex")

        ; Testa botão Estilo no ActionEditor
        ed := ActionEditor(0, m, "", cfg)
        try {
            AssertTrue(ed.btnStepStyle != "", "ActionEditor creates btnStepStyle")
            AssertTrue(ed.btnStepStyle.Enabled, "btnStepStyle enabled in step_cycle mode")
            col4 := ed.lvSteps.GetText(1, 4)
            AssertTrue(InStr(col4, "Agua") > 0, "ActionEditor step list shows custom circle text summary")

            ed.ddlMacroMode.Choose(1)
            ed._UpdateModeStates()
            AssertEq(ed.btnStepStyle.Enabled, false, "btnStepStyle disabled outside step_cycle mode")
        } finally {
            ed.Close()
        }
    } finally {
        try DirDelete(tmp, true)
    }
}

TestCircleStyleResolutionAndPersistence()
TestStepStyleDialogAndActionEditor()

FileAppend("`nTotal: " gPassed " passed, " gFailed " failed`n", "*")
ExitApp(gFailed > 0 ? 1 : 0)
