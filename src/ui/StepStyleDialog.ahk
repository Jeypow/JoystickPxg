#Requires AutoHotkey v2.0

/**
 * Modal de estilização individual de um círculo/passo da Rotação.
 *
 * Permite personalizar:
 *  - Texto exibido dentro do círculo (vazio = rótulo automático da tecla)
 *  - Cor do círculo (paleta rápida + seletor nativo do Windows)
 *  - Cor quando ativo (automática mais vibrante ou personalizada)
 *  - Cor do texto (contraste automático ou personalizada)
 */
class StepStyleDialog {
    static PRESETS := [
        { name: "Padrão",   hex: "" },
        { name: "Vermelho", hex: "EF4444" },
        { name: "Laranja",  hex: "F97316" },
        { name: "Amarelo",  hex: "FACC15" },
        { name: "Verde",    hex: "22C55E" },
        { name: "Ciano",    hex: "06B6D4" },
        { name: "Azul",     hex: "3B82F6" },
        { name: "Roxo",     hex: "A855F7" },
        { name: "Rosa",     hex: "EC4899" },
        { name: "Branco",   hex: "F8FAFC" }
    ]

    static _customColorsBuf := Buffer(64, 0)

    parentHwnd := 0
    stepIndex := 1
    onSaveCallback := ""

    gui := ""
    edtText := ""
    picCirclePreview := ""
    lblCircleColor := ""
    picActivePreview := ""
    lblActiveColor := ""
    picTextPreview := ""
    lblTextColor := ""
    edtImage := ""
    ddlImageFit := ""
    edtCooldown := ""
    ddlCooldownUnit := ""
    ddlShape := ""

    circleColor := ""
    activeColor := ""
    textColor := ""
    imagePath := ""
    imageFit := "cover"
    cooldownSec := 0
    shape := ""

    __New(parentHwnd, stepIndex, stepData, onSaveCallback) {
        this.parentHwnd := parentHwnd
        this.stepIndex := stepIndex
        this.onSaveCallback := onSaveCallback

        initText := (stepData is Map) ? stepData.Get("circleText", "") : ""
        this.circleColor := StepStyleDialog.NormalizeHex((stepData is Map) ? stepData.Get("circleColor", "") : "")
        this.activeColor := StepStyleDialog.NormalizeHex((stepData is Map) ? stepData.Get("circleActiveColor", "") : "")
        this.textColor := StepStyleDialog.NormalizeHex((stepData is Map) ? stepData.Get("circleTextColor", "") : "")
        this.imagePath := (stepData is Map) ? Trim(stepData.Get("circleImage", "")) : ""
        fit := (stepData is Map) ? StrLower(Trim(stepData.Get("circleImageFit", "cover"))) : "cover"
        this.imageFit := (fit = "contain") ? "contain" : "cover"
        this.cooldownSec := (stepData is Map) ? Max(0, Integer(stepData.Get("cooldownSec", 0))) : 0
        this.shape := (stepData is Map) ? ConfigManager.NormalizeShape(stepData.Get("circleShape", ""), true) : ""

        this._BuildGui(initText)
        this._RefreshPreviews()
    }

    Show() {
        this.gui.Show("w460 h540")
    }

    GetSelectedShape() {
        if (!this.ddlShape || this.ddlShape.Value <= 1)
            return ""
        idx := this.ddlShape.Value - 1
        if (idx >= 1 && idx <= ConfigManager.SHAPE_CODES.Length)
            return ConfigManager.SHAPE_CODES[idx]
        return ""
    }

    Close() {
        if (this.gui) {
            try this.gui.Destroy()
            this.gui := ""
        }
    }

    _BuildGui(initText) {
        opts := "+ToolWindow +AlwaysOnTop"
        if (this.parentHwnd)
            opts .= " +Owner" this.parentHwnd
        g := Gui(opts, "Estilo do Widget / Item #" this.stepIndex)
        ThemeHelper.ApplyDarkWindow(g)
        g.OnEvent("Close", (*) => this.Close())
        g.OnEvent("Escape", (*) => this.Close())

        ; Texto dentro do símbolo
        g.AddText("x14 y14 w155", "Texto dentro do símbolo:")
        this.edtText := g.AddEdit("x172 y11 w274", initText)
        g.AddText("x172 y38 w274 c64748B", "Deixe vazio para mostrar a tecla automaticamente.")

        ; Paleta rápida de cores para o círculo
        g.AddGroupBox("x14 y62 w432 h76", "Paleta Rápida (Cor do Círculo)")
        px := 26
        for i, p in StepStyleDialog.PRESETS {
            swatchHex := (p.hex != "") ? p.hex : "334155"
            lbl := g.AddText("x" px " y86 w34 h24 Border Center +0x200 Background" swatchHex, (p.hex = "") ? "—" : "")
            if (p.hex = "")
                lbl.SetFont("s9 Bold cF8FAFC", "Segoe UI")
            capturedHex := p.hex
            lbl.OnEvent("Click", ((h, *) => this._ApplyPresetColor(h)).Bind(capturedHex))

            cap := g.AddText("x" (px - 3) " y112 w40 Center c475569", SubStr(p.name, 1, 5))
            cap.SetFont("s7", "Segoe UI")
            px += 41
        }
        g.SetFont("s9", "Segoe UI")

        ; Cores detalhadas
        g.AddGroupBox("x14 y146 w432 h166", "Cores Personalizadas (50% opacidade nos círculos)")

        ; 1) Cor do círculo (inativo)
        g.AddText("x26 y176 w120", "Cor do círculo:")
        this.picCirclePreview := g.AddText("x150 y173 w28 h22 Border Background334155", "")
        this.lblCircleColor := g.AddText("x186 y176 w88 c334155", "Padrão")
        btnPickCircle := g.AddButton("x278 y172 w94 h25", "Escolher Cor...")
        btnPickCircle.OnEvent("Click", (*) => this._PickColor("circle"))
        btnClearCircle := g.AddButton("x376 y172 w58 h25", "Padrão")
        btnClearCircle.OnEvent("Click", (*) => this._SetColor("circle", ""))

        ; 2) Cor quando ativo
        g.AddText("x26 y222 w120", "Cor quando ativo:")
        this.picActivePreview := g.AddText("x150 y219 w28 h22 Border Background22C55E", "")
        this.lblActiveColor := g.AddText("x186 y222 w88 c334155", "Automática")
        btnPickActive := g.AddButton("x278 y218 w94 h25", "Escolher Cor...")
        btnPickActive.OnEvent("Click", (*) => this._PickColor("active"))
        btnClearActive := g.AddButton("x376 y218 w58 h25", "Auto")
        btnClearActive.OnEvent("Click", (*) => this._SetColor("active", ""))

        ; 3) Cor do texto
        g.AddText("x26 y268 w120", "Cor do texto:")
        this.picTextPreview := g.AddText("x150 y265 w28 h22 Border BackgroundF8FAFC", "")
        this.lblTextColor := g.AddText("x186 y268 w88 c334155", "Automática")
        btnPickText := g.AddButton("x278 y264 w94 h25", "Escolher Cor...")
        btnPickText.OnEvent("Click", (*) => this._PickColor("text"))
        btnClearText := g.AddButton("x376 y264 w58 h25", "Auto")
        btnClearText.OnEvent("Click", (*) => this._SetColor("text", ""))

        ; Foto / Imagem dentro do círculo
        g.AddGroupBox("x14 y318 w432 h92", "Foto / Imagem dentro do Círculo")
        this.edtImage := g.AddEdit("x26 y342 w230 ReadOnly", "")
        btnPickImg := g.AddButton("x262 y341 w104 h25", "Escolher Foto...")
        btnPickImg.OnEvent("Click", (*) => this._PickImage())
        btnClearImg := g.AddButton("x372 y341 w62 h25", "Remover")
        btnClearImg.OnEvent("Click", (*) => this._ClearImage())

        g.AddText("x26 y378 w92", "Ajuste da foto:")
        this.ddlImageFit := g.AddDropDownList("x120 y374 w192 Choose1", [
            "Preencher círculo (Cover)",
            "Ajustar dentro (Contain)"
        ])
        this.ddlImageFit.Choose(this.imageFit = "contain" ? 2 : 1)
        g.AddText("x320 y378 w116 c64748B", "Vazio = foto limpa")

        ; Cooldown individual do item
        g.AddText("x14 y424 w122", "Cooldown do item:")
        cdVal := this.cooldownSec
        cdUnit := 1
        if (cdVal >= 60 && Mod(cdVal, 60) = 0) {
            cdVal := cdVal // 60
            cdUnit := 2
        }
        this.edtCooldown := g.AddEdit("x140 y421 w60 Number", String(cdVal))
        this.ddlCooldownUnit := g.AddDropDownList("x204 y420 w64 Choose" cdUnit, ["seg", "min"])
        g.AddText("x276 y424 w170 c64748B", "(0 = sem recarga)")

        ; Forma geométrica individual (opcional; vazio = herda do Widget)
        g.AddText("x14 y458 w122", "Forma geométrica:")
        shapeOpts := ["Padrão do Widget"]
        selShapeIdx := 1
        for i, lbl in ConfigManager.SHAPE_LABELS {
            shapeOpts.Push(lbl)
            if (ConfigManager.SHAPE_CODES[i] = this.shape)
                selShapeIdx := i + 1
        }
        this.ddlShape := g.AddDropDownList("x140 y454 w190 Choose" selShapeIdx, shapeOpts)

        ; Botões inferiores
        btnReset := g.AddButton("x14 y496 w125 h30", "Restaurar Padrão")
        btnReset.OnEvent("Click", (*) => this._OnResetDefaults())

        btnSave := g.AddButton("x242 y496 w110 h30 Default", "Salvar Estilo")
        btnSave.OnEvent("Click", (*) => this._OnSave())

        btnCancel := g.AddButton("x358 y496 w88 h30", "Cancelar")
        btnCancel.OnEvent("Click", (*) => this.Close())

        this.gui := g
    }

    _PickImage() {
        startDir := ""
        if (this.imagePath != "" && FileExist(this.imagePath)) {
            SplitPath(this.imagePath, , &dir)
            startDir := dir
        } else if DirExist(A_ScriptDir "\assets\buttons") {
            startDir := A_ScriptDir "\assets\buttons"
        } else if DirExist(A_ScriptDir "\assets") {
            startDir := A_ScriptDir "\assets"
        }
        picked := FileSelect(1, startDir, "Escolher Foto para o Botão", "Imagens (*.png; *.jpg; *.jpeg; *.bmp; *.gif; *.tif; *.tiff)")
        if (picked != "") {
            this.imagePath := picked
            this._RefreshPreviews()
        }
    }

    _ClearImage() {
        this.imagePath := ""
        this._RefreshPreviews()
    }

    _ApplyPresetColor(hex) {
        this.circleColor := StepStyleDialog.NormalizeHex(hex)
        this._RefreshPreviews()
    }

    _SetColor(which, hex) {
        norm := StepStyleDialog.NormalizeHex(hex)
        switch which {
            case "circle": this.circleColor := norm
            case "active": this.activeColor := norm
            case "text":   this.textColor := norm
        }
        this._RefreshPreviews()
    }

    _PickColor(which) {
        curHex := ""
        switch which {
            case "circle": curHex := (this.circleColor != "") ? this.circleColor : "334155"
            case "active": curHex := (this.activeColor != "") ? this.activeColor : ((this.circleColor != "") ? this.circleColor : "22C55E")
            case "text":   curHex := (this.textColor != "") ? this.textColor : "FFFFFF"
        }
        chosen := StepStyleDialog.ShowColorPicker(this.gui.Hwnd, curHex)
        if (chosen != "")
            this._SetColor(which, chosen)
    }

    _OnResetDefaults() {
        this.edtText.Value := ""
        this.circleColor := ""
        this.activeColor := ""
        this.textColor := ""
        this.imagePath := ""
        this.imageFit := "cover"
        this.cooldownSec := 0
        this.shape := ""
        if (this.ddlImageFit)
            this.ddlImageFit.Choose(1)
        if (this.edtCooldown)
            this.edtCooldown.Value := "0"
        if (this.ddlCooldownUnit)
            this.ddlCooldownUnit.Choose(1)
        if (this.ddlShape)
            this.ddlShape.Choose(1)
        this._RefreshPreviews()
    }

    _RefreshPreviews() {
        if (!this.gui)
            return

        cHex := (this.circleColor != "") ? this.circleColor : "334155"
        this.picCirclePreview.Opt("Background" cHex)
        this.picCirclePreview.Redraw()
        this.lblCircleColor.Text := (this.circleColor != "") ? ("#" this.circleColor) : "Padrão"

        aHex := (this.activeColor != "") ? this.activeColor : ((this.circleColor != "") ? this.circleColor : "22C55E")
        this.picActivePreview.Opt("Background" aHex)
        this.picActivePreview.Redraw()
        this.lblActiveColor.Text := (this.activeColor != "") ? ("#" this.activeColor) : "Automática"

        tHex := (this.textColor != "") ? this.textColor : "F1F5F9"
        this.picTextPreview.Opt("Background" tHex)
        this.picTextPreview.Redraw()
        this.lblTextColor.Text := (this.textColor != "") ? ("#" this.textColor) : "Automática"

        if (this.edtImage) {
            if (this.imagePath != "") {
                SplitPath(this.imagePath, &fileName)
                this.edtImage.Value := fileName
            } else {
                this.edtImage.Value := "(Nenhuma foto)"
            }
        }
        if (this.ddlImageFit)
            this.ddlImageFit.Enabled := (this.imagePath != "")
    }

    _OnSave() {
        rawCd := (this.edtCooldown && this.edtCooldown.Value != "") ? Max(0, Integer(this.edtCooldown.Value)) : 0
        cdSec := (this.ddlCooldownUnit && this.ddlCooldownUnit.Value = 2) ? (rawCd * 60) : rawCd
        result := Map(
            "circleText", Trim(this.edtText.Value),
            "circleColor", this.circleColor,
            "circleActiveColor", this.activeColor,
            "circleTextColor", this.textColor,
            "circleImage", this.imagePath,
            "circleImageFit", (this.ddlImageFit && this.ddlImageFit.Value = 2) ? "contain" : "cover",
            "cooldownSec", cdSec,
            "circleShape", this.GetSelectedShape()
        )
        cb := this.onSaveCallback
        this.Close()
        if (cb)
            cb.Call(result)
    }

    static NormalizeHex(val) {
        s := StrUpper(Trim(String(val)))
        if (SubStr(s, 1, 1) = "#")
            s := SubStr(s, 2)
        if RegExMatch(s, "^[0-9A-F]{6}$")
            return s
        return ""
    }

    /**
     * Abre o diálogo nativo de cores do Windows (comdlg32\ChooseColorW).
     * Retorna "RRGGBB" ou "" se o usuário cancelar.
     */
    static ShowColorPicker(ownerHwnd := 0, initialHex := "334155") {
        hex := StepStyleDialog.NormalizeHex(initialHex)
        if (hex = "")
            hex := "334155"

        r := Integer("0x" SubStr(hex, 1, 2))
        g := Integer("0x" SubStr(hex, 3, 2))
        b := Integer("0x" SubStr(hex, 5, 2))
        bgr := r | (g << 8) | (b << 16)

        is64 := (A_PtrSize = 8)
        cc := Buffer(is64 ? 72 : 36, 0)
        NumPut("UInt", cc.Size, cc, 0)
        NumPut("Ptr", ownerHwnd, cc, is64 ? 8 : 4)
        NumPut("UInt", bgr, cc, is64 ? 24 : 12)
        NumPut("Ptr", StepStyleDialog._customColorsBuf.Ptr, cc, is64 ? 32 : 16)
        NumPut("UInt", 0x3, cc, is64 ? 40 : 20) ; CC_RGBINIT | CC_FULLOPEN

        if !DllCall("comdlg32\ChooseColorW", "Ptr", cc, "Int")
            return ""

        outBgr := NumGet(cc, is64 ? 24 : 12, "UInt")
        outR := outBgr & 0xFF
        outG := (outBgr >> 8) & 0xFF
        outB := (outBgr >> 16) & 0xFF
        return Format("{:02X}{:02X}{:02X}", outR, outG, outB)
    }
}
