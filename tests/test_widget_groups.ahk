#Requires AutoHotkey v2.0
#SingleInstance Force

OnError((err, mode) => (
    FileAppend("[ERROR] " err.Message " (" err.What " at " err.File ":" err.Line ")`n", "**"),
    ExitApp(1)
))

#Include "..\src\utils\Json.ahk"
#Include "..\src\core\ConfigManager.ahk"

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

TestCooldownDisplayModeAndWindowOpacity() {
    dir := CreateTempDir("grp_opt")
    try {
        AssertEq(ConfigManager.NormalizeCooldownDisplayMode("always"), "always", "NormalizeCooldownDisplayMode keeps always")
        AssertEq(ConfigManager.NormalizeCooldownDisplayMode("only_when_ready"), "only_when_ready", "NormalizeCooldownDisplayMode keeps only_when_ready")
        AssertEq(ConfigManager.NormalizeCooldownDisplayMode("fade_in_during_cd"), "fade_in_during_cd", "NormalizeCooldownDisplayMode keeps fade_in_during_cd")
        AssertEq(ConfigManager.NormalizeCooldownDisplayMode("invalid"), "always", "NormalizeCooldownDisplayMode defaults unknown to always")

        cfg := ConfigManager(dir)
        AssertEq(cfg.GetMainWindowOpacity(), 88, "Default mainWindowOpacity is 88%")
        cfg.SetMainWindowOpacity(50)
        AssertEq(cfg.GetMainWindowOpacity(), 65, "mainWindowOpacity clamps min to 65%")
        cfg.SetMainWindowOpacity(120)
        AssertEq(cfg.GetMainWindowOpacity(), 100, "mainWindowOpacity clamps max to 100%")
        cfg.SetMainWindowOpacity(82)

        cfg2 := ConfigManager(dir)
        AssertEq(cfg2.GetMainWindowOpacity(), 82, "mainWindowOpacity persists in settings.json")

        defAct := ConfigManager.CreateDefaultAction()
        AssertEq(defAct["widgetWidth"], 50, "Default action has widgetWidth=50")
        AssertEq(defAct["widgetHeight"], 50, "Default action has widgetHeight=50")
        AssertEq(defAct["widgetLockRatio"], 1, "Default action has widgetLockRatio=1")
        AssertEq(defAct["widgetOpacity"], 50, "Default action has widgetOpacity=50")
        AssertEq(defAct["cooldownDisplayMode"], "always", "Default action has cooldownDisplayMode=always")
        AssertEq(defAct["fadeDurationMs"], 300, "Default action has fadeDurationMs=300")
    } finally {
        try DirDelete(dir, true)
    }
}

TestWidgetGroupsCrudAndExclusivity() {
    dir := CreateTempDir("grp_crud")
    try {
        cfg := ConfigManager(dir)
        AssertEq(cfg.ListWidgetGroups().Length, 0, "Starts with 0 widget groups")

        m1 := ConfigManager.CreateStandaloneWidgetMapping("Ataque")
        m1["id"] := "w1"
        m1["action"]["key"] := "1"
        cfg.AddMapping(m1)

        m2 := ConfigManager.CreateStandaloneWidgetMapping("Cura")
        m2["id"] := "w2"
        m2["action"]["key"] := "2"
        cfg.AddMapping(m2)

        m3 := ConfigManager.CreateStandaloneWidgetMapping("Buff")
        m3["id"] := "w3"
        m3["action"]["key"] := "3"
        cfg.AddMapping(m3)

        gHunt := cfg.CreateWidgetGroup("Hunt")
        gPvp := cfg.CreateWidgetGroup("PvP")
        AssertTrue(gHunt is Map && gHunt["id"] != "", "CreateWidgetGroup returns valid group with id")
        AssertEq(gHunt["scale"], 100, "New group starts with scale=100")
        AssertEq(gHunt["expanded"], 1, "New group starts expanded=1")
        AssertEq(gHunt["visible"], 0, "New group starts visible=0")
        AssertEq(gHunt["dragTogether"], 1, "New group starts dragTogether=1")
        AssertEq(cfg.ListWidgetGroups().Length, 2, "2 widget groups created")

        ; Pertencimento exclusivo
        AssertTrue(cfg.MoveWidgetToGroup("w1", gHunt["id"]), "Move w1 into Hunt succeeds")
        AssertTrue(cfg.MoveWidgetToGroup("w2", gHunt["id"]), "Move w2 into Hunt succeeds")
        AssertEq(cfg.FindWidgetGroupId("w1"), gHunt["id"], "FindWidgetGroupId returns Hunt for w1")
        AssertEq(cfg.GetWidgetGroup(gHunt["id"])["widgetIds"].Length, 2, "Hunt has 2 widgets")

        ; Mover w2 de Hunt para PvP remove automaticamente de Hunt
        AssertTrue(cfg.MoveWidgetToGroup("w2", gPvp["id"]), "Move w2 to PvP succeeds")
        AssertEq(cfg.FindWidgetGroupId("w2"), gPvp["id"], "w2 now belongs to PvP")
        AssertEq(cfg.GetWidgetGroup(gHunt["id"])["widgetIds"].Length, 1, "Hunt now has 1 widget after moving w2")
        AssertEq(cfg.GetWidgetGroup(gPvp["id"])["widgetIds"].Length, 1, "PvP now has 1 widget")

        ; Mover w2 para fora de grupo ("")
        AssertTrue(cfg.MoveWidgetToGroup("w2", ""), "Move w2 out of group succeeds")
        AssertEq(cfg.FindWidgetGroupId("w2"), "", "w2 is now ungrouped")
        AssertEq(cfg.GetWidgetGroup(gPvp["id"])["widgetIds"].Length, 0, "PvP has 0 widgets after ungrouping w2")

        ; Propriedades de grupo (scale clamp, expanded, visible, dragTogether, icon, rename)
        AssertTrue(cfg.SetGroupScale(gHunt["id"], 25), "SetGroupScale clamps low")
        AssertEq(cfg.GetWidgetGroup(gHunt["id"])["scale"], 40, "Scale clamped to min 40")
        AssertTrue(cfg.SetGroupScale(gHunt["id"], 250), "SetGroupScale clamps high")
        AssertEq(cfg.GetWidgetGroup(gHunt["id"])["scale"], 200, "Scale clamped to max 200")
        AssertTrue(cfg.SetGroupScale(gHunt["id"], 135), "SetGroupScale sets 135")
        AssertTrue(cfg.SetGroupExpanded(gHunt["id"], false), "SetGroupExpanded sets 0")
        AssertTrue(cfg.SetGroupVisible(gHunt["id"], true), "SetGroupVisible sets 1")
        AssertTrue(cfg.SetGroupDragTogether(gHunt["id"], false), "SetGroupDragTogether sets 0")
        AssertTrue(cfg.SetGroupIcon(gHunt["id"], "C:\icons\hunt.png"), "SetGroupIcon stores path")
        AssertTrue(cfg.RenameWidgetGroup(gHunt["id"], "Rotacao Hunt"), "RenameWidgetGroup succeeds")
        AssertTrue(cfg.SetWidgetIcon("w1", "C:\icons\atk.png"), "SetWidgetIcon stores path")
        AssertTrue(cfg.SetWidgetVisible("w3", true), "SetWidgetVisible stores 1")

        ; Persistencia apos recarregar
        cfgReload := ConfigManager(dir)
        gReload := cfgReload.GetWidgetGroup(gHunt["id"])
        AssertEq(gReload["name"], "Rotacao Hunt", "Renamed group persists")
        AssertEq(gReload["scale"], 135, "Group scale persists")
        AssertEq(gReload["expanded"], 0, "Group expanded=0 persists")
        AssertEq(gReload["visible"], 1, "Group visible=1 persists")
        AssertEq(gReload["dragTogether"], 0, "Group dragTogether=0 persists")
        AssertEq(gReload["icon"], "C:\icons\hunt.png", "Group icon persists")
        AssertEq(cfgReload.FindMappingById("w1").Get("widgetIcon", ""), "C:\icons\atk.png", "Widget icon persists")
        AssertEq(cfgReload.FindMappingById("w3").Get("widgetVisible", 0), 1, "Standalone widgetVisible persists")

        ; RemoveMapping limpa referencia no grupo
        cfgReload.RemoveMapping(1) ; remove w1
        AssertEq(cfgReload.GetWidgetGroup(gHunt["id"])["widgetIds"].Length, 0, "RemoveMapping removes widgetId from group")

        ; Excluir grupo nao apaga widgets (ficam soltos)
        cfgReload.MoveWidgetToGroup("w2", gPvp["id"])
        AssertTrue(cfgReload.DeleteWidgetGroup(gPvp["id"]), "DeleteWidgetGroup succeeds")
        AssertEq(cfgReload.FindWidgetGroupId("w2"), "", "Widgets become ungrouped when their group is deleted")
        AssertTrue(cfgReload.FindMappingById("w2") is Map, "Deleting group keeps widget mapping intact")
    } finally {
        try DirDelete(dir, true)
    }
}

TestLegacyWidgetPacksOneTimeMigration() {
    dir := CreateTempDir("grp_mig")
    try {
        ; Cria perfil legado com widgetPacks mas sem widgetGroups
        cfg := ConfigManager(dir)
        m1 := ConfigManager.CreateStandaloneWidgetMapping("TP1")
        m1["id"] := "w1"
        cfg.AddMapping(m1)
        m2 := ConfigManager.CreateStandaloneWidgetMapping("TP2")
        m2["id"] := "w2"
        cfg.AddMapping(m2)
        cfg.SaveWidgetPack("Teleports", ["w1", "w2"])
        cfg.SaveWidgetPack("Outros", ["w2"])
        ; Remove chave widgetGroups no JSON para simular perfil antigo salvo antes desta versao
        cfg.currentProfile.Delete("widgetGroups")
        cfg.SaveProfile()

        cfgMigrated := ConfigManager(dir)
        groups := cfgMigrated.ListWidgetGroups()
        AssertEq(groups.Length, 2, "Legacy widgetPacks migrated into 2 widgetGroups")
        ; Exclusividade respeitada na migracao: w2 pertence a exatamente 1 grupo
        totalAssigned := 0
        for grp in groups {
            for wid in grp["widgetIds"] {
                if (wid = "w2")
                    totalAssigned += 1
            }
        }
        AssertEq(totalAssigned, 1, "Migrated shared widget belongs exclusively to 1 group")
        ; widgetPacks legado continua intacto
        AssertEq(cfgMigrated.GetWidgetPack("Teleports").Length, 2, "Legacy widgetPacks preserved intact")
        AssertEq(cfgMigrated.GetWidgetPack("Outros").Length, 1, "Legacy second pack preserved intact")
    } finally {
        try DirDelete(dir, true)
    }
}

TestCooldownDisplayModeAndWindowOpacity()
TestWidgetGroupsCrudAndExclusivity()
TestLegacyWidgetPacksOneTimeMigration()

FileAppend("`nTotal: " gPassed " passed, " gFailed " failed`n", "*")
ExitApp(gFailed > 0 ? 1 : 0)
