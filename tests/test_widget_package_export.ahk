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
        FileAppend("[FAIL] " msg " | expected='" String(expected) "' actual='" String(actual) "'`n", "*")
    }
}

AssertTrue(cond, msg) {
    AssertEq(cond ? 1 : 0, 1, msg)
}

CreateTempDir(tag) {
    dir := A_Temp "\jpxg_pkg_" tag "_" A_TickCount "_" Random(1000, 9999)
    DirCreate(dir)
    return dir
}

TestExportAndImportWidgetPackageBetweenInstallations() {
    srcInstall := CreateTempDir("src")
    dstInstall := CreateTempDir("dst")
    exportFile := srcInstall "\teleportes_pacote.json"
    try {
        ; === 1) Monta instalação origem com pasta completa (widgets, OPie, overrides internos, assets e posições) ===
        cfgSrc := ConfigManager(srcInstall)
        grp := cfgSrc.CreateWidgetGroup("Teleportes OPie")
        gid := grp["id"]
        cfgSrc.SetGroupScale(gid, 130)
        cfgSrc.SetGroupIcon(gid, srcInstall "\assets\icons\groups\tp.png")
        cfgSrc.SetGroupRadialConfig(gid, Map(
            "radialEnabled", 1,
            "radialTriggerMode", "hold_release",
            "radialRadius", 140,
            "radialItemSize", 58,
            "radialAnchorSize", 56,
            "radialColor", "FACC15"
        ))
        cfgSrc.SetGroupRadialTrigger(gid, "XButton2", ["Alt"])
        cfgSrc.SetRotationWindowPos("grp_anchor_" gid, 410, 290)

        w1 := ConfigManager.CreateStandaloneWidgetMapping("Saffron TP")
        w1["id"] := "w_orig_1"
        w1["widgetIcon"] := srcInstall "\assets\icons\widgets\saf.png"
        w1["action"]["type"] := "macro"
        w1["action"]["triggerMode"] := "step_cycle"
        w1["action"]["circleImage"] := srcInstall "\assets\buttons\teleports\saffron.png"
        w1["action"]["steps"] := [
            Map("kind", "tap", "key", "F1", "modifiers", [], "delayAfterMs", 100,
                "circleImage", srcInstall "\assets\buttons\teleports\saffron_step.png",
                "overrides", [Map("targetMappingId", "w_orig_2", "action", ConfigManager.CreateDefaultAction())])
        ]
        cfgSrc.AddMapping(w1)
        cfgSrc.MoveWidgetToGroup("w_orig_1", gid)
        cfgSrc.SetRotationWindowPos("w_orig_1", 520, 310)

        w2 := ConfigManager.CreateStandaloneWidgetMapping("Cerulean TP")
        w2["id"] := "w_orig_2"
        w2["action"]["key"] := "F2"
        cfgSrc.AddMapping(w2)
        cfgSrc.MoveWidgetToGroup("w_orig_2", gid)
        cfgSrc.SetRotationWindowPos("w_orig_2", 610, 310)

        ; Widget de outro grupo que NAO deve entrar no pacote exportado
        wOther := ConfigManager.CreateStandaloneWidgetMapping("Outro Widget")
        wOther["id"] := "w_other"
        cfgSrc.AddMapping(wOther)

        resExp := cfgSrc.ExportWidgetGroup(gid, exportFile)
        AssertTrue(resExp["ok"], "ExportWidgetGroup succeeds")
        AssertEq(resExp["packageName"], "Teleportes OPie", "Export reports correct packageName")
        AssertEq(resExp["widgets"], 2, "Export includes only the 2 group widgets")
        AssertEq(resExp["positions"], 3, "Export includes 2 widget positions + 1 OPie anchor position")
        AssertTrue(FileExist(exportFile), "Exported package JSON exists on disk")

        ; Verifica caminhos portáteis no JSON exportado
        rawJson := FileRead(exportFile, "UTF-8")
        AssertTrue(InStr(rawJson, "joystickpxg-widget-package-v1") > 0, "Package JSON has format tag")
        AssertTrue(InStr(rawJson, "assets\\buttons\\teleports\\saffron.png") > 0, "circleImage stored as portable relative asset path")
        AssertTrue(InStr(rawJson, "assets\\icons\\widgets\\saf.png") > 0, "widgetIcon stored as portable relative asset path")
        AssertTrue(InStr(rawJson, "assets\\icons\\groups\\tp.png") > 0, "group icon stored as portable relative asset path")
        AssertEq(cfgSrc.ReadExportedWidgetPackageName(exportFile), "Teleportes OPie", "ReadExportedWidgetPackageName reads packageName")

        ; === 2) Importa na instalação destino que JA possui widgets proprios (nao deve apagar nada!) ===
        cfgDst := ConfigManager(dstInstall)
        existingW := ConfigManager.CreateStandaloneWidgetMapping("Meu Widget Antigo")
        existingW["id"] := "w_orig_1" ; Mesmo ID de propósito para testar remapeamento sem colisão!
        cfgDst.AddMapping(existingW)
        cfgDst.SetRotationWindowPos("w_orig_1", 99, 88)

        resImp := cfgDst.ImportWidgetGroup(exportFile, "TPs do Amigo")
        AssertTrue(resImp["ok"], "ImportWidgetGroup succeeds")
        AssertEq(resImp["groupName"], "TPs do Amigo", "Import uses custom group name")
        AssertEq(resImp["widgets"], 2, "Import adds 2 widgets")
        AssertEq(resImp["positions"], 3, "Import restores 3 positions (2 widgets + 1 anchor)")
        AssertEq(cfgDst.GetMappings().Length, 3, "Existing widget preserved + 2 imported = 3 total")

        ; Verifica que o widget antigo com ID w_orig_1 não foi sobrescrito
        kept := cfgDst.FindMappingById("w_orig_1")
        AssertEq(kept["name"], "Meu Widget Antigo", "Existing widget with colliding ID stays intact")
        keptPos := cfgDst.GetRotationWindowPos("w_orig_1")
        AssertEq(keptPos["x"], 99, "Existing widget X position stays intact")

        ; Verifica o grupo importado e suas propriedades OPie
        impGid := resImp["groupId"]
        impGrp := cfgDst.GetWidgetGroup(impGid)
        AssertTrue(impGrp is Map, "Imported group exists in destination profile")
        AssertEq(impGrp["scale"], 130, "Imported group preserves scale=130")
        AssertEq(impGrp["icon"], dstInstall "\assets\icons\groups\tp.png", "Group icon resolved to destination baseDir")
        rCfg := cfgDst.GetGroupRadialConfig(impGid)
        AssertEq(rCfg["radialEnabled"], 1, "OPie radialEnabled preserved")
        AssertEq(rCfg["radialRadius"], 140, "OPie radialRadius preserved")
        AssertEq(rCfg["radialColor"], "FACC15", "OPie radialColor preserved")
        AssertEq(ConfigManager.FormatGroupRadialTrigger(impGrp), "Alt+XButton2", "OPie radial trigger preserved")

        ; Verifica posição do botão âncora OPie remapeada para novo groupId
        ancPos := cfgDst.GetRotationWindowPos("grp_anchor_" impGid)
        AssertTrue(ancPos is Map && ancPos["x"] = 410 && ancPos["y"] = 290, "OPie anchor position remapped to new group ID")

        ; Verifica os 2 widgets importados (novos IDs, assets resolvidos, posições e override interno remapeado!)
        newW1Id := impGrp["widgetIds"][1]
        newW2Id := impGrp["widgetIds"][2]
        AssertTrue(newW1Id != "w_orig_1", "Imported widget 1 got brand-new unique ID")
        AssertTrue(newW2Id != "w_orig_2", "Imported widget 2 got brand-new unique ID")
        impW1 := cfgDst.FindMappingById(newW1Id)
        AssertEq(impW1["widgetIcon"], dstInstall "\assets\icons\widgets\saf.png", "Imported widgetIcon resolved to destination baseDir")
        AssertEq(impW1["action"]["circleImage"], dstInstall "\assets\buttons\teleports\saffron.png", "Imported circleImage resolved to destination baseDir")
        AssertEq(impW1["action"]["steps"][1]["circleImage"], dstInstall "\assets\buttons\teleports\saffron_step.png", "Imported step circleImage resolved to destination baseDir")
        AssertEq(impW1["action"]["steps"][1]["overrides"][1]["targetMappingId"], newW2Id, "Internal step override targetMappingId remapped to new widget 2 ID")

        pos1 := cfgDst.GetRotationWindowPos(newW1Id)
        pos2 := cfgDst.GetRotationWindowPos(newW2Id)
        AssertTrue(pos1 is Map && pos1["x"] = 520 && pos1["y"] = 310, "Imported widget 1 position restored under new ID")
        AssertTrue(pos2 is Map && pos2["x"] = 610 && pos2["y"] = 310, "Imported widget 2 position restored under new ID")

        ; === 3) Importar o mesmo pacote uma segunda vez funciona sem colisão ===
        resImp2 := cfgDst.ImportWidgetGroup(exportFile, "TPs Copia 2")
        AssertTrue(resImp2["ok"], "Second import of same package succeeds")
        AssertTrue(resImp2["groupId"] != impGid, "Second import creates distinct group ID")
        AssertEq(cfgDst.GetMappings().Length, 5, "Second import adds 2 more widgets cleanly (total 5)")

        ; === 4) Arquivo inválido falha graciosamente ===
        badFile := dstInstall "\bad.json"
        FileAppend('{"hello":"world"}', badFile, "UTF-8")
        resBad := cfgDst.ImportWidgetGroup(badFile)
        AssertTrue(!resBad["ok"], "Invalid package JSON rejected gracefully")
    } finally {
        try DirDelete(srcInstall, true)
        try DirDelete(dstInstall, true)
    }
}

WriteBinarySample(filePath, byteValues) {
    SplitPath(filePath, , &parentDir)
    if (parentDir != "" && !DirExist(parentDir))
        DirCreate(parentDir)
    buf := Buffer(byteValues.Length)
    for i, b in byteValues
        NumPut("UChar", b, buf, i - 1)
    f := FileOpen(filePath, "w")
    f.RawWrite(buf, buf.Size)
    f.Close()
}

ReadBinaryHex(filePath) {
    if !FileExist(filePath)
        return ""
    f := FileOpen(filePath, "r")
    sz := f.Length
    buf := Buffer(sz)
    f.RawRead(buf, sz)
    f.Close()
    out := ""
    loop sz
        out .= Format("{:02X}", NumGet(buf, A_Index - 1, "UChar"))
    return out
}

TestBinaryAssetEmbeddingAndRestoration() {
    srcInstall := CreateTempDir("bin_src")
    dstInstall := CreateTempDir("bin_dst")
    extDir := CreateTempDir("bin_ext")
    exportPkg := srcInstall "\with_assets_pacote.json"
    exportProf := srcInstall "\with_assets_profile.json"
    try {
        ; Cria 5 arquivos binarios reais (cabecalho PNG + bytes unicos por arquivo)
        pngGroup := [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x01, 0xAA, 0xBB]
        pngWidIcon := [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x02, 0xCC, 0xDD]
        pngBtn := [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x03, 0xEE, 0xFF]
        pngStep := [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x04, 0x11, 0x22]
        pngExt := [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x05, 0x33, 0x44]

        fGroup := srcInstall "\assets\icons\groups\tp_real.png"
        fWidIcon := srcInstall "\assets\icons\widgets\saf_real.png"
        fBtn := srcInstall "\assets\buttons\teleports\saffron_real.png"
        fStep := srcInstall "\assets\buttons\teleports\step1_real.png"
        fExt := extDir "\fora_do_assets.png"

        WriteBinarySample(fGroup, pngGroup)
        WriteBinarySample(fWidIcon, pngWidIcon)
        WriteBinarySample(fBtn, pngBtn)
        WriteBinarySample(fStep, pngStep)
        WriteBinarySample(fExt, pngExt)

        cfgSrc := ConfigManager(srcInstall)
        grp := cfgSrc.CreateWidgetGroup("Grupo Com Imagens")
        gid := grp["id"]
        cfgSrc.SetGroupIcon(gid, fGroup)

        w1 := ConfigManager.CreateStandaloneWidgetMapping("Botao Foto 1")
        w1["id"] := "w_img_1"
        w1["widgetIcon"] := fWidIcon
        w1["action"]["type"] := "macro"
        w1["action"]["triggerMode"] := "step_cycle"
        w1["action"]["circleImage"] := fBtn
        w1["action"]["steps"] := [
            Map("kind", "tap", "key", "F1", "modifiers", [], "delayAfterMs", 100, "circleImage", fStep)
        ]
        cfgSrc.AddMapping(w1)
        cfgSrc.MoveWidgetToGroup("w_img_1", gid)

        w2 := ConfigManager.CreateStandaloneWidgetMapping("Botao Foto Externa")
        w2["id"] := "w_img_2"
        w2["action"]["key"] := "F2"
        w2["action"]["circleImage"] := fExt
        cfgSrc.AddMapping(w2)
        cfgSrc.MoveWidgetToGroup("w_img_2", gid)

        ; 1) Exporta pacote -> deve embutir TODOS os 5 arquivos reais
        resExp := cfgSrc.ExportWidgetGroup(gid, exportPkg)
        AssertTrue(resExp["ok"], "ExportWidgetGroup with real images succeeds")
        AssertEq(resExp["assets"], 5, "All 5 real image files embedded (4 in assets/ + 1 external)")

        ; 2) Importa em um PC destino COMPLETAMENTE LIMPO (sem pasta assets/!)
        AssertTrue(!DirExist(dstInstall "\assets"), "Destination PC starts with NO assets folder")
        cfgDst := ConfigManager(dstInstall)
        resImp := cfgDst.ImportWidgetGroup(exportPkg, "Grupo Importado")
        AssertTrue(resImp["ok"], "ImportWidgetGroup into clean PC succeeds")
        AssertEq(resImp["assets"], 5, "All 5 real image files restored into destination assets/")

        ; Verifica existência física + igualdade byte-a-byte em disco!
        dstGroup := dstInstall "\assets\icons\groups\tp_real.png"
        dstWidIcon := dstInstall "\assets\icons\widgets\saf_real.png"
        dstBtn := dstInstall "\assets\buttons\teleports\saffron_real.png"
        dstStep := dstInstall "\assets\buttons\teleports\step1_real.png"
        dstExt := dstInstall "\assets\buttons\custom\fora_do_assets.png"

        AssertTrue(FileExist(dstGroup), "Group icon file physically created in destination assets/")
        AssertTrue(FileExist(dstWidIcon), "Widget icon file physically created in destination assets/")
        AssertTrue(FileExist(dstBtn), "Widget circleImage file physically created in destination assets/")
        AssertTrue(FileExist(dstStep), "Macro step circleImage file physically created in destination assets/")
        AssertTrue(FileExist(dstExt), "External image normalized & physically created in destination assets/buttons/custom/")

        AssertEq(ReadBinaryHex(dstGroup), ReadBinaryHex(fGroup), "Group icon restored byte-for-byte identical")
        AssertEq(ReadBinaryHex(dstWidIcon), ReadBinaryHex(fWidIcon), "Widget icon restored byte-for-byte identical")
        AssertEq(ReadBinaryHex(dstBtn), ReadBinaryHex(fBtn), "Button photo restored byte-for-byte identical")
        AssertEq(ReadBinaryHex(dstStep), ReadBinaryHex(fStep), "Step photo restored byte-for-byte identical")
        AssertEq(ReadBinaryHex(dstExt), ReadBinaryHex(fExt), "External photo restored byte-for-byte identical")

        ; Verifica caminhos apontando para os arquivos restaurados no destino
        impGrp := cfgDst.GetWidgetGroup(resImp["groupId"])
        impW1 := cfgDst.FindMappingById(impGrp["widgetIds"][1])
        impW2 := cfgDst.FindMappingById(impGrp["widgetIds"][2])
        AssertEq(impGrp["icon"], dstGroup, "Imported group icon path points to restored file")
        AssertEq(impW1["widgetIcon"], dstWidIcon, "Imported widgetIcon path points to restored file")
        AssertEq(impW1["action"]["circleImage"], dstBtn, "Imported circleImage path points to restored file")
        AssertEq(impW1["action"]["steps"][1]["circleImage"], dstStep, "Imported step circleImage path points to restored file")
        AssertEq(impW2["action"]["circleImage"], dstExt, "Imported external image path points to restored assets/buttons/custom/ file")

        ; 3) Segurança: rejeita path traversal em embeddedAssets
        malMap := Map("..\evil_escape.png", "iVBORw0K", "assets\..\..\evil2.png", "iVBORw0K")
        AssertEq(cfgDst._RestoreEmbeddedAssets(malMap), 0, "Blocks path traversal keys in embeddedAssets")
        AssertTrue(!FileExist(dstInstall "\evil_escape.png"), "No file written outside assets/")

        ; 4) ExportProfile / ImportProfile também embutem e restauram os 5 assets
        dstInstall2 := CreateTempDir("bin_prof_dst")
        try {
            resPE := cfgSrc.ExportProfile(exportProf)
            AssertTrue(resPE["ok"], "ExportProfile with real images succeeds")
            AssertEq(resPE["assets"], 5, "ExportProfile embeds all 5 real image files")

            cfgDst2 := ConfigManager(dstInstall2)
            resPI := cfgDst2.ImportProfile(exportProf, "completo", true)
            AssertTrue(resPI["ok"], "ImportProfile into clean PC succeeds")
            AssertEq(resPI["assets"], 5, "ImportProfile restores all 5 real image files")
            AssertEq(ReadBinaryHex(dstInstall2 "\assets\buttons\teleports\saffron_real.png"), ReadBinaryHex(fBtn), "ImportProfile restored image byte-for-byte")
            ; Garante que embeddedAssets não poluiu o arquivo local profiles\completo.json
            savedProfTxt := FileRead(dstInstall2 "\profiles\completo.json", "UTF-8")
            AssertTrue(!InStr(savedProfTxt, "embeddedAssets"), "Local profile JSON stays lean without embeddedAssets blob")
        } finally {
            try DirDelete(dstInstall2, true)
        }
    } finally {
        try DirDelete(srcInstall, true)
        try DirDelete(dstInstall, true)
        try DirDelete(extDir, true)
    }
}

TestExportAndImportWidgetPackageBetweenInstallations()
TestBinaryAssetEmbeddingAndRestoration()

FileAppend("`nTotal: " gPassed " passed, " gFailed " failed`n", "*")
ExitApp(gFailed > 0 ? 1 : 0)
