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
    dir := A_Temp "\JoystickPxg_ImgTest_" A_TickCount "_" Random(1000, 9999)
    DirCreate(dir)
    return dir
}

; Cria um arquivo BMP 32bpp valido (w x h) sem depender de bibliotecas externas
CreateSampleBmp(path, w := 4, h := 2) {
    pixelBytes := w * h * 4
    fileSize := 54 + pixelBytes
    buf := Buffer(fileSize, 0)
    ; BITMAPFILEHEADER (14 bytes)
    NumPut("UChar", 0x42, "UChar", 0x4D, buf, 0) ; 'BM'
    NumPut("UInt", fileSize, buf, 2)
    NumPut("UInt", 54, buf, 10) ; bfOffBits
    ; BITMAPINFOHEADER (40 bytes)
    NumPut("UInt", 40, buf, 14) ; biSize
    NumPut("Int", w, buf, 18)
    NumPut("Int", h, buf, 22)
    NumPut("UShort", 1, buf, 26)  ; biPlanes
    NumPut("UShort", 32, buf, 28) ; biBitCount
    NumPut("UInt", 0, buf, 30)    ; BI_RGB
    NumPut("UInt", pixelBytes, buf, 34)
    ; Pixels BGRA (vermelho opaco)
    offset := 54
    loop (w * h) {
        NumPut("UChar", 0x20, "UChar", 0x40, "UChar", 0xEF, "UChar", 0xFF, buf, offset)
        offset += 4
    }
    f := FileOpen(path, "w")
    f.RawWrite(buf)
    f.Close()
    return path
}

TestImageFitMathAndLabelRules() {
    tmp := CreateTempDir()
    try {
        imgPath := CreateSampleBmp(tmp "\poke1.bmp", 8, 4) ; 2:1 retangular

        ; Cover para imagem 2:1 em circulo 50x50 em (10,10): altura=50, largura=100, centralizada em x=-15
        rCov := RotationWindow.ComputeImageDrawRect(10, 10, 50, 8, 4, "cover")
        AssertEq(Round(rCov.h), 50, "Cover fits shorter side to circle diameter")
        AssertEq(Round(rCov.w), 100, "Cover scales wider side proportionally")
        AssertEq(Round(rCov.x), -15, "Cover centers image horizontally")

        ; Contain para imagem 2:1 em circulo 50x50: cabe inteira dentro (largura<=50, altura=w/2)
        rCon := RotationWindow.ComputeImageDrawRect(10, 10, 50, 8, 4, "contain")
        AssertTrue(rCon.w <= 50 && rCon.h <= 50, "Contain fits entire image within circle bounds")
        AssertEq(Round(rCon.w / rCon.h), 2, "Contain preserves aspect ratio")

        cfg := ConfigManager(tmp)
        m := cfg.AddMapping(Map(
            "name", "Time Fotos",
            "backend", "XInput", "deviceId", "XINPUT_0", "inputId", "A",
            "enabled", 1,
            "action", Map(
                "type", "macro",
                "triggerMode", "step_cycle",
                "syncRotation", 1,
                "rotationCircleSize", 52,
                "rotationOrientation", "vertical",
                "steps", [
                    ; Passo 1: foto valida sem texto customizado -> nao deve desenhar texto automatico
                    Map("kind", "tap", "key", "F1", "modifiers", [], "holdMs", 15, "delayAfterMs", 0,
                        "circleText", "", "circleImage", imgPath, "circleImageFit", "cover"),
                    ; Passo 2: foto valida COM texto customizado -> deve exibir o texto customizado
                    Map("kind", "tap", "key", "F2", "modifiers", [], "holdMs", 15, "delayAfterMs", 0,
                        "circleText", "Char", "circleImage", imgPath, "circleImageFit", "contain"),
                    ; Passo 3: foto inexistente -> fallback limpo mostrando texto automatico da tecla
                    Map("kind", "tap", "key", "F3", "modifiers", [], "holdMs", 15, "delayAfterMs", 0,
                        "circleText", "", "circleImage", tmp "\nao_existe.png", "circleImageFit", "cover")
                ]
            )
        ))

        ; Recarrega do disco para confirmar persistencia de circleImage e circleImageFit
        cfg2 := ConfigManager(tmp)
        reloaded := cfg2.FindMappingById(m["id"])
        AssertEq(reloaded["action"]["steps"][1]["circleImage"], imgPath, "circleImage persisted in profile JSON")
        AssertEq(reloaded["action"]["steps"][2]["circleImageFit"], "contain", "circleImageFit persisted in profile JSON")

        rw := RotationWindow(cfg2, m["id"])
        rw.Show()
        AssertTrue(rw._lastRenderOk, "UpdateLayeredWindow renders circles with photos cleanly")

        ; Verifica regras de exibicao de texto quando ha foto
        AssertEq(rw.ShouldDrawSlotText(1, true), false, "Hides automatic key text when circle has photo and no custom text")
        AssertEq(rw.ShouldDrawSlotText(2, true), true, "Shows custom text over photo when user typed circleText")
        AssertEq(rw.ShouldDrawSlotText(3, false), true, "Falls back to automatic key text when photo file is missing")

        ; Verifica que o cache em memoria NAO trava o arquivo no disco (deve permitir deletar mesmo com janela aberta!)
        FileDelete(imgPath)
        AssertEq(FileExist(imgPath), "", "Image cache does not lock source image file on disk")

        ; Ativa circulo 1 (90% opacidade +5px) e re-renderiza do cache em memoria sem erro
        rw.ActivateSlot(1)
        AssertTrue(rw._lastRenderOk, "Active photo circle renders from memory cache cleanly")

        rw.Close()
    } finally {
        try DirDelete(tmp, true)
    }
}

TestStepStyleDialogAndActionEditorImageFields() {
    tmp := CreateTempDir()
    try {
        imgPath := CreateSampleBmp(tmp "\icon.bmp", 4, 4)
        cfg := ConfigManager(tmp)
        step := Map(
            "kind", "tap", "key", "F1", "modifiers", [], "holdMs", 15, "delayAfterMs", 0,
            "circleText", "",
            "circleColor", "EF4444",
            "circleActiveColor", "",
            "circleTextColor", "",
            "circleImage", imgPath,
            "circleImageFit", "contain"
        )
        m := cfg.AddMapping(Map(
            "name", "Macro Foto",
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

        dlg := StepStyleDialog(0, 1, step, "")
        try {
            AssertEq(dlg.imagePath, imgPath, "StepStyleDialog loads circleImage")
            AssertEq(dlg.ddlImageFit.Value, 2, "StepStyleDialog selects contain (2)")

            dlg._OnResetDefaults()
            AssertEq(dlg.imagePath, "", "Reset clears imagePath")
            AssertEq(dlg.ddlImageFit.Value, 1, "Reset restores default fit cover (1)")
        } finally {
            dlg.Close()
        }

        ed := ActionEditor(0, m, "", cfg)
        try {
            col4 := ed.lvSteps.GetText(1, 4)
            AssertTrue(InStr(col4, "Foto") > 0, "ActionEditor step list indicates step has photo")
        } finally {
            ed.Close()
        }
    } finally {
        try DirDelete(tmp, true)
    }
}

TestImageFitMathAndLabelRules()
TestStepStyleDialogAndActionEditorImageFields()

FileAppend("`nTotal: " gPassed " passed, " gFailed " failed`n", "*")
ExitApp(gFailed > 0 ? 1 : 0)
