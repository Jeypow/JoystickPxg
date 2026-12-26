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
        FileAppend("[FAIL] " msg " | expected='" expected "' actual='" actual "'`n", "*")
    }
}

AssertTrue(cond, msg) {
    AssertEq(cond ? 1 : 0, 1, msg)
}

CreateTempDir(tag) {
    dir := A_Temp "\jpxg_" tag "_" A_TickCount "_" Random(1000, 9999)
    DirCreate(dir)
    return dir
}

class MockTriggerExecutor extends ActionExecutor {
    events := []

    HandleMapping(mapping, isDown) {
        this.events.Push({ id: mapping.Get("id", ""), isDown: isDown ? 1 : 0 })
    }
}

TestConfigAndHotkeyBuilding() {
    dir := CreateTempDir("kbd_trig_cfg")
    try {
        AssertEq(KeyboardSync.BuildBlockingHotkeyString("g", []), "$g", "BuildBlockingHotkeyString builds $g for simple key")
        AssertEq(KeyboardSync.BuildBlockingHotkeyString("1", ["Alt"]), "$!1", "BuildBlockingHotkeyString builds $!1 for Alt+1")
        AssertEq(KeyboardSync.BuildBlockingHotkeyString("x", ["Ctrl", "Shift"]), "$^+x", "BuildBlockingHotkeyString builds $^+x for Ctrl+Shift+X")
        AssertEq(KeyboardSync.BuildBlockingHotkeyString("{F8}", []), "$F8", "BuildBlockingHotkeyString strips braces for {F8}")
        AssertEq(KeyboardSync.BuildBlockingHotkeyString("LButton", []), "", "BuildBlockingHotkeyString rejects mouse buttons")

        m := ConfigManager.CreateStandaloneWidgetMapping("Skill G")
        AssertEq(ConfigManager.FormatKeyboardTrigger(m), "", "New widget starts with empty keyboard trigger")

        cfg := ConfigManager(dir)
        m["id"] := "w_g"
        cfg.AddMapping(m)
        AssertTrue(cfg.SetWidgetKeyboardTrigger("w_g", "g", ["Alt"]), "SetWidgetKeyboardTrigger persists Alt+g")
        AssertEq(ConfigManager.FormatKeyboardTrigger(cfg.FindMappingById("w_g")), "Alt+g", "FormatKeyboardTrigger returns Alt+g")

        ; Recarrega do disco
        cfg2 := ConfigManager(dir)
        mReload := cfg2.FindMappingById("w_g")
        AssertEq(mReload.Get("triggerKey", ""), "g", "triggerKey persists in JSON")
        AssertEq(mReload.Get("triggerModifiers", []).Length, 1, "triggerModifiers persists in JSON")

        AssertTrue(cfg2.ClearWidgetKeyboardTrigger("w_g"), "ClearWidgetKeyboardTrigger clears trigger")
        AssertEq(ConfigManager.FormatKeyboardTrigger(cfg2.FindMappingById("w_g")), "", "FormatKeyboardTrigger empty after clear")
    } finally {
        try DirDelete(dir, true)
    }
}

TestBlockingTriggerRegistrationExecutionAndDeduplication() {
    dir := CreateTempDir("kbd_trig_exec")
    ks := ""
    try {
        cfg := ConfigManager(dir)
        exec := MockTriggerExecutor()
        canRun := true
        highlights := []

        m1 := ConfigManager.CreateStandaloneWidgetMapping("Macro Rot")
        m1["id"] := "w1"
        m1["action"]["type"] := "macro"
        m1["action"]["triggerMode"] := "step_cycle"
        m1["action"]["steps"] := [
            Map("kind", "tap", "key", "F1", "modifiers", [], "ms", 50),
            Map("kind", "tap", "key", "F2", "modifiers", [], "ms", 50)
        ]
        m1["triggerKey"] := "F9"
        m1["triggerModifiers"] := ["Ctrl", "Alt"]
        cfg.AddMapping(m1)

        ; Widget com triggerKey igual a sua propria action key: bloqueador deve ter prioridade sem conflito com ~ passthrough
        m2 := ConfigManager.CreateStandaloneWidgetMapping("Same Key")
        m2["id"] := "w2"
        m2["action"]["type"] := "key"
        m2["action"]["key"] := "F10"
        m2["triggerKey"] := "F10"
        m2["triggerModifiers"] := ["Ctrl", "Alt"]
        cfg.AddMapping(m2)

        ks := KeyboardSync(cfg, exec, () => canRun, (mid, isDown) => highlights.Push({ id: mid, isDown: isDown ? 1 : 0 }))
        ks.SyncFromConfig()

        AssertTrue(ks.HasRegisteredTriggerHotkey("$^!F9"), "Registers blocking hotkey $^!F9 with HotIf")
        AssertTrue(ks.HasRegisteredTriggerHotkey("$^!F10"), "Registers blocking hotkey $^!F10")
        AssertTrue(ks.HasRegisteredHotkey("~F1"), "Keeps passthrough sync hotkey ~F1 for macro step")
        AssertTrue(!ks.HasRegisteredHotkey("~^!F10"), "Does not register conflicting passthrough ~ for same combo as blocking trigger")

        ; Dispara Down -> executa HandleMapping(true) e destaca UI
        ks._OnTriggerHotkeyDown("$^!F9")
        AssertEq(exec.events.Length, 1, "Trigger Down calls HandleMapping(true) once")
        AssertEq(exec.events[1].id, "w1", "Triggered mapping is w1")
        AssertEq(exec.events[1].isDown, 1, "Event isDown=1")
        AssertEq(highlights.Length, 1, "UI highlight notified on trigger Down")

        ; Auto-repeat do Windows (segundo Down antes de Up) deve ser ignorado
        ks._OnTriggerHotkeyDown("$^!F9")
        AssertEq(exec.events.Length, 1, "Auto-repeat Down ignored while key is already held")

        ; Dispara Up -> executa HandleMapping(false) e limpa destaque
        ks._OnTriggerHotkeyUp("$^!F9")
        AssertEq(exec.events.Length, 2, "Trigger Up calls HandleMapping(false)")
        AssertEq(exec.events[2].isDown, 0, "Event isDown=0")
        AssertEq(highlights.Length, 2, "UI highlight cleared on trigger Up")
        AssertEq(highlights[2].isDown, 0, "Highlight isDown=0")

        ; Com canRun=false (pausado ou fora da janela alvo), Down e ignorado
        canRun := false
        ks._OnTriggerHotkeyDown("$^!F9")
        AssertEq(exec.events.Length, 2, "Trigger Down blocked when canSyncCallback returns false")

        ks.Stop()
        AssertEq(ks.GetRegisteredTriggerCount(), 0, "Stop clears all registered blocking trigger hotkeys")
    } finally {
        if (ks)
            try ks.Stop()
        try DirDelete(dir, true)
    }
}

TestInspectorAndSidebarTriggerUI() {
    dir := CreateTempDir("kbd_trig_ui")
    mw := ""
    try {
        cfg := ConfigManager(dir)
        m := ConfigManager.CreateStandaloneWidgetMapping("Combo Z")
        m["id"] := "w_ui"
        m["action"]["key"] := "1"
        m["action"]["modifiers"] := ["Ctrl"]
        m["action"]["type"] := "combo"
        m["triggerKey"] := "z"
        m["triggerModifiers"] := ["Alt"]
        cfg.AddMapping(m)

        exec := ActionExecutor()
        mw := MainWindow(cfg, exec)
        mw.RefreshUI()

        mw.sidebar.SelectItem("widget", "w_ui")
        mw._OnSidebarSelect("widget", "w_ui")

        AssertEq(mw.inspector.edtWidKbdTrigger.Value, "Alt+z", "Inspector displays configured keyboard trigger 'Alt+z'")
        lbl := mw.sidebar.GetMappingNodeLabel("w_ui")
        AssertTrue(InStr(lbl, "Alt+z") > 0, "SidebarTree node label shows configured keyboard trigger")

        ; Limpar gatilho pelo inspector
        mw.inspector._OnClearKeyboardTrigger()
        AssertEq(mw.inspector.edtWidKbdTrigger.Value, "(Nenhum)", "Clearing trigger updates inspector field to (Nenhum)")
        AssertEq(cfg.FindMappingById("w_ui").Get("triggerKey", ""), "", "Clearing trigger persists empty triggerKey")

        ; Digitar gatilho diretamente no campo e sair do foco
        mw.inspector.edtWidKbdTrigger.Value := "Ctrl+Shift+g"
        mw.inspector._OnKeyboardTriggerEditChanged()
        AssertEq(ConfigManager.FormatKeyboardTrigger(cfg.FindMappingById("w_ui")), "Ctrl+Shift+g", "Typing 'Ctrl+Shift+g' directly in field saves keyboard trigger")
    } finally {
        if (mw) {
            try mw.rotationMgr.CloseAll()
            try mw.inspector.CloseSubDialogs()
            try mw.sidebar.Destroy()
            try mw.gui.Destroy()
        }
        try DirDelete(dir, true)
    }
}

TestGroupHotkeysToggleIndependentFromVisibility() {
    dir := CreateTempDir("grp_hk_toggle")
    ks := ""
    mw := ""
    try {
        cfg := ConfigManager(dir)
        exec := MockTriggerExecutor()

        m1 := ConfigManager.CreateStandaloneWidgetMapping("Skill Grupo")
        m1["id"] := "w_g1"
        m1["action"]["type"] := "key"
        m1["action"]["key"] := "F5"
        m1["triggerKey"] := "F11"
        m1["triggerModifiers"] := ["Ctrl", "Alt"]
        cfg.AddMapping(m1)

        grp := cfg.CreateWidgetGroup("GrupoHotkeys")
        cfg.MoveWidgetToGroup("w_g1", grp["id"])

        ; Padrao: hotkeysEnabled=1, visible=0 (independentes!)
        AssertTrue(cfg.IsGroupHotkeysEnabled(grp["id"]), "New group starts with hotkeysEnabled=1")
        AssertTrue(cfg.IsMappingHotkeysEnabled("w_g1"), "Widget hotkeys active even when group visible=0")

        ks := KeyboardSync(cfg, exec, () => true)
        ks.SyncFromConfig()
        AssertTrue(ks.HasRegisteredTriggerHotkey("$^!F11"), "Trigger hotkey registered when group hotkeysEnabled=1 and visible=0")
        AssertTrue(ks.HasRegisteredHotkey("~F5"), "Passthrough hotkey registered when group hotkeysEnabled=1")

        ; Desativa hotkeys do grupo mantendo visible=1 (na tela, mas sem hotkeys!)
        cfg.SetGroupVisible(grp["id"], true)
        AssertTrue(cfg.SetGroupHotkeysEnabled(grp["id"], false), "SetGroupHotkeysEnabled(false) succeeds")
        AssertEq(cfg.GetWidgetGroup(grp["id"])["visible"], 1, "Disabling group hotkeys does NOT hide group visibility")
        AssertTrue(!cfg.IsMappingHotkeysEnabled("w_g1"), "IsMappingHotkeysEnabled returns false when group hotkeys disabled")

        ks.SyncFromConfig()
        AssertTrue(!ks.HasRegisteredTriggerHotkey("$^!F11"), "Blocking trigger hotkey unregistered when group hotkeys disabled")
        AssertTrue(!ks.HasRegisteredHotkey("~F5"), "Passthrough hotkey unregistered when group hotkeys disabled")

        ; Persiste apos recarregar do disco
        cfg2 := ConfigManager(dir)
        AssertTrue(!cfg2.IsGroupHotkeysEnabled(grp["id"]), "Group hotkeysEnabled=0 persists in JSON")

        ; UI: InspectorPanel e SidebarTree refletem e alternam chkGrpHotkeysEnabled independentemente
        mw := MainWindow(cfg, exec)
        mw.RefreshUI()
        mw.sidebar.SelectItem("group", grp["id"])
        mw._OnSidebarSelect("group", grp["id"])

        AssertEq(mw.inspector.chkGrpHotkeysEnabled.Value, 0, "Inspector loads chkGrpHotkeysEnabled=0")
        grpNodeId := mw.sidebar._groupNodeById[grp["id"]]
        AssertTrue(InStr(mw.sidebar.tv.GetText(grpNodeId), "Hotkeys OFF") > 0, "SidebarTree shows [Hotkeys OFF] tag on group")

        ; Reativa pelo checkbox do inspector
        mw.inspector.chkGrpHotkeysEnabled.Value := 1
        mw.inspector._OnGroupHotkeysEnabledChanged()
        AssertTrue(cfg.IsGroupHotkeysEnabled(grp["id"]), "Re-enabling chkGrpHotkeysEnabled sets hotkeysEnabled=1")
        AssertTrue(cfg.IsMappingHotkeysEnabled("w_g1"), "Widget hotkeys active again after re-enabling group")

        ks.SyncFromConfig()
        AssertTrue(ks.HasRegisteredTriggerHotkey("$^!F11"), "Trigger hotkey re-registered after re-enabling group hotkeys")
    } finally {
        if (ks)
            try ks.Stop()
        if (mw) {
            try mw.rotationMgr.CloseAll()
            try mw.inspector.CloseSubDialogs()
            try mw.sidebar.Destroy()
            try mw.gui.Destroy()
        }
        try DirDelete(dir, true)
    }
}

TestSideMouseButtonTriggersAndSync() {
    dir := CreateTempDir("side_mouse_trig")
    ks := ""
    try {
        AssertEq(KeyboardSync.NormalizeKeyName("mx1"), "XButton1", "Normalizes mx1 to XButton1")
        AssertEq(KeyboardSync.NormalizeKeyName("X2"), "XButton2", "Normalizes X2 to XButton2")
        AssertEq(KeyboardSync.NormalizeKeyName("Mouse4"), "XButton1", "Normalizes Mouse4 to XButton1")
        AssertEq(KeyboardSync.NormalizeKeyName("MB5"), "XButton2", "Normalizes MB5 to XButton2")
        AssertEq(KeyboardSync.BuildBlockingHotkeyString("XButton1", []), "$XButton1", "BuildBlockingHotkeyString allows XButton1")
        AssertEq(KeyboardSync.BuildBlockingHotkeyString("MX2", ["Ctrl"]), "$^XButton2", "BuildBlockingHotkeyString allows Ctrl+MX2 -> $^XButton2")
        AssertEq(KeyboardSync.BuildHotkeyString("XButton2", []), "~XButton2", "BuildHotkeyString allows passthrough ~XButton2")
        AssertEq(KeyboardSync.BuildBlockingHotkeyString("RButton", []), "", "BuildBlockingHotkeyString still rejects RButton for safety")

        parsed := InspectorPanel.ParseKeyboardTriggerText("Ctrl+MX1")
        AssertEq(parsed.key, "XButton1", "ParseKeyboardTriggerText normalizes Ctrl+MX1 key to XButton1")
        AssertEq(parsed.modifiers.Length, 1, "ParseKeyboardTriggerText keeps Ctrl modifier")

        cfg := ConfigManager(dir)
        exec := MockTriggerExecutor()
        m1 := ConfigManager.CreateStandaloneWidgetMapping("Macro Lateral")
        m1["id"] := "w_x1"
        m1["action"]["type"] := "macro"
        m1["action"]["triggerMode"] := "step_cycle"
        m1["action"]["steps"] := [
            Map("kind", "mouse", "mouseButton", "XButton2", "holdMs", 30, "delayAfterMs", 100),
            Map("kind", "tap", "key", "F1", "modifiers", [], "delayAfterMs", 100)
        ]
        m1["triggerKey"] := "XButton1"
        m1["triggerModifiers"] := []
        cfg.AddMapping(m1)

        ks := KeyboardSync(cfg, exec, () => true)
        ks.SyncFromConfig()
        AssertTrue(ks.HasRegisteredTriggerHotkey("$XButton1"), "Registers blocking trigger $XButton1")
        AssertTrue(ks.HasRegisteredHotkey("~XButton2"), "Registers passthrough sync ~XButton2 for mouse macro step")

        ks._OnTriggerHotkeyDown("$XButton1")
        AssertEq(exec.events.Length, 1, "XButton1 Down triggers macro widget")
        AssertEq(exec.events[1].id, "w_x1", "Triggered widget is w_x1")
        ks._OnTriggerHotkeyUp("$XButton1")
        AssertEq(exec.events.Length, 2, "XButton1 Up releases macro widget")
    } finally {
        if (ks)
            try ks.Stop()
        try DirDelete(dir, true)
    }
}

TestConfigAndHotkeyBuilding()
TestBlockingTriggerRegistrationExecutionAndDeduplication()
TestInspectorAndSidebarTriggerUI()
TestGroupHotkeysToggleIndependentFromVisibility()
TestSideMouseButtonTriggersAndSync()

FileAppend("`nTotal: " gPassed " passed, " gFailed " failed`n", "*")
ExitApp(gFailed > 0 ? 1 : 0)
