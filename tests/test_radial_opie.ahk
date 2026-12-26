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
#Include "..\src\ui\RadialRingWindow.ahk"
#Include "..\src\ui\GroupAnchorWindow.ahk"
#Include "..\src\ui\WidgetPacksDialog.ahk"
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
        FileAppend("[FAIL] " msg " | expected='" String(expected) "' actual='" String(actual) "'`n", "*")
    }
}

AssertTrue(cond, msg) {
    AssertEq(cond ? 1 : 0, 1, msg)
}

CreateTempDir(tag) {
    dir := A_Temp "\jpxg_opie_" tag "_" A_TickCount "_" Random(1000, 9999)
    DirCreate(dir)
    return dir
}

class MockRadialExecutor extends ActionExecutor {
    sent := []
    _SendRaw(str) {
        this.sent.Push(str)
    }
}

TestRadialConfigPersistence() {
    dir := CreateTempDir("cfg")
    try {
        cfg := ConfigManager(dir)
        grp := cfg.CreateWidgetGroup("Teleportes")
        gid := grp["id"]

        def := cfg.GetGroupRadialConfig(gid)
        AssertEq(def["radialEnabled"], 0, "Radial starts disabled by default")
        AssertEq(def["radialTriggerMode"], "hold_release", "Default radial mode is hold_release")
        AssertEq(def["radialRadius"], 115, "Default radial radius is 115")
        AssertEq(def["radialColor"], "38BDF8", "Default radial color is cyan 38BDF8")

        AssertTrue(cfg.SetGroupRadialConfig(gid, Map(
            "radialEnabled", 1,
            "radialTriggerMode", "toggle_click",
            "radialRadius", 145,
            "radialItemSize", 60,
            "radialAnchorSize", 58,
            "radialColor", "#facc15"
        )), "SetGroupRadialConfig succeeds")
        AssertTrue(cfg.SetGroupRadialTrigger(gid, "XButton1", ["Alt"]), "SetGroupRadialTrigger succeeds")
        AssertEq(ConfigManager.FormatGroupRadialTrigger(cfg.GetWidgetGroup(gid)), "Alt+XButton1", "Formats radial trigger as Alt+XButton1")

        ; Recarrega do disco
        cfg2 := ConfigManager(dir)
        r2 := cfg2.GetGroupRadialConfig(gid)
        AssertEq(r2["radialEnabled"], 1, "radialEnabled persists in JSON")
        AssertEq(r2["radialTriggerMode"], "toggle_click", "radialTriggerMode persists in JSON")
        AssertEq(r2["radialRadius"], 145, "radialRadius persists in JSON")
        AssertEq(r2["radialItemSize"], 60, "radialItemSize persists in JSON")
        AssertEq(r2["radialAnchorSize"], 58, "radialAnchorSize persists in JSON")
        AssertEq(r2["radialColor"], "FACC15", "radialColor normalized and persisted")
        AssertEq(ConfigManager.FormatGroupRadialTrigger(cfg2.GetWidgetGroup(gid)), "Alt+XButton1", "radialTrigger persists in JSON")

        cfg2.ClearGroupRadialTrigger(gid)
        AssertEq(ConfigManager.FormatGroupRadialTrigger(cfg2.GetWidgetGroup(gid)), "", "ClearGroupRadialTrigger clears trigger")
    } finally {
        try DirDelete(dir, true)
    }
}

TestRadialGeometryAndHitTest() {
    lay4 := RadialRingWindow.ComputeRingLayout(4, 120, 52)
    AssertEq(lay4.slots.Length, 4, "4-slot ring builds 4 slots")
    ; Slot 1 fica no topo (cx, cy - radius)
    AssertTrue(Abs(lay4.slots[1].cx - lay4.cx) < 1.0, "Slot 1 is horizontally centered")
    AssertTrue(lay4.slots[1].cy < lay4.cy - 100, "Slot 1 is at 12 o'clock (top)")
    ; Slot 2 fica a direita (3 horas)
    AssertTrue(lay4.slots[2].cx > lay4.cx + 100, "Slot 2 is at 3 o'clock (right)")
    ; Slot 3 fica embaixo (6 horas)
    AssertTrue(lay4.slots[3].cy > lay4.cy + 100, "Slot 3 is at 6 o'clock (bottom)")
    ; Slot 4 fica a esquerda (9 horas)
    AssertTrue(lay4.slots[4].cx < lay4.cx - 100, "Slot 4 is at 9 o'clock (left)")

    ; Hit-test: zona morta central retorna 0
    AssertEq(RadialRingWindow.HitTestSector(0, 0, lay4), 0, "Center deadzone returns 0")
    AssertEq(RadialRingWindow.HitTestSector(10, -10, lay4), 0, "Inside deadzone returns 0")

    ; Hit-test por direcao / setor (estilo OPie)
    AssertEq(RadialRingWindow.HitTestSector(0, -80, lay4), 1, "Up selects slot 1")
    AssertEq(RadialRingWindow.HitTestSector(80, 0, lay4), 2, "Right selects slot 2")
    AssertEq(RadialRingWindow.HitTestSector(0, 80, lay4), 3, "Down selects slot 3")
    AssertEq(RadialRingWindow.HitTestSector(-80, 0, lay4), 4, "Left selects slot 4")

    ; Anti-sobreposicao expande o raio automaticamente com 12 itens
    lay12 := RadialRingWindow.ComputeRingLayout(12, 80, 56)
    AssertTrue(lay12.radius > 80, "Auto-expands radius to prevent overlap with 12 items")
}

TestRadialLiveExecutionAnchorAndHotkey() {
    dir := CreateTempDir("live")
    rm := ""
    ks := ""
    try {
        cfg := ConfigManager(dir)
        exec := MockRadialExecutor()
        exec.Configure("Event", 15)
        rm := RotationManager(cfg, exec)

        grp := cfg.CreateWidgetGroup("Combate OPie")
        gid := grp["id"]

        w1 := ConfigManager.CreateStandaloneWidgetMapping("Skill Fogo")
        w1["id"] := "w_fire"
        w1["action"]["key"] := "F1"
        w1["action"]["cooldownSec"] := 120
        cfg.AddMapping(w1)
        cfg.MoveWidgetToGroup("w_fire", gid)

        w2 := ConfigManager.CreateStandaloneWidgetMapping("Skill Raio")
        w2["id"] := "w_bolt"
        w2["action"]["key"] := "F2"
        cfg.AddMapping(w2)
        cfg.MoveWidgetToGroup("w_bolt", gid)

        ; Ativa botao flutuante da Pasta + atalho XButton2 (modo OPie classico hold_release)
        cfg.SetGroupRadialConfig(gid, Map("radialEnabled", 1, "radialTriggerMode", "hold_release", "radialRadius", 110))
        cfg.SetGroupRadialTrigger(gid, "XButton2", [])

        ; SyncGroupAnchors abre o botao da pasta na tela
        rm.SyncGroupAnchors()
        AssertTrue(rm.groupAnchors.Has(gid) && rm.groupAnchors[gid].IsOpen(), "GroupAnchorWindow opens when radialEnabled=1")

        ; KeyboardSync registra hotkey $XButton2 e dispara HandleRadialTrigger
        radialEvents := []
        ks := KeyboardSync(cfg, exec, () => true, "", (g, isDown) => (radialEvents.Push({ gid: g, down: isDown ? 1 : 0 }), rm.HandleRadialTrigger(g, isDown)))
        ks.SyncFromConfig()
        AssertTrue(ks.HasRegisteredRadialHotkey("$XButton2"), "KeyboardSync registers blocking radial hotkey $XButton2")

        ; Simula segurar XButton2 -> abre roda radial
        ks._OnRadialHotkeyDown("$XButton2")
        AssertTrue(rm.radialRing.IsOpen(), "Holding radial hotkey opens RadialRingWindow")
        AssertEq(rm.radialRing.GetCurrentGroupId(), gid, "Radial ring opened for correct group")

        ; Seleciona item 1 (Skill Fogo) e solta XButton2 -> executa F1 e inicia cooldown de 120s!
        rm.radialRing.selectedIndex := 1
        ks._OnRadialHotkeyUp("$XButton2")
        AssertTrue(!rm.radialRing.IsOpen(), "Releasing hotkey closes RadialRingWindow in hold_release mode")
        AssertTrue(exec.sent.Length > 0, "Releasing hotkey executes selected widget action")
        AssertTrue(exec.GetMappingCooldownRemainingMs("w_fire") > 100000, "Executed widget starts its 120s cooldown")

        ; Modo toggle_click: abrir e cancelar sem executar
        Sleep(40) ; aguarda key-up assincrono de F1
        cfg.SetGroupRadialConfig(gid, Map("radialTriggerMode", "toggle_click"))
        prevSent := exec.sent.Length
        rm.HandleRadialTrigger(gid, true)
        AssertTrue(rm.radialRing.IsOpen(), "toggle_click opens radial on press")
        rm.HandleRadialTrigger(gid, false)
        AssertTrue(rm.radialRing.IsOpen(), "toggle_click stays open on key release")
        rm.HandleRadialTrigger(gid, true)
        AssertTrue(!rm.radialRing.IsOpen(), "Second press in toggle_click closes radial without firing")
        AssertEq(exec.sent.Length, prevSent, "Closing via toggle_click does not fire action")

        ; Desativar hotkeys do grupo desregistra atalho radial
        cfg.SetGroupHotkeysEnabled(gid, false)
        ks.SyncFromConfig()
        AssertTrue(!ks.HasRegisteredRadialHotkey("$XButton2"), "Disabling group hotkeys unregisters radial hotkey")

        ; Desativar radialEnabled fecha o botao flutuante da pasta
        cfg.SetGroupRadialConfig(gid, Map("radialEnabled", 0))
        rm.SyncGroupAnchors()
        AssertTrue(!rm.groupAnchors.Has(gid), "Disabling radialEnabled closes GroupAnchorWindow")
    } finally {
        if (ks)
            try ks.Stop()
        if (rm)
            rm.CloseAll()
        try DirDelete(dir, true)
    }
}

TestRadialConfigPersistence()
TestRadialGeometryAndHitTest()
TestRadialLiveExecutionAnchorAndHotkey()

FileAppend("`nTotal: " gPassed " passed, " gFailed " failed`n", "*")
ExitApp(gFailed > 0 ? 1 : 0)
