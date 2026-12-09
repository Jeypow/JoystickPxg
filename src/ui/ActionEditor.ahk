#Requires AutoHotkey v2.0

/**
 * Editor de Ações para cada botão mapeado.
 *
 * Suporta:
 *  1) Tecla Simples (Segurar / Toque / Alternar / Turbo)
 *  2) Combinação de Teclas (Ctrl/Shift/Alt/Win + Tecla)
 *  3) Ações de Mouse (Cliques, Duplo Clique, Scroll, Turbo)
 *  4) Macro / Sequência Temporizada (lista de passos com tempos em ms)
 */
class ActionEditor {
    static COMMON_KEYS := [
        "", "Space", "Enter", "Escape", "Tab", "Backspace", "Delete",
        "Up", "Down", "Left", "Right",
        "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12",
        "1", "2", "3", "4", "5", "6", "7", "8", "9", "0",
        "w", "a", "s", "d", "q", "e", "r", "f", "z", "x", "c", "v",
        "LShift", "LCtrl", "LAlt", "Numpad0", "Numpad1", "Numpad2", "Numpad3"
    ]

    static MOUSE_CODES := ["LButton", "RButton", "MButton", "XButton1", "XButton2", "WheelUp", "WheelDown"]
    static MOUSE_LABELS := [
        "Clique Esquerdo (LButton)",
        "Clique Direito (RButton)",
        "Botão do Meio (MButton)",
        "Mouse Voltar (XButton1)",
        "Mouse Avançar (XButton2)",
        "Scroll Cima (WheelUp)",
        "Scroll Baixo (WheelDown)"
    ]

    parentHwnd := 0
    mapping := ""
    onSaveCallback := ""
    config := ""
    isOverrideMode := false
    gui := ""
    activeHook := ""
    _overridesDlg := ""
    _styleDlg := ""

    ; Campos gerais
    edtName := ""
    chkEnabled := ""
    tab := ""
    edtCooldown := ""
    ddlCooldownUnit := ""

    ; Aba 1: Tecla Simples
    edtKey := ""
    ddlKeyCommon := ""
    btnCaptureKey := ""
    ddlKeyMode := ""
    edtKeyTurbo := ""

    ; Aba 2: Combinação
    chkModCtrl := ""
    chkModShift := ""
    chkModAlt := ""
    chkModWin := ""
    edtComboKey := ""
    btnCaptureCombo := ""
    ddlComboMode := ""
    edtComboTurbo := ""

    ; Aba 3: Mouse
    ddlMouseBtn := ""
    ddlMouseMode := ""
    edtMouseTurbo := ""

    ; Aba 4: Macro / Sequência
    lvSteps := ""
    macroSteps := []
    ddlStepKind := ""
    chkStepCtrl := ""
    chkStepShift := ""
    chkStepAlt := ""
    edtStepKey := ""
    btnCaptureStep := ""
    ddlStepMouse := ""
    edtStepMs := ""
    lblStepMs := ""
    ddlMacroMode := ""
    chkMacroRotation := ""
    btnStepStyle := ""
    btnStepOverrides := ""
    grpWidget := ""
    lblShape := ""
    ddlWidgetShape := ""
    lblRotOrient := ""
    ddlRotationOrientation := ""
    lblCircleSize := ""
    sldCircleSize := ""
    lblCircleSizeVal := ""
    btnWidgetStyle := ""
    singleWidgetStyle := Map()

    __New(parentHwnd, mapping, onSaveCallback, config := "", isOverrideMode := false) {
        this.parentHwnd := parentHwnd
        this.mapping := ConfigManager.DeepClone(mapping)
        if !this.mapping.Has("action")
            this.mapping["action"] := ConfigManager.CreateDefaultAction()
        this.onSaveCallback := onSaveCallback
        this.config := config
        this.isOverrideMode := !!isOverrideMode
        this._BuildGui()
        this._PopulateFromMapping()
    }

    Show() {
        this.gui.Show("w580 h558")
    }

    Close() {
        if (this._styleDlg) {
            try this._styleDlg.Close()
            this._styleDlg := ""
        }
        if (this._overridesDlg) {
            try this._overridesDlg.Close()
            this._overridesDlg := ""
        }
        if (this.activeHook) {
            try this.activeHook.Stop()
            this.activeHook := ""
        }
        if (this.gui) {
            this.gui.Destroy()
            this.gui := ""
        }
    }

    _BuildGui() {
        opts := "+ToolWindow"
        if (this.parentHwnd)
            opts .= " +Owner" this.parentHwnd
        title := this.isOverrideMode
            ? ("Ação Alternativa — " this.mapping.Get("name", "Botão"))
            : "Configurar Ação do Botão"
        g := Gui(opts, title)
        g.SetFont("s9", "Segoe UI")
        g.BackColor := "FFFFFF"
        g.OnEvent("Close", (*) => this.Close())
        g.OnEvent("Escape", (*) => this.Close())

        ; Cabeçalho do botão
        g.AddText("x16 y14 w95", "Nome do botão:")
        nameOpts := this.isOverrideMode ? "x114 y11 w335 ReadOnly" : "x114 y11 w335"
        this.edtName := g.AddEdit(nameOpts, this.mapping.Get("name", ""))
        this.chkEnabled := g.AddCheckBox("x462 y14 w100 Checked", "Ativado")
        if (this.isOverrideMode)
            this.chkEnabled.Visible := false

        sigText := Format("Sinal: {}  |  {}  |  {}",
            this.mapping.Get("deviceName", ""),
            this.mapping.Get("backend", ""),
            this.mapping.Get("inputId", ""))
        g.AddText("x16 y40 w548 h20 c555555", sigText)

        ; Abas de tipo de ação
        this.tab := g.AddTab3("x14 y66 w552 h348", ["Tecla Simples", "Combinação", "Mouse", "Macro / Sequência"])
        this.tab.OnEvent("Change", (*) => this._UpdateModeStates())

        ; =====================================================================
        ; ABA 1: TECLA SIMPLES
        ; =====================================================================
        this.tab.UseTab(1)
        g.AddText("x30 y106 w518", "Mapeie este botão do controle para simular uma tecla do teclado (como no JoyToKey).")

        g.AddText("x30 y140 w120", "Tecla do teclado:")
        this.edtKey := g.AddEdit("x155 y137 w160", "")
        this.btnCaptureKey := g.AddButton("x324 y136 w140 h26", "Capturar Tecla")
        this.btnCaptureKey.OnEvent("Click", (*) => this._CaptureSingleKey(this.edtKey, this.btnCaptureKey))

        g.AddText("x30 y176 w120", "Atalho rápido:")
        this.ddlKeyCommon := g.AddDropDownList("x155 y173 w160", ActionEditor.COMMON_KEYS)
        this.ddlKeyCommon.OnEvent("Change", (*) => this._ApplyCommonKey())

        g.AddText("x30 y220 w120", "Modo de disparo:")
        this.ddlKeyMode := g.AddDropDownList("x155 y217 w230 Choose1", [
            "Segurar enquanto pressionado (Hold)",
            "Clique único ao apertar (Tap)",
            "Alternar Segurar/Soltar (Toggle)",
            "Turbo / Repetir enquanto segura"
        ])
        this.ddlKeyMode.OnEvent("Change", (*) => this._UpdateModeStates())

        g.AddText("x30 y258 w120", "Intervalo Turbo (ms):")
        this.edtKeyTurbo := g.AddEdit("x155 y255 w90 Number", "120")
        g.AddText("x252 y258 w280 c666666", "(usado somente no modo Turbo)")

        ; =====================================================================
        ; ABA 2: COMBINAÇÃO DE TECLAS
        ; =====================================================================
        this.tab.UseTab(2)
        g.AddText("x30 y106 w518", "Dispare atalhos com modificadores (ex: Ctrl+1, Shift+F2, Alt+Q, Ctrl+Shift+A).")

        g.AddText("x30 y142 w120", "Modificadores:")
        this.chkModCtrl := g.AddCheckBox("x155 y142 w65", "Ctrl")
        this.chkModShift := g.AddCheckBox("x228 y142 w70", "Shift")
        this.chkModAlt := g.AddCheckBox("x305 y142 w60", "Alt")
        this.chkModWin := g.AddCheckBox("x372 y142 w65", "Win")

        g.AddText("x30 y178 w120", "Tecla principal:")
        this.edtComboKey := g.AddEdit("x155 y175 w160", "")
        this.btnCaptureCombo := g.AddButton("x324 y174 w165 h26", "Capturar Combinação")
        this.btnCaptureCombo.OnEvent("Click", (*) => this._CaptureCombo())

        g.AddText("x30 y222 w120", "Modo de disparo:")
        this.ddlComboMode := g.AddDropDownList("x155 y219 w230 Choose1", [
            "Toque único (Tap)",
            "Segurar enquanto pressionado (Hold)",
            "Alternar Segurar/Soltar (Toggle)",
            "Turbo / Repetir enquanto segura"
        ])
        this.ddlComboMode.OnEvent("Change", (*) => this._UpdateModeStates())

        g.AddText("x30 y260 w120", "Intervalo Turbo (ms):")
        this.edtComboTurbo := g.AddEdit("x155 y257 w90 Number", "120")

        ; =====================================================================
        ; ABA 3: MOUSE
        ; =====================================================================
        this.tab.UseTab(3)
        g.AddText("x30 y106 w518", "Simule cliques, duplo clique ou rolagem do mouse com o botão do controle.")

        g.AddText("x30 y144 w120", "Botão do mouse:")
        this.ddlMouseBtn := g.AddDropDownList("x155 y141 w240 Choose1", ActionEditor.MOUSE_LABELS)

        g.AddText("x30 y184 w120", "Modo de disparo:")
        this.ddlMouseMode := g.AddDropDownList("x155 y181 w240 Choose1", [
            "Segurar enquanto pressionado (Hold)",
            "Clique simples (Tap)",
            "Duplo clique (Double)",
            "Alternar Segurar/Soltar (Toggle)",
            "Auto-Click / Turbo enquanto segura"
        ])
        this.ddlMouseMode.OnEvent("Change", (*) => this._UpdateModeStates())

        g.AddText("x30 y224 w120", "Intervalo Turbo (ms):")
        this.edtMouseTurbo := g.AddEdit("x155 y221 w90 Number", "100")

        ; =====================================================================
        ; ABA 4: MACRO / SEQUÊNCIA TEMPORIZADA
        ; =====================================================================
        this.tab.UseTab(4)
        this.lvSteps := g.AddListView("x28 y96 w522 h122 Grid -Multi NoSortHdr", ["#", "Ação", "Tecla / Botão", "Tempo / Info"])
        this.lvSteps.ModifyCol(1, 35)
        this.lvSteps.ModifyCol(2, 115)
        this.lvSteps.ModifyCol(3, 180)
        this.lvSteps.ModifyCol(4, 175)
        this.lvSteps.OnEvent("DoubleClick", (ctrl, row) => this._OnStepDoubleClick(row))

        ; Controles da lista de passos
        btnUp := g.AddButton("x28 y222 w50 h24", "Subir")
        btnUp.OnEvent("Click", (*) => this._MoveStep(-1))
        btnDown := g.AddButton("x82 y222 w54 h24", "Descer")
        btnDown.OnEvent("Click", (*) => this._MoveStep(1))
        btnRem := g.AddButton("x140 y222 w68 h24", "Remover")
        btnRem.OnEvent("Click", (*) => this._RemoveStep())
        btnClear := g.AddButton("x212 y222 w54 h24", "Limpar")
        btnClear.OnEvent("Click", (*) => this._ClearSteps())
        this.btnStepStyle := g.AddButton("x272 y222 w96 h24", "Estilo...")
        this.btnStepStyle.OnEvent("Click", (*) => this._OpenStepStyleDialog())
        this.btnStepOverrides := g.AddButton("x372 y222 w178 h24", "Trocas de Botão...")
        this.btnStepOverrides.OnEvent("Click", (*) => this._OpenStepOverridesDialog())
        if (this.isOverrideMode) {
            this.btnStepStyle.Visible := false
            this.btnStepOverrides.Visible := false
        }

        ; Construtor de novo passo
        g.AddGroupBox("x28 y250 w522 h112", "Adicionar Passo na Sequência")

        g.AddText("x38 y270 w40", "Tipo:")
        this.ddlStepKind := g.AddDropDownList("x80 y267 w165 Choose1", [
            "Clicar Tecla (Tap)",
            "Aguardar Tempo (ms)",
            "Segurar Tecla (Down)",
            "Soltar Tecla (Up)",
            "Clique de Mouse"
        ])
        this.ddlStepKind.OnEvent("Change", (*) => this._UpdateStepBuilderUI())

        this.chkStepCtrl := g.AddCheckBox("x258 y270 w48", "Ctrl")
        this.chkStepShift := g.AddCheckBox("x310 y270 w52", "Shift")
        this.chkStepAlt := g.AddCheckBox("x366 y270 w45", "Alt")

        g.AddText("x38 y302 w40", "Tecla:")
        this.edtStepKey := g.AddEdit("x80 y299 w110", "")
        this.btnCaptureStep := g.AddButton("x196 y298 w75 h24", "Capturar")
        this.btnCaptureStep.OnEvent("Click", (*) => this._CaptureSingleKey(this.edtStepKey, this.btnCaptureStep))

        this.ddlStepMouse := g.AddDropDownList("x80 y299 w190 Choose1 Hidden", ActionEditor.MOUSE_LABELS)

        this.lblStepMs := g.AddText("x282 y302 w115", "Atraso após (ms):")
        this.edtStepMs := g.AddEdit("x400 y299 w60 Number", "100")

        btnAddStep := g.AddButton("x468 y297 w72 h26", "+ Add")
        btnAddStep.OnEvent("Click", (*) => this._AddStep())

        g.AddText("x38 y332 w495 c666666", "Dica: Em 'Clicar Tecla', o campo ms adiciona pausa automática depois do clique (0 = imediato).")

        ; Modo de execução da macro
        g.AddText("x28 y374 w130", "Execução da Macro:")
        this.ddlMacroMode := g.AddDropDownList("x162 y371 w300 Choose1", [
            "Executar 1 vez ao pressionar",
            "Repetir enquanto segurar o botão",
            "Alternar Loop Liga/Desliga (Toggle)",
            "1 ação por clique (sequência cíclica)"
        ])
        this.ddlMacroMode.OnEvent("Change", (*) => this._UpdateModeStates())

        ; =====================================================================
        ; SEÇÃO COMPARTILHADA: WIDGET NA TELA (HUD) — VALE PARA TODAS AS ABAS
        ; =====================================================================
        this.tab.UseTab()

        this.grpWidget := g.AddGroupBox("x14 y420 w552 h86", "Widget na Tela (HUD)")

        this.chkMacroRotation := g.AddCheckBox("x26 y443 w138", "Exibir como Widget")
        this.chkMacroRotation.OnEvent("Click", (*) => this._UpdateModeStates())

        this.lblShape := g.AddText("x170 y445 w42", "Forma:")
        this.ddlWidgetShape := g.AddDropDownList("x214 y441 w144 Choose1", ConfigManager.SHAPE_LABELS)

        this.lblRotOrient := g.AddText("x366 y445 w66", "Orientação:")
        this.ddlRotationOrientation := g.AddDropDownList("x434 y441 w120 Choose1", ["Vertical", "Horizontal"])

        this.lblCircleSize := g.AddText("x26 y476 w62", "Tamanho:")
        this.sldCircleSize := g.AddSlider("x92 y470 w220 Range22-100 TickInterval10 ToolTip", 50)
        this.sldCircleSize.OnEvent("Change", (*) => this._OnCircleSizeChanged())
        this.lblCircleSizeVal := g.AddText("x318 y476 w46", "50 px")

        this.btnWidgetStyle := g.AddButton("x370 y471 w184 h26", "Estilo / Foto do Widget...")
        this.btnWidgetStyle.OnEvent("Click", (*) => this._OpenSingleWidgetStyleDialog())

        if (this.isOverrideMode) {
            this.grpWidget.Visible := false
            this.chkMacroRotation.Visible := false
            this.lblShape.Visible := false
            this.ddlWidgetShape.Visible := false
            this.lblRotOrient.Visible := false
            this.ddlRotationOrientation.Visible := false
            this.lblCircleSize.Visible := false
            this.sldCircleSize.Visible := false
            this.lblCircleSizeVal.Visible := false
            this.btnWidgetStyle.Visible := false
        }

        ; Rodapé: Cooldown geral do botão + Salvar / Cancelar
        g.AddText("x14 y521 w62", "Cooldown:")
        this.edtCooldown := g.AddEdit("x78 y518 w58 Number", "0")
        this.ddlCooldownUnit := g.AddDropDownList("x140 y517 w62 Choose1", ["seg", "min"])
        g.AddText("x208 y521 w135 c64748B", "(0 = sem recarga)")

        btnSave := g.AddButton("x358 y514 w110 h30 Default", "Salvar Ação")
        btnSave.OnEvent("Click", (*) => this._OnSave())

        btnCancel := g.AddButton("x476 y514 w90 h30", "Cancelar")
        btnCancel.OnEvent("Click", (*) => this.Close())

        this.gui := g
    }

    _PopulateFromMapping() {
        this.edtName.Value := this.mapping.Get("name", "")
        this.chkEnabled.Value := this.mapping.Get("enabled", 1) ? 1 : 0

        act := this.mapping["action"]
        t := act.Get("type", "key")
        mode := act.Get("triggerMode", "hold")

        cdSec := Max(0, Integer(act.Get("cooldownSec", 0)))
        if (cdSec >= 60 && Mod(cdSec, 60) = 0) {
            this.edtCooldown.Value := String(cdSec // 60)
            this.ddlCooldownUnit.Choose(2)
        } else {
            this.edtCooldown.Value := String(cdSec)
            this.ddlCooldownUnit.Choose(1)
        }

        ; Preenche dados de todas as abas com valores sensatos
        this.edtKey.Value := act.Get("key", "")
        this.edtKeyTurbo.Value := String(act.Get("turboMs", 120))
        this.ddlKeyMode.Choose(ActionEditor._KeyModeToIdx(mode))

        this.edtComboKey.Value := act.Get("key", "")
        this.edtComboTurbo.Value := String(act.Get("turboMs", 120))
        this.ddlComboMode.Choose(ActionEditor._ComboModeToIdx(mode))
        mods := act.Get("modifiers", [])
        for m in mods {
            ml := StrLower(m)
            if (ml = "ctrl")
                this.chkModCtrl.Value := 1
            else if (ml = "shift")
                this.chkModShift.Value := 1
            else if (ml = "alt")
                this.chkModAlt.Value := 1
            else if (ml = "win")
                this.chkModWin.Value := 1
        }

        mb := act.Get("mouseButton", "LButton")
        mbIdx := 1
        for i, code in ActionEditor.MOUSE_CODES {
            if (code = mb) {
                mbIdx := i
                break
            }
        }
        this.ddlMouseBtn.Choose(mbIdx)
        this.ddlMouseMode.Choose(ActionEditor._MouseModeToIdx(mode))
        this.edtMouseTurbo.Value := String(act.Get("turboMs", 100))

        this.macroSteps := ConfigManager.DeepClone(act.Get("steps", []))
        this.ddlMacroMode.Choose(ActionEditor._MacroModeToIdx(mode))
        this.chkMacroRotation.Value := act.Get("syncRotation", 0) ? 1 : 0
        cSize := Max(22, Min(100, Integer(act.Get("rotationCircleSize", 50))))
        this.sldCircleSize.Value := cSize
        this.lblCircleSizeVal.Text := cSize " px"
        orient := StrLower(Trim(act.Get("rotationOrientation", "vertical")))
        this.ddlRotationOrientation.Choose(orient = "horizontal" ? 2 : 1)

        wShape := ConfigManager.NormalizeShape(act.Get("widgetShape", "circle"))
        shapeIdx := 1
        for i, code in ConfigManager.SHAPE_CODES {
            if (code = wShape) {
                shapeIdx := i
                break
            }
        }
        this.ddlWidgetShape.Choose(shapeIdx)

        this.singleWidgetStyle := Map(
            "circleText", act.Get("circleText", ""),
            "circleColor", act.Get("circleColor", ""),
            "circleActiveColor", act.Get("circleActiveColor", ""),
            "circleTextColor", act.Get("circleTextColor", ""),
            "circleImage", act.Get("circleImage", ""),
            "circleImageFit", act.Get("circleImageFit", "cover"),
            "cooldownSec", cdSec,
            "circleShape", ""
        )
        this._RefreshStepList()

        ; Seleciona aba correspondente
        switch t {
            case "key":   this.tab.Choose(1)
            case "combo": this.tab.Choose(2)
            case "mouse": this.tab.Choose(3)
            case "macro": this.tab.Choose(4)
            default:      this.tab.Choose(1)
        }

        this._UpdateModeStates()
        this._UpdateStepBuilderUI()
    }

    _ApplyCommonKey() {
        txt := this.ddlKeyCommon.Text
        if (txt != "")
            this.edtKey.Value := txt
    }

    _OnCircleSizeChanged() {
        this.lblCircleSizeVal.Text := Integer(this.sldCircleSize.Value) " px"
    }

    GetSelectedWidgetShape() {
        if (!this.ddlWidgetShape)
            return "circle"
        idx := this.ddlWidgetShape.Value
        if (idx >= 1 && idx <= ConfigManager.SHAPE_CODES.Length)
            return ConfigManager.SHAPE_CODES[idx]
        return "circle"
    }

    _UpdateModeStates() {
        this.edtKeyTurbo.Enabled := (this.ddlKeyMode.Value = 4)
        this.edtComboTurbo.Enabled := (this.ddlComboMode.Value = 4)
        this.edtMouseTurbo.Enabled := (this.ddlMouseMode.Value = 5)

        isMacroTab := (this.tab.Value = 4)
        isStepCycle := (!this.isOverrideMode && this.ddlMacroMode.Value = 4)
        canBeWidget := (!this.isOverrideMode && (!isMacroTab || isStepCycle))

        this.chkMacroRotation.Enabled := canBeWidget
        widgetActive := (canBeWidget && !!this.chkMacroRotation.Value)

        if (this.ddlWidgetShape)
            this.ddlWidgetShape.Enabled := widgetActive
        if (this.sldCircleSize)
            this.sldCircleSize.Enabled := widgetActive
        if (this.ddlRotationOrientation)
            this.ddlRotationOrientation.Enabled := (widgetActive && isMacroTab)
        if (this.btnWidgetStyle)
            this.btnWidgetStyle.Enabled := (widgetActive && !isMacroTab)
        if (this.btnStepStyle)
            this.btnStepStyle.Enabled := isStepCycle
        if (this.btnStepOverrides)
            this.btnStepOverrides.Enabled := (isStepCycle && this.config != "")
    }

    _OpenSingleWidgetStyleDialog() {
        if (this.isOverrideMode)
            return
        if (this._styleDlg)
            this._styleDlg.Close()

        rawCd := (this.edtCooldown.Value != "") ? Max(0, Integer(this.edtCooldown.Value)) : 0
        this.singleWidgetStyle["cooldownSec"] := (this.ddlCooldownUnit.Value = 2) ? (rawCd * 60) : rawCd

        this._styleDlg := StepStyleDialog(
            this.gui.Hwnd,
            1,
            this.singleWidgetStyle,
            (styleMap) => this._OnSingleWidgetStyleSaved(styleMap)
        )
        this._styleDlg.Show()
    }

    _OnSingleWidgetStyleSaved(styleMap) {
        this._styleDlg := ""
        this.singleWidgetStyle["circleText"] := styleMap.Get("circleText", "")
        this.singleWidgetStyle["circleColor"] := styleMap.Get("circleColor", "")
        this.singleWidgetStyle["circleActiveColor"] := styleMap.Get("circleActiveColor", "")
        this.singleWidgetStyle["circleTextColor"] := styleMap.Get("circleTextColor", "")
        this.singleWidgetStyle["circleImage"] := styleMap.Get("circleImage", "")
        this.singleWidgetStyle["circleImageFit"] := styleMap.Get("circleImageFit", "cover")
        sh := ConfigManager.NormalizeShape(styleMap.Get("circleShape", ""), true)
        if (sh != "") {
            for i, code in ConfigManager.SHAPE_CODES {
                if (code = sh) {
                    this.ddlWidgetShape.Choose(i)
                    break
                }
            }
        }
        cdSec := Max(0, Integer(styleMap.Get("cooldownSec", 0)))
        if (cdSec >= 60 && Mod(cdSec, 60) = 0) {
            this.edtCooldown.Value := String(cdSec // 60)
            this.ddlCooldownUnit.Choose(2)
        } else {
            this.edtCooldown.Value := String(cdSec)
            this.ddlCooldownUnit.Choose(1)
        }
    }

    CountActionableSteps() {
        return ConfigManager.GetActionableSteps(this.macroSteps).Length
    }

    CanAddActionableStep() {
        return true
    }

    _UpdateStepBuilderUI() {
        idx := this.ddlStepKind.Value
        isWait := (idx = 2)
        isMouse := (idx = 5)
        isKey := (idx = 1 || idx = 3 || idx = 4)

        this.edtStepKey.Visible := isKey
        this.btnCaptureStep.Visible := isKey
        this.chkStepCtrl.Visible := isKey
        this.chkStepShift.Visible := isKey
        this.chkStepAlt.Visible := isKey
        this.ddlStepMouse.Visible := isMouse

        if (isWait) {
            this.lblStepMs.Text := "Esperar (ms):"
            if (this.edtStepMs.Value = "" || this.edtStepMs.Value = "0")
                this.edtStepMs.Value := "250"
        } else {
            this.lblStepMs.Text := "Atraso após (ms):"
        }
    }

    _CaptureSingleKey(targetEdit, targetBtn) {
        if (this.activeHook) {
            try this.activeHook.Stop()
            this.activeHook := ""
        }
        oldText := targetBtn.Text
        targetBtn.Text := "Aperte a tecla..."
        targetBtn.Enabled := false

        ih := InputHook("T5")
        ih.VisibleNonText := false
        ih.KeyOpt("{All}", "E")
        this.activeHook := ih
        ih.Start()
        ih.Wait()
        this.activeHook := ""

        if !this.gui
            return

        targetBtn.Text := oldText
        targetBtn.Enabled := true

        if (ih.EndReason = "EndKey" && ih.EndKey != "") {
            targetEdit.Value := ih.EndKey
        }
    }

    _CaptureCombo() {
        if (this.activeHook) {
            try this.activeHook.Stop()
            this.activeHook := ""
        }
        oldText := this.btnCaptureCombo.Text
        this.btnCaptureCombo.Text := "Aperte o atalho..."
        this.btnCaptureCombo.Enabled := false

        ih := InputHook("T5")
        ih.VisibleNonText := false
        ih.KeyOpt("{All}", "E")
        ih.KeyOpt("{LCtrl}{RCtrl}{LShift}{RShift}{LAlt}{RAlt}{LWin}{RWin}", "-E")
        this.activeHook := ih
        ih.Start()
        ih.Wait()
        this.activeHook := ""

        if !this.gui
            return

        this.btnCaptureCombo.Text := oldText
        this.btnCaptureCombo.Enabled := true

        if (ih.EndReason = "EndKey" && ih.EndKey != "") {
            mods := ih.EndMods
            this.chkModCtrl.Value := InStr(mods, "^") ? 1 : 0
            this.chkModShift.Value := InStr(mods, "+") ? 1 : 0
            this.chkModAlt.Value := InStr(mods, "!") ? 1 : 0
            this.chkModWin.Value := InStr(mods, "#") ? 1 : 0
            this.edtComboKey.Value := ih.EndKey
        }
    }

    _AddStep() {
        idx := this.ddlStepKind.Value
        msVal := (this.edtStepMs.Value != "") ? Integer(this.edtStepMs.Value) : 0

        if (idx = 2) {
            ; Aguardar tempo (ms)
            if (msVal <= 0)
                msVal := 100
            this.macroSteps.Push(Map("kind", "wait", "ms", msVal))
        } else if (idx = 5) {
            ; Clique de mouse
            mCode := ActionEditor.MOUSE_CODES[this.ddlStepMouse.Value]
            this.macroSteps.Push(Map(
                "kind", "mouse",
                "mouseButton", mCode,
                "holdMs", 30,
                "delayAfterMs", Max(0, msVal)
            ))
        } else {
            k := Trim(this.edtStepKey.Value)
            if (k = "") {
                MsgBox("Informe ou capture uma tecla antes de adicionar o passo.", "Macro", "Icon!")
                return
            }
            mods := []
            if (this.chkStepCtrl.Value)
                mods.Push("Ctrl")
            if (this.chkStepShift.Value)
                mods.Push("Shift")
            if (this.chkStepAlt.Value)
                mods.Push("Alt")

            kind := (idx = 1) ? "tap" : (idx = 3 ? "keydown" : "keyup")
            this.macroSteps.Push(Map(
                "kind", kind,
                "key", k,
                "modifiers", mods,
                "holdMs", 35,
                "delayAfterMs", Max(0, msVal)
            ))
        }

        this._RefreshStepList()
    }

    _MoveStep(delta) {
        row := this.lvSteps.GetNext()
        if (row <= 0)
            return
        newIdx := row + delta
        if (newIdx < 1 || newIdx > this.macroSteps.Length)
            return
        tmp := this.macroSteps[row]
        this.macroSteps[row] := this.macroSteps[newIdx]
        this.macroSteps[newIdx] := tmp
        this._RefreshStepList(newIdx)
    }

    _RemoveStep() {
        row := this.lvSteps.GetNext()
        if (row <= 0 || row > this.macroSteps.Length)
            return
        this.macroSteps.RemoveAt(row)
        this._RefreshStepList(Min(row, this.macroSteps.Length))
    }

    _ClearSteps() {
        this.macroSteps := []
        this._RefreshStepList()
    }

    _OnStepDoubleClick(row) {
        if (this.isOverrideMode || this.ddlMacroMode.Value != 4 || !this.config)
            return
        if (row >= 1 && row <= this.macroSteps.Length)
            this._OpenStepOverridesForRow(row)
    }

    _OpenStepStyleDialog() {
        if (this.isOverrideMode)
            return
        row := this.lvSteps.GetNext()
        if (row <= 0 || row > this.macroSteps.Length) {
            MsgBox("Selecione um passo na lista para personalizar a cor e o texto do círculo.", "Estilo do Círculo", "Iconi")
            return
        }
        step := this.macroSteps[row]
        if (step.Get("kind", "tap") = "wait") {
            MsgBox("Passos de espera (wait) não viram círculo. Selecione um passo de tecla ou mouse.", "Estilo do Círculo", "Iconi")
            return
        }
        if (this._styleDlg)
            this._styleDlg.Close()

        capturedRow := row
        this._styleDlg := StepStyleDialog(
            this.gui.Hwnd,
            row,
            step,
            (styleMap) => this._OnStepStyleSaved(capturedRow, styleMap)
        )
        this._styleDlg.Show()
    }

    _OnStepStyleSaved(row, styleMap) {
        this._styleDlg := ""
        if (row >= 1 && row <= this.macroSteps.Length) {
            s := this.macroSteps[row]
            s["circleText"] := styleMap.Get("circleText", "")
            s["circleColor"] := styleMap.Get("circleColor", "")
            s["circleActiveColor"] := styleMap.Get("circleActiveColor", "")
            s["circleTextColor"] := styleMap.Get("circleTextColor", "")
            s["circleImage"] := styleMap.Get("circleImage", "")
            s["circleImageFit"] := styleMap.Get("circleImageFit", "cover")
            s["cooldownSec"] := Max(0, Integer(styleMap.Get("cooldownSec", 0)))
            s["circleShape"] := styleMap.Get("circleShape", "")
            this._RefreshStepList(row)
        }
    }

    _OpenStepOverridesDialog() {
        if (this.isOverrideMode || !this.config)
            return
        row := this.lvSteps.GetNext()
        if (row <= 0 || row > this.macroSteps.Length) {
            MsgBox("Selecione um passo na lista para configurar as trocas de botão.", "Trocas de Botão", "Iconi")
            return
        }
        this._OpenStepOverridesForRow(row)
    }

    _OpenStepOverridesForRow(row) {
        step := this.macroSteps[row]
        if (step.Get("kind", "tap") = "wait") {
            MsgBox("Passos de espera (wait) são pulados no modo '1 ação por clique'. Selecione um passo de tecla ou mouse.", "Trocas de Botão", "Iconi")
            return
        }
        if (this._overridesDlg)
            this._overridesDlg.Close()

        existingOvs := step.Has("overrides") ? step["overrides"] : []
        capturedRow := row
        this._overridesDlg := StepOverridesDialog(
            this.gui.Hwnd,
            this.config,
            this.mapping.Get("id", ""),
            row,
            existingOvs,
            (updatedOvs) => this._OnStepOverridesSaved(capturedRow, updatedOvs)
        )
        this._overridesDlg.Show()
    }

    _OnStepOverridesSaved(row, updatedOvs) {
        this._overridesDlg := ""
        if (row >= 1 && row <= this.macroSteps.Length) {
            this.macroSteps[row]["overrides"] := updatedOvs
            this._RefreshStepList(row)
        }
    }

    _RefreshStepList(selectRow := 0) {
        this.lvSteps.Delete()
        for i, step in this.macroSteps {
            kind := step.Get("kind", "tap")
            kindLabel := ""
            targetLabel := ""
            infoLabel := ""
            switch kind {
                case "wait":
                    kindLabel := "Aguardar"
                    targetLabel := "Pausa"
                    infoLabel := step.Get("ms", 100) " ms"
                case "tap":
                    kindLabel := "Clicar Tecla"
                    targetLabel := ConfigManager.FormatStepShort(step)
                    after := step.Get("delayAfterMs", 0)
                    infoLabel := (after > 0) ? "Atraso após: " after " ms" : "Imediato"
                case "keydown":
                    kindLabel := "Segurar Tecla"
                    targetLabel := ConfigManager.FormatStepShort(step)
                    infoLabel := "Atraso após: " step.Get("delayAfterMs", 10) " ms"
                case "keyup":
                    kindLabel := "Soltar Tecla"
                    targetLabel := ConfigManager.FormatStepShort(step)
                    infoLabel := "Atraso após: " step.Get("delayAfterMs", 10) " ms"
                case "mouse":
                    kindLabel := "Mouse"
                    targetLabel := ConfigManager.MouseFriendlyName(step.Get("mouseButton", "LButton"))
                    after := step.Get("delayAfterMs", 0)
                    infoLabel := (after > 0) ? "Atraso após: " after " ms" : "Imediato"
            }
            if (step.Has("overrides") && step["overrides"] is Array && step["overrides"].Length > 0) {
                cnt := step["overrides"].Length
                infoLabel .= " | Trocas: " cnt
            }
            cTxt := Trim(step.Get("circleText", ""))
            if (cTxt != "")
                infoLabel .= " | Texto: " cTxt
            cCol := StepStyleDialog.NormalizeHex(step.Get("circleColor", ""))
            if (cCol != "")
                infoLabel .= " | #" cCol
            if (Trim(step.Get("circleImage", "")) != "")
                infoLabel .= " | Foto"
            cdTxt := ConfigManager.FormatCooldownShort(step.Get("cooldownSec", 0))
            if (cdTxt != "")
                infoLabel .= " | CD " cdTxt
            this.lvSteps.Add(, String(i), kindLabel, targetLabel, infoLabel)
        }
        if (selectRow >= 1 && selectRow <= this.macroSteps.Length)
            this.lvSteps.Modify(selectRow, "Select Focus Vis")
    }

    _OnSave() {
        name := Trim(this.edtName.Value)
        if (name = "")
            name := this.mapping.Get("inputLabel", "Botão")

        this.mapping["name"] := name
        this.mapping["enabled"] := this.chkEnabled.Value ? 1 : 0

        act := ConfigManager.CreateDefaultAction()
        tabIdx := this.tab.Value

        switch tabIdx {
            case 1: ; Tecla Simples
                k := Trim(this.edtKey.Value)
                if (k = "") {
                    MsgBox("Informe ou capture uma tecla na aba 'Tecla Simples'.", "Ação incompleta", "Icon!")
                    return
                }
                act["type"] := "key"
                act["key"] := k
                act["triggerMode"] := ActionEditor._IdxToKeyMode(this.ddlKeyMode.Value)
                act["turboMs"] := Max(20, Integer(this.edtKeyTurbo.Value != "" ? this.edtKeyTurbo.Value : 120))

            case 2: ; Combinação
                mods := []
                if (this.chkModCtrl.Value)
                    mods.Push("Ctrl")
                if (this.chkModShift.Value)
                    mods.Push("Shift")
                if (this.chkModAlt.Value)
                    mods.Push("Alt")
                if (this.chkModWin.Value)
                    mods.Push("Win")
                k := Trim(this.edtComboKey.Value)
                if (k = "" && mods.Length = 0) {
                    MsgBox("Selecione pelo menos um modificador ou uma tecla principal.", "Ação incompleta", "Icon!")
                    return
                }
                act["type"] := "combo"
                act["modifiers"] := mods
                act["key"] := k
                act["triggerMode"] := ActionEditor._IdxToComboMode(this.ddlComboMode.Value)
                act["turboMs"] := Max(25, Integer(this.edtComboTurbo.Value != "" ? this.edtComboTurbo.Value : 120))

            case 3: ; Mouse
                act["type"] := "mouse"
                act["mouseButton"] := ActionEditor.MOUSE_CODES[this.ddlMouseBtn.Value]
                act["triggerMode"] := ActionEditor._IdxToMouseMode(this.ddlMouseMode.Value)
                act["turboMs"] := Max(25, Integer(this.edtMouseTurbo.Value != "" ? this.edtMouseTurbo.Value : 100))

            case 4: ; Macro / Sequência
                if (this.macroSteps.Length = 0) {
                    MsgBox("Adicione pelo menos um passo na sequência da macro.", "Macro vazia", "Icon!")
                    return
                }
                syncRot := (!this.isOverrideMode && this.ddlMacroMode.Value = 4 && this.chkMacroRotation.Value) ? 1 : 0
                if (syncRot && this.CountActionableSteps() = 0) {
                    MsgBox("Adicione pelo menos uma ação (tecla ou mouse) para exibir como Widget.", "Macro inválida", "Icon!")
                    return
                }
                act["type"] := "macro"
                act["steps"] := ConfigManager.DeepClone(this.macroSteps)
                act["triggerMode"] := ActionEditor._IdxToMacroMode(this.ddlMacroMode.Value)
        }

        isMacroTab := (tabIdx = 4)
        canBeWidget := (!this.isOverrideMode && (!isMacroTab || this.ddlMacroMode.Value = 4))
        act["syncRotation"] := (canBeWidget && this.chkMacroRotation.Value) ? 1 : 0
        act["rotationCircleSize"] := Max(22, Min(100, Integer(this.sldCircleSize.Value)))
        act["rotationOrientation"] := (this.ddlRotationOrientation.Value = 2) ? "horizontal" : "vertical"
        act["widgetShape"] := this.GetSelectedWidgetShape()

        if (!isMacroTab && this.singleWidgetStyle is Map) {
            act["circleText"] := this.singleWidgetStyle.Get("circleText", "")
            act["circleColor"] := this.singleWidgetStyle.Get("circleColor", "")
            act["circleActiveColor"] := this.singleWidgetStyle.Get("circleActiveColor", "")
            act["circleTextColor"] := this.singleWidgetStyle.Get("circleTextColor", "")
            act["circleImage"] := this.singleWidgetStyle.Get("circleImage", "")
            act["circleImageFit"] := this.singleWidgetStyle.Get("circleImageFit", "cover")
        }

        rawCd := (this.edtCooldown.Value != "") ? Max(0, Integer(this.edtCooldown.Value)) : 0
        act["cooldownSec"] := (this.ddlCooldownUnit.Value = 2) ? (rawCd * 60) : rawCd

        this.mapping["action"] := act
        saved := this.mapping
        cb := this.onSaveCallback

        this.Close()
        if (cb)
            cb.Call(saved)
    }

    static _KeyModeToIdx(m) {
        switch m {
            case "hold":   return 1
            case "tap":    return 2
            case "toggle": return 3
            case "turbo":  return 4
            default:       return 1
        }
    }

    static _IdxToKeyMode(i) {
        static arr := ["hold", "tap", "toggle", "turbo"]
        return arr[Max(1, Min(4, i))]
    }

    static _ComboModeToIdx(m) {
        switch m {
            case "tap":    return 1
            case "hold":   return 2
            case "toggle": return 3
            case "turbo":  return 4
            default:       return 1
        }
    }

    static _IdxToComboMode(i) {
        static arr := ["tap", "hold", "toggle", "turbo"]
        return arr[Max(1, Min(4, i))]
    }

    static _MouseModeToIdx(m) {
        switch m {
            case "hold":   return 1
            case "tap":    return 2
            case "double": return 3
            case "toggle": return 4
            case "turbo":  return 5
            default:       return 1
        }
    }

    static _IdxToMouseMode(i) {
        static arr := ["hold", "tap", "double", "toggle", "turbo"]
        return arr[Max(1, Min(5, i))]
    }

    static _MacroModeToIdx(m) {
        switch m {
            case "once":        return 1
            case "repeat_hold": return 2
            case "toggle_loop": return 3
            case "step_cycle":  return 4
            default:            return 1
        }
    }

    static _IdxToMacroMode(i) {
        static arr := ["once", "repeat_hold", "toggle_loop", "step_cycle"]
        return arr[Max(1, Min(4, i))]
    }
}
