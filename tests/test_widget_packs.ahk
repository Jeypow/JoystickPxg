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
    dir := A_Temp "\JoystickPxg_PacksTest_" A_TickCount "_" Random(1000, 9999)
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

MakeWidget(name, keyName) {
    m := ConfigManager.CreateStandaloneWidgetMapping(name)
    m["action"]["type"] := "key"
    m["action"]["key"] := keyName
    m["action"]["syncRotation"] := 1
    return m
}

TestConfigWidgetPacksCrudAndCleanup() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)
        w1 := cfg.AddMapping(MakeWidget("Teleport A", "F1"))
        w2 := cfg.AddMapping(MakeWidget("Teleport B", "F2"))
        w3 := cfg.AddMapping(MakeWidget("Heal", "F3"))

        AssertEq(cfg.ListWidgetPacks().Length, 0, "Starts with 0 widget packs")

        ; Salva pacotes com duplicata proposital para validar deduplicacao
        AssertTrue(cfg.SaveWidgetPack("Teleports", [w1["id"], w2["id"], w1["id"]]), "SaveWidgetPack('Teleports') succeeds")
        AssertTrue(cfg.SaveWidgetPack("Hunt", [w2["id"], w3["id"]]), "SaveWidgetPack('Hunt') succeeds")

        ; Recarrega do disco para confirmar persistencia JSON
        cfg2 := ConfigManager(tmp)
        AssertEq(cfg2.ListWidgetPacks().Length, 2, "2 widget packs persisted")
        tp := cfg2.GetWidgetPack("Teleports")
        AssertEq(tp.Length, 2, "Teleports pack deduplicated to 2 widgets")
        AssertEq(tp[1], w1["id"], "Teleports pack contains w1")
        AssertEq(tp[2], w2["id"], "Teleports pack contains w2")

        ; Renomear pacote preserva itens e atualiza pacote ativo
        cfg2.SetActiveWidgetPackName("Teleports")
        AssertTrue(cfg2.RenameWidgetPack("Teleports", "Cidades"), "RenameWidgetPack succeeds")
        AssertEq(cfg2.GetWidgetPack("Teleports"), "", "Old pack name removed after rename")
        AssertEq(cfg2.GetWidgetPack("Cidades").Length, 2, "Renamed pack preserves widget IDs")
        AssertEq(cfg2.GetActiveWidgetPackName(), "Cidades", "Active pack name follows rename")

        ; Remover widget w2 (indice 2) limpa w2 de todos os pacotes automaticamente
        cfg2.RemoveMapping(2)
        AssertEq(cfg2.GetWidgetPack("Cidades").Length, 1, "RemoveMapping cleans deleted widget from Cidades pack")
        AssertEq(cfg2.GetWidgetPack("Hunt").Length, 1, "RemoveMapping cleans deleted widget from Hunt pack")
        AssertEq(cfg2.GetWidgetPack("Hunt")[1], w3["id"], "Hunt pack keeps w3")

        ; Excluir pacote
        AssertTrue(cfg2.DeleteWidgetPack("Cidades"), "DeleteWidgetPack succeeds")
        AssertEq(cfg2.ListWidgetPacks().Length, 1, "Only 1 pack remains after deletion")
        AssertEq(cfg2.GetActiveWidgetPackName(), "", "Active pack cleared when deleted")
    } finally {
        try DirDelete(tmp, true)
    }
}

TestRotationManagerOpenReplaceAdditiveAndClosePack() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)
        exec := ActionExecutor()
        w1 := cfg.AddMapping(MakeWidget("W1", "F1"))
        w2 := cfg.AddMapping(MakeWidget("W2", "F2"))
        w3 := cfg.AddMapping(MakeWidget("W3", "F3"))
        w4 := cfg.AddMapping(MakeWidget("W4", "F4"))

        cfg.SaveWidgetPack("PackA", [w1["id"], w2["id"]])
        cfg.SaveWidgetPack("PackB", [w2["id"], w3["id"], w4["id"]])

        mgr := RotationManager(cfg, exec)

        ; Abrir PackA (trocar) -> abre apenas W1 e W2
        AssertTrue(mgr.OpenPack("PackA", true), "OpenPack('PackA', replace=true) succeeds")
        AssertEq(mgr.GetOpenCount(), 2, "PackA opens exactly 2 widgets")
        AssertTrue(mgr.IsWindowOpen(w1["id"]), "W1 is open")
        AssertTrue(mgr.IsWindowOpen(w2["id"]), "W2 is open")
        AssertEq(mgr.IsWindowOpen(w3["id"]), false, "W3 is closed")
        AssertEq(cfg.GetActiveWidgetPackName(), "PackA", "Active pack set to PackA")

        ; Guarda HWND de W2 para confirmar que W2 (comum aos dois pacotes) nao pisca/recria ao trocar para PackB
        w2HwndBefore := mgr.GetWindow(w2["id"]).gui.Hwnd

        ; Trocar para PackB -> fecha W1, mantem W2, abre W3 e W4
        AssertTrue(mgr.OpenPack("PackB", true), "OpenPack('PackB', replace=true) succeeds")
        AssertEq(mgr.GetOpenCount(), 3, "PackB leaves exactly 3 widgets open (W2, W3, W4)")
        AssertEq(mgr.IsWindowOpen(w1["id"]), false, "W1 closed when switching to PackB")
        AssertTrue(mgr.IsWindowOpen(w2["id"]), "W2 stays open")
        AssertEq(mgr.GetWindow(w2["id"]).gui.Hwnd, w2HwndBefore, "Shared widget W2 stays open without recreating window")
        AssertTrue(mgr.IsWindowOpen(w3["id"]), "W3 opened")
        AssertTrue(mgr.IsWindowOpen(w4["id"]), "W4 opened")

        ; Abrir junto (somar) PackA -> mantem W2, W3, W4 abertos e abre W1 junto (todos 4 abertos)
        AssertTrue(mgr.OpenPack("PackA", false), "OpenPack('PackA', replace=false) adds PackA widgets")
        AssertEq(mgr.GetOpenCount(), 4, "Additive open keeps all 4 widgets open")
        AssertTrue(mgr.IsWindowOpen(w1["id"]) && mgr.IsWindowOpen(w4["id"]), "Both W1 and W4 are open")

        ; Fechar apenas PackA -> fecha W1 e W2, mantem W3 e W4 abertos
        AssertTrue(mgr.ClosePack("PackA"), "ClosePack('PackA') succeeds")
        AssertEq(mgr.GetOpenCount(), 2, "Closing PackA leaves only W3 and W4 open")
        AssertEq(mgr.IsWindowOpen(w1["id"]), false, "W1 closed by ClosePack")
        AssertEq(mgr.IsWindowOpen(w2["id"]), false, "W2 closed by ClosePack")
        AssertTrue(mgr.IsWindowOpen(w3["id"]) && mgr.IsWindowOpen(w4["id"]), "W3 and W4 remain open")

        ; Menu Widgets lista pacotes diretamente para 1 clique + Gerenciar + Widgets individuais
        sub := Menu()
        mgr.BuildMenu(sub)
        AssertTrue(MenuContainsText(sub, "PackA"), "Widgets menu lists PackA directly for 1-click switch")
        AssertTrue(MenuContainsText(sub, "PackB"), "Widgets menu lists PackB directly for 1-click switch")
        AssertTrue(MenuContainsText(sub, "Pacotes de Widgets"), "Widgets menu includes Pacotes de Widgets submenu")
        AssertTrue(MenuContainsText(sub, "Widgets individuais"), "Widgets menu includes Widgets individuais submenu")

        mgr.CloseAll()
    } finally {
        try DirDelete(tmp, true)
    }
}

TestWidgetPacksDialogUI() {
    tmp := CreateTempDir()
    try {
        cfg := ConfigManager(tmp)
        exec := ActionExecutor()
        w1 := cfg.AddMapping(MakeWidget("W1", "F1"))
        w2 := cfg.AddMapping(MakeWidget("W2", "F2"))
        cfg.SaveWidgetPack("Teleports", [w1["id"]])

        mgr := RotationManager(cfg, exec)
        dlg := WidgetPacksDialog(0, cfg, mgr)
        try {
            AssertEq(dlg.lvPacks.GetCount(), 1, "WidgetPacksDialog loads 1 pack")
            AssertEq(dlg.lvWidgets.GetCount(), 2, "WidgetPacksDialog lists both profile widgets")
            AssertTrue(dlg._IsWidgetRowChecked(1), "Widget W1 is checked for Teleports pack")
            AssertEq(dlg._IsWidgetRowChecked(2), false, "Widget W2 is unchecked for Teleports pack")

            ; Marca todos e salva no pacote
            dlg._CheckAllWidgets(true)
            dlg._SaveSelectedPackWidgets()
            AssertEq(cfg.GetWidgetPack("Teleports").Length, 2, "CheckAll + Save persists both widgets in Teleports pack")
        } finally {
            dlg.Close()
        }
        mgr.CloseAll()
    } finally {
        try DirDelete(tmp, true)
    }
}

TestConfigWidgetPacksCrudAndCleanup()
TestRotationManagerOpenReplaceAdditiveAndClosePack()
TestWidgetPacksDialogUI()

FileAppend("`nTotal: " gPassed " passed, " gFailed " failed`n", "*")
ExitApp(gFailed > 0 ? 1 : 0)
