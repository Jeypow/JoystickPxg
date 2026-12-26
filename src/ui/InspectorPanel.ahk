#Requires AutoHotkey v2.0

/**
 * Painel direito contextual estilo WeakAuras.
 *
 * Alterna dinamicamente entre:
 *  - Modo Grupo  (abas: Grupo | Posição & Grid)
 *  - Modo Widget (abas: Exibição | Ação / Gatilho | Macro / Passos | Temporizador & Fade | Geral)
 *  - Modo Vazio  (instrução inicial)
 *
 * Todas as alterações aplicam e salvam em tempo real, atualizando os overlays abertos imediatamente.
 */
class InspectorPanel {
    parentGui := ""
    config := ""
    rotationMgr := ""
    executor := ""
    callbacks := Map()

    currentMode := "empty" ; "empty" | "group" | "widget"
    currentGroupId := ""
    currentMappingId := ""

    _loading := false
    _activeHook := ""
    _styleDlg := ""
    _overridesDlg := ""

    ; Controles por modo (para show/hide limpo)
    _emptyCtrls := []
    _groupCtrls := []
    _widgetCtrls := []

    ; Empty
    lblEmpty := ""

    ; Grupo
    lblGrpHeader := ""
    lblGrpSub := ""
    btnGrpToggleVis := ""
    btnGrpSolo := ""
    tabGroup := ""
    edtGrpName := ""
    btnGrpSaveName := ""
    chkGrpVisible := ""
    chkGrpHotkeysEnabled := ""
    chkGrpDragTogether := ""
    sldGrpScale := ""
    lblGrpScaleVal := ""
    edtGrpIcon := ""
    btnGrpPickIcon := ""
    btnGrpClearIcon := ""
    btnGrpNewWidget := ""
    btnGrpDelete := ""
    edtGrpMoveStep := ""
    btnGrpUp := ""
    btnGrpDown := ""
    btnGrpLeft := ""
    btnGrpRight := ""
    btnGrpAlign := ""
    btnGrpGrid := ""
    btnGrpSaveLayout := ""

    ; Widget
    lblWidHeader := ""
    lblWidSub := ""
    btnWidToggleVis := ""
    tabWidget := ""

    ; Aba 1: Exibição
    chkWidSync := ""
    ddlWidShape := ""
    ddlWidOrient := ""
    sldWidW := ""
    edtWidW := ""
    sldWidH := ""
    edtWidH := ""
    chkWidLockRatio := ""
    sldWidOpacity := ""
    lblWidOpacityVal := ""
    edtWidText := ""
    btnWidStyle := ""
    edtWidIcon := ""
    btnWidPickIcon := ""
    btnWidClearIcon := ""
    edtWidPosX := ""
    edtWidPosY := ""
    btnWidMovePos := ""
    btnWidAlign := ""

    ; Aba 2: Ação / Gatilho
    edtWidSignal := ""
    btnWidDetectCtrl := ""
    btnWidDetachCtrl := ""
    edtWidKbdTrigger := ""
    btnWidCaptureKbdTrigger := ""
    btnWidClearKbdTrigger := ""
    ddlActType := ""
    lblActMods := ""
    chkActCtrl := ""
    chkActShift := ""
    chkActAlt := ""
    chkActWin := ""
    lblActKey := ""
    edtActKey := ""
    btnActCapture := ""
    lblActCommon := ""
    ddlActCommon := ""
    lblActMouse := ""
    ddlActMouse := ""
    lblActMode := ""
    ddlActMode := ""
    lblActTurbo := ""
    edtActTurbo := ""
    lblActMacroHint := ""

    ; Aba 3: Macro / Passos
    ddlMacroMode := ""
    lvSteps := ""
    btnStepUp := ""
    btnStepDown := ""
    btnStepRem := ""
    btnStepClear := ""
    btnStepStyle := ""
    btnStepOverrides := ""
    btnStepBulkDelay := ""
    ddlStepKind := ""
    chkStepCtrl := ""
    chkStepShift := ""
    chkStepAlt := ""
    edtStepKey := ""
    btnCaptureStep := ""
    ddlStepMouse := ""
    lblStepMs := ""
    edtStepMs := ""
    btnAddStep := ""

    ; Aba 4: Temporizador & Fade
    edtCdVal := ""
    ddlCdUnit := ""
    ddlCdMode := ""
    edtFadeMs := ""
    btnTestTimer := ""
    lblCdDesc := ""

    ; Aba 5: Geral
    edtGenName := ""
    chkGenEnabled := ""
    ddlGenGroup := ""
    _genGroupIds := []
    btnGenDuplicate := ""
    btnGenDelete := ""

    __New(parentGui, config, rotationMgr, executor, callbacks := "") {
        this.parentGui := parentGui
        this.config := config
        this.rotationMgr := rotationMgr
        this.executor := executor
        this.callbacks := (callbacks is Map) ? callbacks : Map()
        this._BuildControls()
        this.ShowEmpty()
    }

    _AddEmpty(ctrl) {
        this._emptyCtrls.Push(ctrl)
        return ctrl
    }

    _AddGroup(ctrl) {
        this._groupCtrls.Push(ctrl)
        return ctrl
    }

    _AddWidget(ctrl) {
        this._widgetCtrls.Push(ctrl)
        return ctrl
    }

    _BuildControls() {
        g := this.parentGui
        ox := 302
        oy := 82
        pw := 744
        surf := "Background" ThemeHelper.COLOR_SURFACE " c" ThemeHelper.COLOR_TEXT
        muted := "c" ThemeHelper.COLOR_MUTED
        accent := "c" ThemeHelper.COLOR_ACCENT

        ; =====================================================================
        ; MODO VAZIO
        ; =====================================================================
        g.SetFont("s10 " muted, "Segoe UI")
        this.lblEmpty := this._AddEmpty(g.AddText("x" (ox + 20) " y" (oy + 120) " w" (pw - 40) " h60 Center",
            "Selecione um Grupo ou Widget na árvore à esquerda,`nou use + Grupo / + Widget / + Controle para começar."))
        g.SetFont("s9 c" ThemeHelper.COLOR_TEXT, "Segoe UI")

        ; =====================================================================
        ; MODO GRUPO
        ; =====================================================================
        g.SetFont("s11 Bold c" ThemeHelper.COLOR_TEXT, "Segoe UI")
        this.lblGrpHeader := this._AddGroup(g.AddText("x" ox " y" oy " w440 h22", "Grupo"))
        g.SetFont("s8 " muted, "Segoe UI")
        this.lblGrpSub := this._AddGroup(g.AddText("x" ox " y" (oy + 22) " w440 h18", "0 widgets neste grupo"))
        g.SetFont("s9 c" ThemeHelper.COLOR_TEXT, "Segoe UI")

        this.btnGrpToggleVis := this._AddGroup(g.AddButton("x" (ox + 454) " y" (oy + 4) " w152 h28", "Exibir Grupo na Tela"))
        this.btnGrpToggleVis.OnEvent("Click", (*) => this._OnGroupToggleVisibleBtn())
        ThemeHelper.ApplyDarkButton(this.btnGrpToggleVis)

        this.btnGrpSolo := this._AddGroup(g.AddButton("x" (ox + 612) " y" (oy + 4) " w132 h28", "Só Este Grupo"))
        this.btnGrpSolo.OnEvent("Click", (*) => this._OnGroupSoloBtn())
        ThemeHelper.ApplyDarkButton(this.btnGrpSolo)

        this.tabGroup := this._AddGroup(g.AddTab3("x" ox " y" (oy + 44) " w" pw " h466", ["Grupo", "Posição && Grid"]))
        ThemeHelper.ApplyDarkControl(this.tabGroup)

        ; --- Grupo Aba 1: Grupo ---
        this.tabGroup.UseTab(1)
        g.AddText("x" (ox + 18) " y" (oy + 88) " w140 " muted, "Nome do Grupo:")
        this.edtGrpName := g.AddEdit("x" (ox + 162) " y" (oy + 84) " w340 h24 " surf)
        ThemeHelper.ApplyDarkControl(this.edtGrpName)
        this.btnGrpSaveName := g.AddButton("x" (ox + 510) " y" (oy + 83) " w105 h26", "Renomear")
        this.btnGrpSaveName.OnEvent("Click", (*) => this._OnGroupRename())
        ThemeHelper.ApplyDarkButton(this.btnGrpSaveName)

        this.chkGrpVisible := g.AddCheckBox("x" (ox + 18) " y" (oy + 124) " w380 c" ThemeHelper.COLOR_TEXT, "Exibir todos os widgets deste grupo na tela")
        this.chkGrpVisible.OnEvent("Click", (*) => this._OnGroupVisibleChanged())

        this.chkGrpHotkeysEnabled := g.AddCheckBox("x" (ox + 18) " y" (oy + 152) " w420 Checked c" ThemeHelper.COLOR_TEXT, "Ativar hotkeys e gatilhos deste grupo (independente da tela)")
        this.chkGrpHotkeysEnabled.OnEvent("Click", (*) => this._OnGroupHotkeysEnabledChanged())

        this.chkGrpDragTogether := g.AddCheckBox("x" (ox + 18) " y" (oy + 180) " w480 c" ThemeHelper.COLOR_TEXT, "Arrastar widget move o grupo inteiro junto (segure Alt p/ inverter)")
        this.chkGrpDragTogether.OnEvent("Click", (*) => this._OnGroupDragTogetherChanged())

        g.AddText("x" (ox + 18) " y" (oy + 220) " w260 " muted, "Tamanho / Escala do Grupo (todos os widgets):")
        g.SetFont("s9 Bold " accent, "Segoe UI")
        this.lblGrpScaleVal := g.AddText("x" (ox + 520) " y" (oy + 220) " w80 Right", "100%")
        g.SetFont("s9 c" ThemeHelper.COLOR_TEXT, "Segoe UI")
        this.sldGrpScale := g.AddSlider("x" (ox + 18) " y" (oy + 242) " w582 h28 Range40-200 ToolTip", 100)
        this.sldGrpScale.OnEvent("Change", (*) => this._OnGroupScaleChanged())
        g.SetFont("s8 " muted, "Segoe UI")
        g.AddText("x" (ox + 18) " y" (oy + 272) " w582", "40% (menor)                                            100% (tamanho base individual)                                            200% (dobro)")
        g.SetFont("s9 c" ThemeHelper.COLOR_TEXT, "Segoe UI")

        g.AddText("x" (ox + 18) " y" (oy + 308) " w140 " muted, "Ícone na barra lateral:")
        this.edtGrpIcon := g.AddEdit("x" (ox + 162) " y" (oy + 304) " w260 h24 ReadOnly " surf)
        this.btnGrpPickIcon := g.AddButton("x" (ox + 428) " y" (oy + 303) " w110 h26", "Alterar Ícone...")
        this.btnGrpPickIcon.OnEvent("Click", (*) => this._OnGroupPickIcon())
        ThemeHelper.ApplyDarkButton(this.btnGrpPickIcon)
        this.btnGrpClearIcon := g.AddButton("x" (ox + 544) " y" (oy + 303) " w105 h26", "Pasta Padrão")
        this.btnGrpClearIcon.OnEvent("Click", (*) => this._OnGroupClearIcon())
        ThemeHelper.ApplyDarkButton(this.btnGrpClearIcon)

        this.btnGrpNewWidget := g.AddButton("x" (ox + 18) " y" (oy + 362) " w185 h30", "+ Novo Widget neste Grupo")
        this.btnGrpNewWidget.OnEvent("Click", (*) => this._InvokeCallback("onNewWidgetInGroup", this.currentGroupId))
        ThemeHelper.ApplyDarkButton(this.btnGrpNewWidget)

        this.btnGrpDelete := g.AddButton("x" (ox + 514) " y" (oy + 362) " w135 h30", "Excluir Grupo")
        this.btnGrpDelete.OnEvent("Click", (*) => this._InvokeCallback("onDeleteGroup", this.currentGroupId))
        ThemeHelper.ApplyDarkButton(this.btnGrpDelete)

        ; --- Grupo Aba 2: Posição & Grid ---
        this.tabGroup.UseTab(2)
        g.AddText("x" (ox + 18) " y" (oy + 88) " w420 " muted, "Mover todos os widgets deste grupo juntos na tela:")
        g.AddText("x" (ox + 18) " y" (oy + 122) " w90 " muted, "Passo (px):")
        this.edtGrpMoveStep := g.AddEdit("x" (ox + 110) " y" (oy + 118) " w65 h24 Number " surf, "20")
        ThemeHelper.ApplyDarkControl(this.edtGrpMoveStep)

        this.btnGrpUp := g.AddButton("x" (ox + 260) " y" (oy + 112) " w52 h28", "↑")
        this.btnGrpUp.OnEvent("Click", (*) => this._OnGroupNudge(0, -1))
        this.btnGrpLeft := g.AddButton("x" (ox + 202) " y" (oy + 146) " w52 h28", "←")
        this.btnGrpLeft.OnEvent("Click", (*) => this._OnGroupNudge(-1, 0))
        this.btnGrpDown := g.AddButton("x" (ox + 260) " y" (oy + 146) " w52 h28", "↓")
        this.btnGrpDown.OnEvent("Click", (*) => this._OnGroupNudge(0, 1))
        this.btnGrpRight := g.AddButton("x" (ox + 318) " y" (oy + 146) " w52 h28", "→")
        this.btnGrpRight.OnEvent("Click", (*) => this._OnGroupNudge(1, 0))
        ThemeHelper.ApplyDarkButton(this.btnGrpUp)
        ThemeHelper.ApplyDarkButton(this.btnGrpLeft)
        ThemeHelper.ApplyDarkButton(this.btnGrpDown)
        ThemeHelper.ApplyDarkButton(this.btnGrpRight)

        this.btnGrpAlign := g.AddButton("x" (ox + 18) " y" (oy + 208) " w200 h30", "Alinhar Grupo ao Grid Agora")
        this.btnGrpAlign.OnEvent("Click", (*) => this._OnGroupAlignGrid())
        ThemeHelper.ApplyDarkButton(this.btnGrpAlign)

        this.btnGrpGrid := g.AddButton("x" (ox + 228) " y" (oy + 208) " w180 h30", "Ligar / Desligar Grid")
        this.btnGrpGrid.OnEvent("Click", (*) => this._InvokeCallback("onToggleGrid"))
        ThemeHelper.ApplyDarkButton(this.btnGrpGrid)

        this.btnGrpSaveLayout := g.AddButton("x" (ox + 418) " y" (oy + 208) " w180 h30", "Salvar Layout Atual...")
        this.btnGrpSaveLayout.OnEvent("Click", (*) => (this.rotationMgr ? this.rotationMgr.PromptSaveLayout() : ""))
        ThemeHelper.ApplyDarkButton(this.btnGrpSaveLayout)

        this.tabGroup.UseTab()

        ; =====================================================================
        ; MODO WIDGET
        ; =====================================================================
        g.SetFont("s11 Bold c" ThemeHelper.COLOR_TEXT, "Segoe UI")
        this.lblWidHeader := this._AddWidget(g.AddText("x" ox " y" oy " w540 h22", "Widget"))
        g.SetFont("s8 " muted, "Segoe UI")
        this.lblWidSub := this._AddWidget(g.AddText("x" ox " y" (oy + 22) " w540 h18", "Origem"))
        g.SetFont("s9 c" ThemeHelper.COLOR_TEXT, "Segoe UI")

        this.btnWidToggleVis := this._AddWidget(g.AddButton("x" (ox + 564) " y" (oy + 4) " w180 h28", "Exibir na Tela"))
        this.btnWidToggleVis.OnEvent("Click", (*) => this._OnWidgetToggleVisibleBtn())
        ThemeHelper.ApplyDarkButton(this.btnWidToggleVis)

        this.tabWidget := this._AddWidget(g.AddTab3("x" ox " y" (oy + 44) " w" pw " h466", [
            "Exibição",
            "Ação / Gatilho",
            "Macro / Passos",
            "Temporizador && Fade",
            "Geral"
        ]))
        ThemeHelper.ApplyDarkControl(this.tabWidget)

        ; --- Widget Aba 1: Exibição ---
        this.tabWidget.UseTab(1)
        this.chkWidSync := g.AddCheckBox("x" (ox + 18) " y" (oy + 84) " w290 c" ThemeHelper.COLOR_TEXT, "Exibir como Widget flutuante na tela")
        this.chkWidSync.OnEvent("Click", (*) => this._SaveDisplayFields())

        g.AddText("x" (ox + 18) " y" (oy + 118) " w110 " muted, "Forma:")
        this.ddlWidShape := g.AddDropDownList("x" (ox + 132) " y" (oy + 114) " w180 Choose1", ConfigManager.SHAPE_LABELS)
        this.ddlWidShape.OnEvent("Change", (*) => this._SaveDisplayFields())
        ThemeHelper.ApplyDarkControl(this.ddlWidShape)

        g.AddText("x" (ox + 332) " y" (oy + 118) " w82 " muted, "Orientação:")
        this.ddlWidOrient := g.AddDropDownList("x" (ox + 418) " y" (oy + 114) " w145 Choose1", ["Vertical", "Horizontal"])
        this.ddlWidOrient.OnEvent("Change", (*) => this._SaveDisplayFields())
        ThemeHelper.ApplyDarkControl(this.ddlWidOrient)

        g.AddText("x" (ox + 18) " y" (oy + 156) " w110 " muted, "Largura (px):")
        this.sldWidW := g.AddSlider("x" (ox + 130) " y" (oy + 150) " w250 h26 Range22-240 ToolTip", 50)
        this.sldWidW.OnEvent("Change", (*) => this._OnWidthSliderChanged())
        this.edtWidW := g.AddEdit("x" (ox + 388) " y" (oy + 152) " w56 h24 Number " surf, "50")
        this.edtWidW.OnEvent("LoseFocus", (*) => this._OnWidthEditChanged())
        ThemeHelper.ApplyDarkControl(this.edtWidW)

        g.AddText("x" (ox + 18) " y" (oy + 190) " w110 " muted, "Altura (px):")
        this.sldWidH := g.AddSlider("x" (ox + 130) " y" (oy + 184) " w250 h26 Range22-240 ToolTip", 50)
        this.sldWidH.OnEvent("Change", (*) => this._OnHeightSliderChanged())
        this.edtWidH := g.AddEdit("x" (ox + 388) " y" (oy + 186) " w56 h24 Number " surf, "50")
        this.edtWidH.OnEvent("LoseFocus", (*) => this._OnHeightEditChanged())
        ThemeHelper.ApplyDarkControl(this.edtWidH)

        this.chkWidLockRatio := g.AddCheckBox("x" (ox + 462) " y" (oy + 170) " w220 Checked c" ThemeHelper.COLOR_TEXT, "Manter proporção (W = H)")
        this.chkWidLockRatio.OnEvent("Click", (*) => this._SaveDisplayFields())

        g.AddText("x" (ox + 18) " y" (oy + 228) " w110 " muted, "Transparência:")
        this.sldWidOpacity := g.AddSlider("x" (ox + 130) " y" (oy + 222) " w250 h26 Range10-100 ToolTip", 50)
        this.sldWidOpacity.OnEvent("Change", (*) => this._OnOpacityChanged())
        g.SetFont("s9 Bold " accent, "Segoe UI")
        this.lblWidOpacityVal := g.AddText("x" (ox + 388) " y" (oy + 226) " w60", "50%")
        g.SetFont("s9 c" ThemeHelper.COLOR_TEXT, "Segoe UI")

        g.AddText("x" (ox + 18) " y" (oy + 266) " w110 " muted, "Texto interno:")
        this.edtWidText := g.AddEdit("x" (ox + 132) " y" (oy + 262) " w200 h24 " surf)
        this.edtWidText.OnEvent("LoseFocus", (*) => this._SaveDisplayFields())
        ThemeHelper.ApplyDarkControl(this.edtWidText)

        this.btnWidStyle := g.AddButton("x" (ox + 344) " y" (oy + 261) " w218 h26", "Cores, Foto e Estilo Avançado...")
        this.btnWidStyle.OnEvent("Click", (*) => this._OpenWidgetStyleDialog())
        ThemeHelper.ApplyDarkButton(this.btnWidStyle)

        g.AddText("x" (ox + 18) " y" (oy + 304) " w110 " muted, "Ícone na lista:")
        this.edtWidIcon := g.AddEdit("x" (ox + 132) " y" (oy + 300) " w246 h24 ReadOnly " surf)
        this.btnWidPickIcon := g.AddButton("x" (ox + 384) " y" (oy + 299) " w110 h26", "Alterar Ícone...")
        this.btnWidPickIcon.OnEvent("Click", (*) => this._OnWidgetPickIcon())
        ThemeHelper.ApplyDarkButton(this.btnWidPickIcon)
        this.btnWidClearIcon := g.AddButton("x" (ox + 500) " y" (oy + 299) " w112 h26", "Círculo Padrão")
        this.btnWidClearIcon.OnEvent("Click", (*) => this._OnWidgetClearIcon())
        ThemeHelper.ApplyDarkButton(this.btnWidClearIcon)

        g.AddText("x" (ox + 18) " y" (oy + 346) " w110 " muted, "Posição na tela:")
        g.AddText("x" (ox + 132) " y" (oy + 346) " w18 " muted, "X:")
        this.edtWidPosX := g.AddEdit("x" (ox + 152) " y" (oy + 342) " w66 h24 " surf, "80")
        g.AddText("x" (ox + 228) " y" (oy + 346) " w18 " muted, "Y:")
        this.edtWidPosY := g.AddEdit("x" (ox + 248) " y" (oy + 342) " w66 h24 " surf, "80")
        ThemeHelper.ApplyDarkControl(this.edtWidPosX)
        ThemeHelper.ApplyDarkControl(this.edtWidPosY)

        this.btnWidMovePos := g.AddButton("x" (ox + 324) " y" (oy + 341) " w90 h26", "Mover")
        this.btnWidMovePos.OnEvent("Click", (*) => this._OnWidgetMovePos())
        ThemeHelper.ApplyDarkButton(this.btnWidMovePos)

        this.btnWidAlign := g.AddButton("x" (ox + 422) " y" (oy + 341) " w140 h26", "Alinhar ao Grid")
        this.btnWidAlign.OnEvent("Click", (*) => this._OnWidgetAlignGrid())
        ThemeHelper.ApplyDarkButton(this.btnWidAlign)

        ; --- Widget Aba 2: Ação / Gatilho ---
        this.tabWidget.UseTab(2)
        g.AddText("x" (ox + 18) " y" (oy + 84) " w140 " muted, "Sinal do Controle:")
        this.edtWidSignal := g.AddEdit("x" (ox + 162) " y" (oy + 80) " w250 h24 ReadOnly " surf)
        this.btnWidDetectCtrl := g.AddButton("x" (ox + 418) " y" (oy + 79) " w132 h26", "Detectar Botão...")
        this.btnWidDetectCtrl.OnEvent("Click", (*) => this._InvokeCallback("onRebindControl", this.currentMappingId))
        ThemeHelper.ApplyDarkButton(this.btnWidDetectCtrl)
        this.btnWidDetachCtrl := g.AddButton("x" (ox + 556) " y" (oy + 79) " w124 h26", "Widget Livre")
        this.btnWidDetachCtrl.OnEvent("Click", (*) => this._OnDetachControl())
        ThemeHelper.ApplyDarkButton(this.btnWidDetachCtrl)

        g.AddText("x" (ox + 18) " y" (oy + 118) " w140 " muted, "Gatilho do Teclado:")
        this.edtWidKbdTrigger := g.AddEdit("x" (ox + 162) " y" (oy + 114) " w250 h24 " surf, "(Nenhum)")
        this.edtWidKbdTrigger.OnEvent("LoseFocus", (*) => this._OnKeyboardTriggerEditChanged())
        ThemeHelper.ApplyDarkControl(this.edtWidKbdTrigger)
        this.btnWidCaptureKbdTrigger := g.AddButton("x" (ox + 418) " y" (oy + 113) " w132 h26", "Capturar Atalho")
        this.btnWidCaptureKbdTrigger.OnEvent("Click", (*) => this._OnCaptureKeyboardTrigger())
        ThemeHelper.ApplyDarkButton(this.btnWidCaptureKbdTrigger)
        this.btnWidClearKbdTrigger := g.AddButton("x" (ox + 556) " y" (oy + 113) " w124 h26", "Limpar Atalho")
        this.btnWidClearKbdTrigger.OnEvent("Click", (*) => this._OnClearKeyboardTrigger())
        ThemeHelper.ApplyDarkButton(this.btnWidClearKbdTrigger)

        g.AddText("x" (ox + 18) " y" (oy + 156) " w140 " muted, "Tipo de Ação:")
        this.ddlActType := g.AddDropDownList("x" (ox + 162) " y" (oy + 152) " w220 Choose1", [
            "Tecla Simples",
            "Combinação (Ctrl/Shift/Alt)",
            "Mouse",
            "Macro / Sequência"
        ])
        this.ddlActType.OnEvent("Change", (*) => this._OnActionTypeChanged())
        ThemeHelper.ApplyDarkControl(this.ddlActType)

        this.lblActMods := g.AddText("x" (ox + 18) " y" (oy + 194) " w140 " muted, "Modificadores:")
        this.chkActCtrl := g.AddCheckBox("x" (ox + 162) " y" (oy + 194) " w62 c" ThemeHelper.COLOR_TEXT, "Ctrl")
        this.chkActShift := g.AddCheckBox("x" (ox + 230) " y" (oy + 194) " w66 c" ThemeHelper.COLOR_TEXT, "Shift")
        this.chkActAlt := g.AddCheckBox("x" (ox + 302) " y" (oy + 194) " w58 c" ThemeHelper.COLOR_TEXT, "Alt")
        this.chkActWin := g.AddCheckBox("x" (ox + 366) " y" (oy + 194) " w62 c" ThemeHelper.COLOR_TEXT, "Win")
        for chk in [this.chkActCtrl, this.chkActShift, this.chkActAlt, this.chkActWin]
            chk.OnEvent("Click", (*) => this._SaveActionFields())

        this.lblActKey := g.AddText("x" (ox + 18) " y" (oy + 230) " w140 " muted, "Tecla:")
        this.edtActKey := g.AddEdit("x" (ox + 162) " y" (oy + 226) " w170 h24 " surf)
        this.edtActKey.OnEvent("LoseFocus", (*) => this._SaveActionFields())
        ThemeHelper.ApplyDarkControl(this.edtActKey)

        this.btnActCapture := g.AddButton("x" (ox + 338) " y" (oy + 225) " w152 h26", "Capturar Tecla")
        this.btnActCapture.OnEvent("Click", (*) => this._CaptureActionKey())
        ThemeHelper.ApplyDarkButton(this.btnActCapture)

        this.lblActCommon := g.AddText("x" (ox + 18) " y" (oy + 266) " w140 " muted, "Atalho rápido:")
        this.ddlActCommon := g.AddDropDownList("x" (ox + 162) " y" (oy + 262) " w170", ActionEditor.COMMON_KEYS)
        this.ddlActCommon.OnEvent("Change", (*) => this._OnApplyCommonKey())
        ThemeHelper.ApplyDarkControl(this.ddlActCommon)

        this.lblActMouse := g.AddText("x" (ox + 18) " y" (oy + 194) " w140 Hidden " muted, "Botão do mouse:")
        this.ddlActMouse := g.AddDropDownList("x" (ox + 162) " y" (oy + 190) " w240 Choose1 Hidden", ActionEditor.MOUSE_LABELS)
        this.ddlActMouse.OnEvent("Change", (*) => this._SaveActionFields())
        ThemeHelper.ApplyDarkControl(this.ddlActMouse)

        this.lblActMode := g.AddText("x" (ox + 18) " y" (oy + 308) " w140 " muted, "Modo de disparo:")
        this.ddlActMode := g.AddDropDownList("x" (ox + 162) " y" (oy + 304) " w260 Choose1", [
            "Segurar enquanto pressionado (Hold)",
            "Clique único ao apertar (Tap)",
            "Alternar Segurar/Soltar (Toggle)",
            "Turbo / Repetir enquanto segura"
        ])
        this.ddlActMode.OnEvent("Change", (*) => this._SaveActionFields())
        ThemeHelper.ApplyDarkControl(this.ddlActMode)

        this.lblActTurbo := g.AddText("x" (ox + 18) " y" (oy + 346) " w140 " muted, "Intervalo Turbo (ms):")
        this.edtActTurbo := g.AddEdit("x" (ox + 162) " y" (oy + 342) " w90 h24 Number " surf, "120")
        this.edtActTurbo.OnEvent("LoseFocus", (*) => this._SaveActionFields())
        ThemeHelper.ApplyDarkControl(this.edtActTurbo)

        this.lblActMacroHint := g.AddText("x" (ox + 18) " y" (oy + 200) " w650 h50 Hidden " muted,
            "Ação configurada como Macro / Sequência. Use a aba 'Macro / Passos' ao lado para gerenciar os passos, estilo individual e trocas de botão.")

        ; --- Widget Aba 3: Macro / Passos ---
        this.tabWidget.UseTab(3)
        g.AddText("x" (ox + 18) " y" (oy + 86) " w102 " muted, "Modo da macro:")
        this.ddlMacroMode := g.AddDropDownList("x" (ox + 122) " y" (oy + 82) " w340 Choose4", [
            "Executar sequência completa 1x ao apertar",
            "Repetir sequência enquanto segura",
            "Alternar Loop Liga/Desliga",
            "Uma ação por clique (Ciclo / Rotação)"
        ])
        this.ddlMacroMode.OnEvent("Change", (*) => this._OnMacroModeChanged())
        ThemeHelper.ApplyDarkControl(this.ddlMacroMode)

        this.lvSteps := g.AddListView("x" (ox + 18) " y" (oy + 114) " w706 h165 Grid -Multi NoSortHdr " surf, ["#", "Ação", "Tecla / Botão", "Tempo / Info"])
        this.lvSteps.ModifyCol(1, 36)
        this.lvSteps.ModifyCol(2, 130)
        this.lvSteps.ModifyCol(3, 210)
        this.lvSteps.ModifyCol(4, 305)
        ThemeHelper.ApplyDarkControl(this.lvSteps)

        this.btnStepUp := g.AddButton("x" (ox + 18) " y" (oy + 286) " w62 h25", "Subir")
        this.btnStepUp.OnEvent("Click", (*) => this._MoveStep(-1))
        this.btnStepDown := g.AddButton("x" (ox + 86) " y" (oy + 286) " w62 h25", "Descer")
        this.btnStepDown.OnEvent("Click", (*) => this._MoveStep(1))
        this.btnStepRem := g.AddButton("x" (ox + 154) " y" (oy + 286) " w74 h25", "Remover")
        this.btnStepRem.OnEvent("Click", (*) => this._RemoveStep())
        this.btnStepClear := g.AddButton("x" (ox + 234) " y" (oy + 286) " w62 h25", "Limpar")
        this.btnStepClear.OnEvent("Click", (*) => this._ClearSteps())
        this.btnStepStyle := g.AddButton("x" (ox + 306) " y" (oy + 286) " w122 h25", "Estilo do Passo...")
        this.btnStepStyle.OnEvent("Click", (*) => this._OpenSelectedStepStyle())
        this.btnStepOverrides := g.AddButton("x" (ox + 434) " y" (oy + 286) " w152 h25", "Trocas de Botão...")
        this.btnStepOverrides.OnEvent("Click", (*) => this._OpenSelectedStepOverrides())
        this.btnStepBulkDelay := g.AddButton("x" (ox + 592) " y" (oy + 286) " w132 h25", "Trocar Todos ms...")
        this.btnStepBulkDelay.OnEvent("Click", (*) => this._OnBulkChangeStepDelays())
        for b in [this.btnStepUp, this.btnStepDown, this.btnStepRem, this.btnStepClear, this.btnStepStyle, this.btnStepOverrides, this.btnStepBulkDelay]
            ThemeHelper.ApplyDarkButton(b)

        g.AddText("x" (ox + 18) " y" (oy + 324) " w42 " muted, "Tipo:")
        this.ddlStepKind := g.AddDropDownList("x" (ox + 62) " y" (oy + 320) " w168 Choose1", [
            "Clicar Tecla (Tap)",
            "Aguardar Tempo (ms)",
            "Segurar Tecla (Down)",
            "Soltar Tecla (Up)",
            "Clique de Mouse"
        ])
        this.ddlStepKind.OnEvent("Change", (*) => this._UpdateStepBuilderUI())
        ThemeHelper.ApplyDarkControl(this.ddlStepKind)

        this.chkStepCtrl := g.AddCheckBox("x" (ox + 242) " y" (oy + 324) " w52 c" ThemeHelper.COLOR_TEXT, "Ctrl")
        this.chkStepShift := g.AddCheckBox("x" (ox + 298) " y" (oy + 324) " w56 c" ThemeHelper.COLOR_TEXT, "Shift")
        this.chkStepAlt := g.AddCheckBox("x" (ox + 358) " y" (oy + 324) " w48 c" ThemeHelper.COLOR_TEXT, "Alt")

        g.AddText("x" (ox + 18) " y" (oy + 358) " w42 " muted, "Tecla:")
        this.edtStepKey := g.AddEdit("x" (ox + 62) " y" (oy + 354) " w125 h24 " surf)
        ThemeHelper.ApplyDarkControl(this.edtStepKey)
        this.btnCaptureStep := g.AddButton("x" (ox + 193) " y" (oy + 353) " w82 h26", "Capturar")
        this.btnCaptureStep.OnEvent("Click", (*) => this._CaptureSingleKeyInto(this.edtStepKey, this.btnCaptureStep))
        ThemeHelper.ApplyDarkButton(this.btnCaptureStep)

        this.ddlStepMouse := g.AddDropDownList("x" (ox + 62) " y" (oy + 354) " w212 Choose1 Hidden", ActionEditor.MOUSE_LABELS)
        ThemeHelper.ApplyDarkControl(this.ddlStepMouse)

        this.lblStepMs := g.AddText("x" (ox + 288) " y" (oy + 358) " w105 " muted, "Atraso após (ms):")
        this.edtStepMs := g.AddEdit("x" (ox + 398) " y" (oy + 354) " w68 h24 Number " surf, "100")
        ThemeHelper.ApplyDarkControl(this.edtStepMs)

        this.btnAddStep := g.AddButton("x" (ox + 478) " y" (oy + 353) " w110 h26", "+ Adicionar Passo")
        this.btnAddStep.OnEvent("Click", (*) => this._AddStep())
        ThemeHelper.ApplyDarkButton(this.btnAddStep)

        ; --- Widget Aba 4: Temporizador & Fade ---
        this.tabWidget.UseTab(4)
        g.AddText("x" (ox + 18) " y" (oy + 90) " w155 " muted, "Cooldown do botão:")
        this.edtCdVal := g.AddEdit("x" (ox + 178) " y" (oy + 86) " w80 h24 Number " surf, "0")
        this.edtCdVal.OnEvent("LoseFocus", (*) => this._SaveTimerFields())
        ThemeHelper.ApplyDarkControl(this.edtCdVal)
        this.ddlCdUnit := g.AddDropDownList("x" (ox + 264) " y" (oy + 86) " w105 Choose1", ["segundos", "minutos"])
        this.ddlCdUnit.OnEvent("Change", (*) => this._SaveTimerFields())
        ThemeHelper.ApplyDarkControl(this.ddlCdUnit)

        g.AddText("x" (ox + 18) " y" (oy + 132) " w155 " muted, "Modo de exibição:")
        this.ddlCdMode := g.AddDropDownList("x" (ox + 178) " y" (oy + 128) " w380 Choose1", ConfigManager.COOLDOWN_DISPLAY_LABELS)
        this.ddlCdMode.OnEvent("Change", (*) => this._SaveTimerFields())
        ThemeHelper.ApplyDarkControl(this.ddlCdMode)

        g.AddText("x" (ox + 18) " y" (oy + 174) " w155 " muted, "Duração do Fade (ms):")
        this.edtFadeMs := g.AddEdit("x" (ox + 178) " y" (oy + 170) " w90 h24 Number " surf, "300")
        this.edtFadeMs.OnEvent("LoseFocus", (*) => this._SaveTimerFields())
        ThemeHelper.ApplyDarkControl(this.edtFadeMs)

        g.SetFont("s8 " muted, "Segoe UI")
        this.lblCdDesc := g.AddText("x" (ox + 18) " y" (oy + 214) " w620 h54", "")
        g.SetFont("s9 c" ThemeHelper.COLOR_TEXT, "Segoe UI")

        this.btnTestTimer := g.AddButton("x" (ox + 18) " y" (oy + 278) " w240 h30", "▶ Testar Temporizador / Fade na Tela")
        this.btnTestTimer.OnEvent("Click", (*) => this._OnTestTimer())
        ThemeHelper.ApplyDarkButton(this.btnTestTimer)

        ; --- Widget Aba 5: Geral ---
        this.tabWidget.UseTab(5)
        g.AddText("x" (ox + 18) " y" (oy + 90) " w135 " muted, "Nome do Widget:")
        this.edtGenName := g.AddEdit("x" (ox + 158) " y" (oy + 86) " w340 h24 " surf)
        this.edtGenName.OnEvent("LoseFocus", (*) => this._SaveGeneralFields())
        ThemeHelper.ApplyDarkControl(this.edtGenName)

        this.chkGenEnabled := g.AddCheckBox("x" (ox + 158) " y" (oy + 126) " w220 Checked c" ThemeHelper.COLOR_TEXT, "Mapeamento ativado")
        this.chkGenEnabled.OnEvent("Click", (*) => this._SaveGeneralFields())

        g.AddText("x" (ox + 18) " y" (oy + 166) " w135 " muted, "Grupo:")
        this.ddlGenGroup := g.AddDropDownList("x" (ox + 158) " y" (oy + 162) " w260")
        this.ddlGenGroup.OnEvent("Change", (*) => this._OnGeneralGroupChanged())
        ThemeHelper.ApplyDarkControl(this.ddlGenGroup)

        this.btnGenDuplicate := g.AddButton("x" (ox + 18) " y" (oy + 224) " w150 h30", "Duplicar Widget")
        this.btnGenDuplicate.OnEvent("Click", (*) => this._InvokeCallback("onDuplicateWidget", this.currentMappingId))
        ThemeHelper.ApplyDarkButton(this.btnGenDuplicate)

        this.btnGenDelete := g.AddButton("x" (ox + 178) " y" (oy + 224) " w150 h30", "Excluir Widget")
        this.btnGenDelete.OnEvent("Click", (*) => this._InvokeCallback("onDeleteWidget", this.currentMappingId))
        ThemeHelper.ApplyDarkButton(this.btnGenDelete)

        this.tabWidget.UseTab()
    }

    Resize(x, y, w, h) {
        w := Max(560, Integer(w))
        h := Max(420, Integer(h))
        this.lblEmpty.Move(x + 20, y + 120, w - 40, 60)

        this.lblGrpHeader.Move(x, y, Max(240, w - 300), 22)
        this.lblGrpSub.Move(x, y + 22, Max(240, w - 300), 18)
        this.btnGrpToggleVis.Move(x + w - 290, y + 4, 152, 28)
        this.btnGrpSolo.Move(x + w - 132, y + 4, 132, 28)
        this.tabGroup.Move(x, y + 44, w, h - 44)

        this.lblWidHeader.Move(x, y, Max(240, w - 196), 22)
        this.lblWidSub.Move(x, y + 22, Max(240, w - 196), 18)
        this.btnWidToggleVis.Move(x + w - 180, y + 4, 180, 28)
        this.tabWidget.Move(x, y + 44, w, h - 44)
        this.lvSteps.Move(x + 18, y + 114, Max(480, w - 38), 165)
    }

    ; =========================================================================
    ; TROCA DE MODO (VAZIO / GRUPO / WIDGET)
    ; =========================================================================
    _SetVisibleGroup(ctrls, vis) {
        for c in ctrls {
            try c.Visible := vis
        }
    }

    ShowEmpty() {
        this.currentMode := "empty"
        this.currentGroupId := ""
        this.currentMappingId := ""
        this._SetVisibleGroup(this._groupCtrls, false)
        this._SetVisibleGroup(this._widgetCtrls, false)
        this._SetVisibleGroup(this._emptyCtrls, true)
    }

    ShowGroup(groupId) {
        grp := this.config.GetWidgetGroup(groupId)
        if !(grp is Map) {
            this.ShowEmpty()
            return
        }
        this.currentMode := "group"
        this.currentGroupId := groupId
        this.currentMappingId := ""

        this._SetVisibleGroup(this._emptyCtrls, false)
        this._SetVisibleGroup(this._widgetCtrls, false)
        this._SetVisibleGroup(this._groupCtrls, true)
        this._PopulateGroup(grp)
    }

    ShowWidget(mappingId) {
        m := this.config.FindMappingById(mappingId)
        if !(m is Map) {
            this.ShowEmpty()
            return
        }
        this.currentMode := "widget"
        this.currentMappingId := mappingId
        this.currentGroupId := ""

        this._SetVisibleGroup(this._emptyCtrls, false)
        this._SetVisibleGroup(this._groupCtrls, false)
        this._SetVisibleGroup(this._widgetCtrls, true)
        this._PopulateWidget(m)
    }

    SyncCurrentFromConfig() {
        if (this.currentMode = "group" && this.currentGroupId != "")
            this.ShowGroup(this.currentGroupId)
        else if (this.currentMode = "widget" && this.currentMappingId != "")
            this.ShowWidget(this.currentMappingId)
    }

    CloseSubDialogs() {
        if (this._activeHook) {
            try this._activeHook.Stop()
            this._activeHook := ""
        }
        if (this._styleDlg) {
            try this._styleDlg.Close()
            this._styleDlg := ""
        }
        if (this._overridesDlg) {
            try this._overridesDlg.Close()
            this._overridesDlg := ""
        }
    }

    ; =========================================================================
    ; POPULAÇÃO & AÇÕES DE GRUPO
    ; =========================================================================
    _PopulateGroup(grp) {
        this._loading := true
        wCount := (grp.Has("widgetIds") && grp["widgetIds"] is Array) ? grp["widgetIds"].Length : 0
        isVis := !!grp.Get("visible", 0)
        scale := Max(40, Min(200, Integer(grp.Get("scale", 100))))

        this.lblGrpHeader.Text := grp.Get("name", "Grupo")
        this.lblGrpSub.Text := wCount " widget(s) neste grupo • Escala " scale "%"
        this.btnGrpToggleVis.Text := isVis ? "Ocultar Grupo" : "Exibir Grupo na Tela"
        this.edtGrpName.Value := grp.Get("name", "")
        this.chkGrpVisible.Value := isVis ? 1 : 0
        this.chkGrpHotkeysEnabled.Value := grp.Get("hotkeysEnabled", 1) ? 1 : 0
        this.chkGrpDragTogether.Value := grp.Get("dragTogether", 1) ? 1 : 0
        this.sldGrpScale.Value := scale
        this.lblGrpScaleVal.Text := scale "%"
        this.edtGrpIcon.Value := grp.Get("icon", "")
        this._loading := false
    }

    _OnGroupRename() {
        if (this._loading || this.currentGroupId = "")
            return
        newName := Trim(this.edtGrpName.Value)
        if (newName = "")
            return
        if (this.config.RenameWidgetGroup(this.currentGroupId, newName)) {
            this.lblGrpHeader.Text := newName
            this._InvokeCallback("onTreeRefresh")
        }
    }

    _OnGroupToggleVisibleBtn() {
        if (this.currentGroupId = "" || !this.rotationMgr)
            return
        this.rotationMgr.ToggleGroupVisible(this.currentGroupId)
        this.SyncCurrentFromConfig()
        this._InvokeCallback("onTreeRefresh")
    }

    _OnGroupSoloBtn() {
        if (this.currentGroupId = "" || !this.rotationMgr)
            return
        this.rotationMgr.OpenGroup(this.currentGroupId, true)
        this.SyncCurrentFromConfig()
        this._InvokeCallback("onTreeRefresh")
    }

    _OnGroupVisibleChanged() {
        if (this._loading || this.currentGroupId = "" || !this.rotationMgr)
            return
        if (this.chkGrpVisible.Value)
            this.rotationMgr.OpenGroup(this.currentGroupId, false)
        else
            this.rotationMgr.CloseGroup(this.currentGroupId)
        this.SyncCurrentFromConfig()
        this._InvokeCallback("onTreeRefresh")
    }

    _OnGroupHotkeysEnabledChanged() {
        if (this._loading || this.currentGroupId = "")
            return
        enabled := !!this.chkGrpHotkeysEnabled.Value
        this.config.SetGroupHotkeysEnabled(this.currentGroupId, enabled)
        if (!enabled && this.executor)
            this.executor.ReleaseAll()
        this._InvokeCallback("onMappingUpdated")
        this._InvokeCallback("onTreeRefresh")
    }

    _OnGroupDragTogetherChanged() {
        if (this._loading || this.currentGroupId = "")
            return
        this.config.SetGroupDragTogether(this.currentGroupId, !!this.chkGrpDragTogether.Value)
    }

    _OnGroupScaleChanged() {
        if (this._loading || this.currentGroupId = "")
            return
        sc := Integer(this.sldGrpScale.Value)
        this.lblGrpScaleVal.Text := sc "%"
        if (this.rotationMgr)
            this.rotationMgr.SetGroupScale(this.currentGroupId, sc)
        else
            this.config.SetGroupScale(this.currentGroupId, sc)
        grp := this.config.GetWidgetGroup(this.currentGroupId)
        if (grp is Map) {
            wCount := (grp["widgetIds"] is Array) ? grp["widgetIds"].Length : 0
            this.lblGrpSub.Text := wCount " widget(s) neste grupo • Escala " sc "%"
        }
    }

    _OnGroupPickIcon() {
        if (this.currentGroupId = "")
            return
        startDir := DirExist(A_ScriptDir "\assets\icons\groups") ? (A_ScriptDir "\assets\icons\groups") : (DirExist(A_ScriptDir "\assets") ? (A_ScriptDir "\assets") : "")
        p := FileSelect(3, startDir, "Escolher ícone do Grupo", "Imagens (*.png; *.jpg; *.jpeg; *.ico; *.bmp)")
        if (p != "") {
            this.config.SetGroupIcon(this.currentGroupId, p)
            this.edtGrpIcon.Value := p
            this._InvokeCallback("onTreeRefresh")
        }
    }

    _OnGroupClearIcon() {
        if (this.currentGroupId = "")
            return
        this.config.SetGroupIcon(this.currentGroupId, "")
        this.edtGrpIcon.Value := ""
        this._InvokeCallback("onTreeRefresh")
    }

    _OnGroupNudge(dirX, dirY) {
        if (this.currentGroupId = "" || !this.rotationMgr)
            return
        step := Max(1, Integer(this.edtGrpMoveStep.Value != "" ? this.edtGrpMoveStep.Value : 20))
        this.rotationMgr.MoveGroupByDelta(this.currentGroupId, dirX * step, dirY * step, true)
    }

    _OnGroupAlignGrid() {
        if (this.currentGroupId = "" || !this.rotationMgr)
            return
        this.rotationMgr.AlignGroupToGrid(this.currentGroupId)
    }

    ; =========================================================================
    ; POPULAÇÃO & AÇÕES DE WIDGET
    ; =========================================================================
    _PopulateWidget(m) {
        this._loading := true
        act := m.Has("action") ? m["action"] : ConfigManager.CreateDefaultAction()
        m["action"] := act
        mid := m.Get("id", "")
        isOpen := (this.rotationMgr && this.rotationMgr.IsWindowOpen(mid))

        gid := this.config.FindWidgetGroupId(mid)
        grp := (gid != "") ? this.config.GetWidgetGroup(gid) : ""
        grpSuffix := (grp is Map) ? (" • Grupo: " grp["name"]) : " • Sem Grupo"

        this.lblWidHeader.Text := m.Get("name", "Widget")
        this.lblWidSub.Text := m.Get("backend", "") ": " m.Get("inputId", "") grpSuffix
        this.btnWidToggleVis.Text := isOpen ? "Ocultar da Tela" : "Exibir na Tela"

        ; Aba 1: Exibição
        this.chkWidSync.Value := act.Get("syncRotation", 0) ? 1 : 0
        shapeCode := ConfigManager.NormalizeShape(act.Get("widgetShape", "circle"))
        shapeIdx := 1
        for i, code in ConfigManager.SHAPE_CODES {
            if (code = shapeCode) {
                shapeIdx := i
                break
            }
        }
        this.ddlWidShape.Choose(shapeIdx)
        this.ddlWidOrient.Choose(StrLower(act.Get("rotationOrientation", "vertical")) = "horizontal" ? 2 : 1)

        legSize := Max(22, Min(240, Integer(act.Get("rotationCircleSize", 50))))
        bw := act.Has("widgetWidth") ? Max(22, Min(240, Integer(act["widgetWidth"]))) : legSize
        bh := act.Has("widgetHeight") ? Max(22, Min(240, Integer(act["widgetHeight"]))) : legSize
        if (bw = 50 && bh = 50 && legSize != 50 && !act.Get("_dimExplicit", 0)) {
            bw := legSize
            bh := legSize
        }
        this.sldWidW.Value := bw
        this.edtWidW.Value := String(bw)
        this.sldWidH.Value := bh
        this.edtWidH.Value := String(bh)
        this.chkWidLockRatio.Value := act.Get("widgetLockRatio", 1) ? 1 : 0

        op := Max(10, Min(100, Integer(act.Get("widgetOpacity", 50))))
        this.sldWidOpacity.Value := op
        this.lblWidOpacityVal.Text := op "%"

        this.edtWidText.Value := act.Get("circleText", "")
        this.edtWidIcon.Value := m.Get("widgetIcon", "")

        pos := this.config.GetRotationWindowPos(mid)
        if (isOpen) {
            b := this.rotationMgr.GetWindow(mid).GetBounds()
            this.edtWidPosX.Value := String(b.x)
            this.edtWidPosY.Value := String(b.y)
        } else if (pos is Map) {
            this.edtWidPosX.Value := String(pos["x"])
            this.edtWidPosY.Value := String(pos["y"])
        } else {
            this.edtWidPosX.Value := "80"
            this.edtWidPosY.Value := "80"
        }

        ; Aba 2: Ação / Gatilho
        this.edtWidSignal.Value := m.Get("deviceName", "") " (" m.Get("backend", "") ": " m.Get("inputId", "") ")"
        kbdTrigTxt := ConfigManager.FormatKeyboardTrigger(m)
        this.edtWidKbdTrigger.Value := (kbdTrigTxt != "") ? kbdTrigTxt : "(Nenhum)"
        t := act.Get("type", "key")
        typeIdx := (t = "combo") ? 2 : ((t = "mouse") ? 3 : ((t = "macro") ? 4 : 1))
        this.ddlActType.Choose(typeIdx)

        mods := act.Get("modifiers", [])
        this.chkActCtrl.Value := this._HasInArr(mods, "Ctrl") ? 1 : 0
        this.chkActShift.Value := this._HasInArr(mods, "Shift") ? 1 : 0
        this.chkActAlt.Value := this._HasInArr(mods, "Alt") ? 1 : 0
        this.chkActWin.Value := this._HasInArr(mods, "Win") ? 1 : 0
        this.edtActKey.Value := act.Get("key", "")

        mBtn := act.Get("mouseButton", "LButton")
        mIdx := 1
        for i, code in ActionEditor.MOUSE_CODES {
            if (code = mBtn) {
                mIdx := i
                break
            }
        }
        this.ddlActMouse.Choose(mIdx)

        mode := act.Get("triggerMode", "hold")
        this.ddlActMode.Choose(mode = "tap" ? 2 : (mode = "toggle" ? 3 : (mode = "turbo" ? 4 : 1)))
        this.edtActTurbo.Value := String(act.Get("turboMs", 120))
        this._UpdateActionTypeVisibility()

        ; Aba 3: Macro / Passos
        this.ddlMacroMode.Choose(ActionEditor._MacroModeToIdx(act.Get("triggerMode", "step_cycle")))
        this._RefreshStepsList(act)
        this._UpdateStepBuilderUI()

        ; Aba 4: Temporizador & Fade
        cdSec := Max(0, Integer(act.Get("cooldownSec", 0)))
        if (cdSec >= 60 && Mod(cdSec, 60) = 0) {
            this.edtCdVal.Value := String(cdSec // 60)
            this.ddlCdUnit.Choose(2)
        } else {
            this.edtCdVal.Value := String(cdSec)
            this.ddlCdUnit.Choose(1)
        }
        cdMode := ConfigManager.NormalizeCooldownDisplayMode(act.Get("cooldownDisplayMode", "always"))
        cdIdx := 1
        for i, code in ConfigManager.COOLDOWN_DISPLAY_MODES {
            if (code = cdMode) {
                cdIdx := i
                break
            }
        }
        this.ddlCdMode.Choose(cdIdx)
        this.edtFadeMs.Value := String(Max(0, Min(2000, Integer(act.Get("fadeDurationMs", 300)))))
        this._UpdateCooldownModeDesc()

        ; Aba 5: Geral
        this.edtGenName.Value := m.Get("name", "")
        this.chkGenEnabled.Value := m.Get("enabled", 1) ? 1 : 0
        this._PopulateGeneralGroupDropdown(gid)

        this._loading := false
    }

    _PopulateGeneralGroupDropdown(selectedGid) {
        this.ddlGenGroup.Delete()
        this._genGroupIds := [""]
        labels := ["(Sem Grupo)"]
        selIdx := 1
        for grp in this.config.ListWidgetGroups() {
            if !(grp is Map)
                continue
            this._genGroupIds.Push(grp["id"])
            labels.Push(grp["name"])
            if (grp["id"] = selectedGid)
                selIdx := labels.Length
        }
        this.ddlGenGroup.Add(labels)
        this.ddlGenGroup.Choose(selIdx)
    }

    _GetCurrentMapping() {
        if (this.currentMappingId = "")
            return ""
        return this.config.FindMappingById(this.currentMappingId)
    }

    _PersistAndSyncWidget(refreshTree := false) {
        this.config.SaveProfile()
        if (this.rotationMgr)
            this.rotationMgr.SyncAllFromConfig()
        this._InvokeCallback("onMappingUpdated")
        if (refreshTree)
            this._InvokeCallback("onTreeRefresh")
    }

    _OnWidgetToggleVisibleBtn() {
        if (this.currentMappingId = "" || !this.rotationMgr)
            return
        this.rotationMgr.ToggleWindow(this.currentMappingId)
        this.SyncCurrentFromConfig()
        this._InvokeCallback("onTreeRefresh")
    }

    _OnWidthSliderChanged() {
        if (this._loading)
            return
        w := Max(22, Min(240, Integer(this.sldWidW.Value)))
        this._loading := true
        this.edtWidW.Value := String(w)
        if (this.chkWidLockRatio.Value) {
            this.sldWidH.Value := w
            this.edtWidH.Value := String(w)
        }
        this._loading := false
        this._SaveDisplayFields()
    }

    _OnWidthEditChanged() {
        if (this._loading)
            return
        w := Max(22, Min(240, Integer(this.edtWidW.Value != "" ? this.edtWidW.Value : 50)))
        this._loading := true
        this.sldWidW.Value := w
        this.edtWidW.Value := String(w)
        if (this.chkWidLockRatio.Value) {
            this.sldWidH.Value := w
            this.edtWidH.Value := String(w)
        }
        this._loading := false
        this._SaveDisplayFields()
    }

    _OnHeightSliderChanged() {
        if (this._loading)
            return
        h := Max(22, Min(240, Integer(this.sldWidH.Value)))
        this._loading := true
        this.edtWidH.Value := String(h)
        if (this.chkWidLockRatio.Value) {
            this.sldWidW.Value := h
            this.edtWidW.Value := String(h)
        }
        this._loading := false
        this._SaveDisplayFields()
    }

    _OnHeightEditChanged() {
        if (this._loading)
            return
        h := Max(22, Min(240, Integer(this.edtWidH.Value != "" ? this.edtWidH.Value : 50)))
        this._loading := true
        this.sldWidH.Value := h
        this.edtWidH.Value := String(h)
        if (this.chkWidLockRatio.Value) {
            this.sldWidW.Value := h
            this.edtWidW.Value := String(h)
        }
        this._loading := false
        this._SaveDisplayFields()
    }

    _OnOpacityChanged() {
        if (this._loading)
            return
        op := Max(10, Min(100, Integer(this.sldWidOpacity.Value)))
        this.lblWidOpacityVal.Text := op "%"
        this._SaveDisplayFields()
    }

    _SaveDisplayFields() {
        if (this._loading)
            return
        m := this._GetCurrentMapping()
        if !(m is Map)
            return
        act := m["action"]
        act["syncRotation"] := this.chkWidSync.Value ? 1 : 0
        shIdx := Max(1, Min(ConfigManager.SHAPE_CODES.Length, this.ddlWidShape.Value))
        act["widgetShape"] := ConfigManager.SHAPE_CODES[shIdx]
        act["rotationOrientation"] := (this.ddlWidOrient.Value = 2) ? "horizontal" : "vertical"

        w := Max(22, Min(240, Integer(this.sldWidW.Value)))
        h := Max(22, Min(240, Integer(this.sldWidH.Value)))
        act["widgetWidth"] := w
        act["widgetHeight"] := h
        act["rotationCircleSize"] := Max(22, Min(100, Integer(Round((w + h) / 2.0))))
        act["_dimExplicit"] := 1
        act["widgetLockRatio"] := this.chkWidLockRatio.Value ? 1 : 0
        act["widgetOpacity"] := Max(10, Min(100, Integer(this.sldWidOpacity.Value)))
        act["circleText"] := Trim(this.edtWidText.Value)

        this._PersistAndSyncWidget(false)
    }

    _OpenWidgetStyleDialog() {
        m := this._GetCurrentMapping()
        if !(m is Map)
            return
        if (this._styleDlg)
            this._styleDlg.Close()
        act := m["action"]
        this._styleDlg := StepStyleDialog(
            this.parentGui.Hwnd,
            1,
            act,
            (styleMap) => this._OnWidgetStyleSaved(styleMap)
        )
        this._styleDlg.Show()
    }

    _OnWidgetStyleSaved(styleMap) {
        this._styleDlg := ""
        m := this._GetCurrentMapping()
        if !(m is Map)
            return
        act := m["action"]
        act["circleText"] := styleMap.Get("circleText", "")
        act["circleColor"] := styleMap.Get("circleColor", "")
        act["circleActiveColor"] := styleMap.Get("circleActiveColor", "")
        act["circleTextColor"] := styleMap.Get("circleTextColor", "")
        act["circleImage"] := styleMap.Get("circleImage", "")
        act["circleImageFit"] := styleMap.Get("circleImageFit", "cover")
        if (styleMap.Get("circleShape", "") != "")
            act["widgetShape"] := styleMap["circleShape"]
        this.edtWidText.Value := act["circleText"]
        this._PersistAndSyncWidget(false)
    }

    _OnWidgetPickIcon() {
        if (this.currentMappingId = "")
            return
        startDir := DirExist(A_ScriptDir "\assets\icons\widgets") ? (A_ScriptDir "\assets\icons\widgets") : (DirExist(A_ScriptDir "\assets") ? (A_ScriptDir "\assets") : "")
        p := FileSelect(3, startDir, "Escolher ícone do Widget", "Imagens (*.png; *.jpg; *.jpeg; *.ico; *.bmp)")
        if (p != "") {
            this.config.SetWidgetIcon(this.currentMappingId, p)
            this.edtWidIcon.Value := p
            this._InvokeCallback("onTreeRefresh")
        }
    }

    _OnWidgetClearIcon() {
        if (this.currentMappingId = "")
            return
        this.config.SetWidgetIcon(this.currentMappingId, "")
        this.edtWidIcon.Value := ""
        this._InvokeCallback("onTreeRefresh")
    }

    _OnWidgetMovePos() {
        if (this.currentMappingId = "")
            return
        x := Integer(this.edtWidPosX.Value != "" ? this.edtWidPosX.Value : 80)
        y := Integer(this.edtWidPosY.Value != "" ? this.edtWidPosY.Value : 80)
        this.config.SetRotationWindowPos(this.currentMappingId, x, y)
        if (this.rotationMgr && this.rotationMgr.IsWindowOpen(this.currentMappingId))
            this.rotationMgr.GetWindow(this.currentMappingId).MoveTo(x, y, true)
    }

    _OnWidgetAlignGrid() {
        if (this.currentMappingId = "" || !this.rotationMgr)
            return
        if (this.rotationMgr.IsWindowOpen(this.currentMappingId)) {
            w := this.rotationMgr.GetWindow(this.currentMappingId)
            b := w.GetBounds()
            gs := this.config.GetGridSize()
            snapped := RotationManager.ComputeSnappedPos(b.x, b.y, b.w, b.h, [], gs, gs)
            w.MoveTo(snapped.x, snapped.y, true)
            this.edtWidPosX.Value := String(snapped.x)
            this.edtWidPosY.Value := String(snapped.y)
        }
    }

    ; =========================================================================
    ; ABA 2: AÇÃO / GATILHO
    ; =========================================================================
    _UpdateActionTypeVisibility() {
        tIdx := this.ddlActType.Value
        isKey := (tIdx = 1)
        isCombo := (tIdx = 2)
        isMouse := (tIdx = 3)
        isMacro := (tIdx = 4)

        this.lblActMods.Visible := isCombo
        this.chkActCtrl.Visible := isCombo
        this.chkActShift.Visible := isCombo
        this.chkActAlt.Visible := isCombo
        this.chkActWin.Visible := isCombo

        this.lblActKey.Visible := (isKey || isCombo)
        this.edtActKey.Visible := (isKey || isCombo)
        this.btnActCapture.Visible := (isKey || isCombo)
        this.lblActCommon.Visible := isKey
        this.ddlActCommon.Visible := isKey

        this.lblActMouse.Visible := isMouse
        this.ddlActMouse.Visible := isMouse

        this.lblActMode.Visible := !isMacro
        this.ddlActMode.Visible := !isMacro
        this.lblActTurbo.Visible := !isMacro
        this.edtActTurbo.Visible := !isMacro
        this.edtActTurbo.Enabled := (!isMacro && this.ddlActMode.Value = 4)
        this.lblActMacroHint.Visible := isMacro
    }

    _OnActionTypeChanged() {
        this._UpdateActionTypeVisibility()
        if (!this._loading)
            this._SaveActionFields()
    }

    _OnApplyCommonKey() {
        if (this._loading)
            return
        k := this.ddlActCommon.Text
        if (k != "") {
            this.edtActKey.Value := k
            this._SaveActionFields()
        }
    }

    _OnDetachControl() {
        m := this._GetCurrentMapping()
        if !(m is Map)
            return
        m["backend"] := "Widget"
        m["deviceId"] := "WIDGET"
        m["deviceName"] := "Widget (Tela / Teclado)"
        m["inputId"] := "HUD_" A_TickCount "_" Random(100, 999)
        m["inputLabel"] := "Somente Tela/Teclado"
        this.SyncCurrentFromConfig()
        this._PersistAndSyncWidget(true)
    }

    _OnCaptureKeyboardTrigger() {
        if (this.currentMappingId = "")
            return
        if (this._activeHook) {
            try this._activeHook.Stop()
            this._activeHook := ""
        }
        oldText := this.btnWidCaptureKbdTrigger.Text
        this.btnWidCaptureKbdTrigger.Text := "Aperte a tecla..."
        this.btnWidCaptureKbdTrigger.Enabled := false

        ih := InputHook("T6")
        ih.VisibleNonText := false
        ih.KeyOpt("{All}", "E")
        ih.KeyOpt("{LCtrl}{RCtrl}{LShift}{RShift}{LAlt}{RAlt}{LWin}{RWin}", "-E")
        this._activeHook := ih
        ih.Start()
        ih.Wait()
        this._activeHook := ""

        this.btnWidCaptureKbdTrigger.Text := oldText
        this.btnWidCaptureKbdTrigger.Enabled := true

        if (ih.EndReason = "EndKey" && ih.EndKey != "" && ih.EndKey != "Escape") {
            endMods := ih.EndMods
            mods := []
            if InStr(endMods, "^")
                mods.Push("Ctrl")
            if InStr(endMods, "+")
                mods.Push("Shift")
            if InStr(endMods, "!")
                mods.Push("Alt")
            if InStr(endMods, "#")
                mods.Push("Win")
            this.config.SetWidgetKeyboardTrigger(this.currentMappingId, ih.EndKey, mods)
            m := this._GetCurrentMapping()
            kbdTrigTxt := ConfigManager.FormatKeyboardTrigger(m)
            this.edtWidKbdTrigger.Value := (kbdTrigTxt != "") ? kbdTrigTxt : "(Nenhum)"
            this._PersistAndSyncWidget(true)
        }
    }

    _OnKeyboardTriggerEditChanged() {
        if (this._loading || this.currentMappingId = "")
            return
        raw := Trim(this.edtWidKbdTrigger.Value)
        if (raw = "" || StrLower(raw) = "(nenhum)") {
            this.config.ClearWidgetKeyboardTrigger(this.currentMappingId)
            this.edtWidKbdTrigger.Value := "(Nenhum)"
            this._PersistAndSyncWidget(true)
            return
        }
        parsed := InspectorPanel.ParseKeyboardTriggerText(raw)
        if (parsed.key != "") {
            this.config.SetWidgetKeyboardTrigger(this.currentMappingId, parsed.key, parsed.modifiers)
            m := this._GetCurrentMapping()
            kbdTrigTxt := ConfigManager.FormatKeyboardTrigger(m)
            this.edtWidKbdTrigger.Value := (kbdTrigTxt != "") ? kbdTrigTxt : "(Nenhum)"
            this._PersistAndSyncWidget(true)
        }
    }

    static ParseKeyboardTriggerText(rawText) {
        clean := Trim(String(rawText))
        if (clean = "" || StrLower(clean) = "(nenhum)")
            return { key: "", modifiers: [] }
        parts := StrSplit(clean, "+")
        mods := []
        seen := Map()
        mainKey := ""
        for idx, part in parts {
            p := Trim(part)
            if (p = "")
                continue
            low := StrLower(p)
            if (idx < parts.Length) {
                if (low = "ctrl" || low = "control") && !seen.Has("Ctrl") {
                    seen["Ctrl"] := true
                    mods.Push("Ctrl")
                    continue
                }
                if (low = "shift") && !seen.Has("Shift") {
                    seen["Shift"] := true
                    mods.Push("Shift")
                    continue
                }
                if (low = "alt") && !seen.Has("Alt") {
                    seen["Alt"] := true
                    mods.Push("Alt")
                    continue
                }
                if (low = "win") && !seen.Has("Win") {
                    seen["Win"] := true
                    mods.Push("Win")
                    continue
                }
            }
            mainKey := KeyboardSync.NormalizeKeyName(p)
        }
        return { key: mainKey, modifiers: mods }
    }

    _OnClearKeyboardTrigger() {
        if (this.currentMappingId = "")
            return
        this.config.ClearWidgetKeyboardTrigger(this.currentMappingId)
        this.edtWidKbdTrigger.Value := "(Nenhum)"
        this._PersistAndSyncWidget(true)
    }

    _SaveActionFields() {
        if (this._loading)
            return
        m := this._GetCurrentMapping()
        if !(m is Map)
            return
        act := m["action"]
        tIdx := this.ddlActType.Value
        if (tIdx = 1) {
            act["type"] := "key"
            act["key"] := Trim(this.edtActKey.Value)
            act["modifiers"] := []
        } else if (tIdx = 2) {
            act["type"] := "combo"
            act["key"] := Trim(this.edtActKey.Value)
            mods := []
            if (this.chkActCtrl.Value)
                mods.Push("Ctrl")
            if (this.chkActShift.Value)
                mods.Push("Shift")
            if (this.chkActAlt.Value)
                mods.Push("Alt")
            if (this.chkActWin.Value)
                mods.Push("Win")
            act["modifiers"] := mods
        } else if (tIdx = 3) {
            act["type"] := "mouse"
            mIdx := Max(1, Min(ActionEditor.MOUSE_CODES.Length, this.ddlActMouse.Value))
            act["mouseButton"] := ActionEditor.MOUSE_CODES[mIdx]
        } else {
            act["type"] := "macro"
            act["triggerMode"] := ActionEditor._IdxToMacroMode(this.ddlMacroMode.Value)
        }

        if (tIdx != 4) {
            modes := ["hold", "tap", "toggle", "turbo"]
            act["triggerMode"] := modes[Max(1, Min(4, this.ddlActMode.Value))]
            act["turboMs"] := Max(20, Integer(this.edtActTurbo.Value != "" ? this.edtActTurbo.Value : 120))
            this.edtActTurbo.Enabled := (this.ddlActMode.Value = 4)
        }

        this._PersistAndSyncWidget(true)
    }

    _CaptureActionKey() {
        this._CaptureSingleKeyInto(this.edtActKey, this.btnActCapture, true)
    }

    _CaptureSingleKeyInto(targetEdit, targetBtn, saveAction := false) {
        if (this._activeHook) {
            try this._activeHook.Stop()
            this._activeHook := ""
        }
        oldText := targetBtn.Text
        targetBtn.Text := "Aperte a tecla..."
        targetBtn.Enabled := false

        ih := InputHook("T5")
        ih.VisibleNonText := false
        ih.KeyOpt("{All}", "E")
        ih.KeyOpt("{LCtrl}{RCtrl}{LShift}{RShift}{LAlt}{RAlt}{LWin}{RWin}", "-E")
        this._activeHook := ih
        ih.Start()
        ih.Wait()
        this._activeHook := ""

        targetBtn.Text := oldText
        targetBtn.Enabled := true
        if (ih.EndReason = "EndKey" && ih.EndKey != "" && ih.EndKey != "Escape") {
            targetEdit.Value := ih.EndKey
            if (saveAction)
                this._SaveActionFields()
        }
    }

    ; =========================================================================
    ; ABA 3: MACRO / PASSOS
    ; =========================================================================
    _RefreshStepsList(act) {
        this.lvSteps.Delete()
        steps := act.Get("steps", [])
        if !(steps is Array)
            return
        for idx, s in steps {
            kind := s.Get("kind", "tap")
            delayMs := s.Has("delayAfterMs") ? s["delayAfterMs"] : s.Get("ms", 0)
            switch kind {
                case "wait":
                    this.lvSteps.Add(, idx, "Aguardar", "—", s.Get("ms", 100) " ms")
                case "mouse":
                    info := delayMs " ms" this._FormatStepMeta(s)
                    this.lvSteps.Add(, idx, "Clique Mouse", ConfigManager.MouseFriendlyName(s.Get("mouseButton", "LButton")), info)
                default:
                    lbl := (kind = "keydown") ? "Segurar" : ((kind = "keyup") ? "Soltar" : "Clicar Tecla")
                    info := delayMs " ms" this._FormatStepMeta(s)
                    this.lvSteps.Add(, idx, lbl, ConfigManager._FormatStepCombo(s), info)
            }
        }
    }

    _FormatStepMeta(step) {
        out := ""
        if (Trim(step.Get("circleText", "")) != "")
            out .= " | Txt: " Trim(step["circleText"])
        if (Trim(step.Get("circleImage", "")) != "")
            out .= " | Foto"
        cd := ConfigManager.FormatCooldownShort(step.Get("cooldownSec", 0))
        if (cd != "")
            out .= " | CD " cd
        ovs := step.Get("overrides", [])
        if (ovs is Array && ovs.Length > 0)
            out .= " | Trocas: " ovs.Length
        return out
    }

    _UpdateStepBuilderUI() {
        idx := this.ddlStepKind.Value
        isWait := (idx = 2)
        isMouse := (idx = 5)
        isKey := (!isWait && !isMouse)
        this.chkStepCtrl.Visible := isKey
        this.chkStepShift.Visible := isKey
        this.chkStepAlt.Visible := isKey
        this.edtStepKey.Visible := isKey
        this.btnCaptureStep.Visible := isKey
        this.ddlStepMouse.Visible := isMouse
        this.lblStepMs.Text := isWait ? "Duração (ms):" : "Atraso após (ms):"
    }

    _OnMacroModeChanged() {
        if (this._loading)
            return
        m := this._GetCurrentMapping()
        if !(m is Map)
            return
        m["action"]["type"] := "macro"
        m["action"]["triggerMode"] := ActionEditor._IdxToMacroMode(this.ddlMacroMode.Value)
        this._loading := true
        this.ddlActType.Choose(4)
        this._UpdateActionTypeVisibility()
        this._loading := false
        this._PersistAndSyncWidget(true)
    }

    _AddStep() {
        m := this._GetCurrentMapping()
        if !(m is Map)
            return
        act := m["action"]
        if !act.Has("steps") || !(act["steps"] is Array)
            act["steps"] := []
        kindIdx := this.ddlStepKind.Value
        ms := Max(0, Integer(this.edtStepMs.Value != "" ? this.edtStepMs.Value : 100))

        if (kindIdx = 2) {
            act["steps"].Push(Map("kind", "wait", "ms", Max(10, ms)))
        } else if (kindIdx = 5) {
            mIdx := Max(1, Min(ActionEditor.MOUSE_CODES.Length, this.ddlStepMouse.Value))
            act["steps"].Push(Map("kind", "mouse", "mouseButton", ActionEditor.MOUSE_CODES[mIdx], "holdMs", 30, "delayAfterMs", ms))
        } else {
            k := Trim(this.edtStepKey.Value)
            if (k = "")
                return
            mods := []
            if (this.chkStepCtrl.Value)
                mods.Push("Ctrl")
            if (this.chkStepShift.Value)
                mods.Push("Shift")
            if (this.chkStepAlt.Value)
                mods.Push("Alt")
            kCode := (kindIdx = 3) ? "keydown" : ((kindIdx = 4) ? "keyup" : "tap")
            act["steps"].Push(Map("kind", kCode, "key", k, "modifiers", mods, "holdMs", 35, "delayAfterMs", ms))
        }
        act["type"] := "macro"
        act["triggerMode"] := ActionEditor._IdxToMacroMode(this.ddlMacroMode.Value)
        this._RefreshStepsList(act)
        this._PersistAndSyncWidget(true)
    }

    _MoveStep(delta) {
        m := this._GetCurrentMapping()
        if !(m is Map)
            return
        steps := m["action"].Get("steps", [])
        row := this.lvSteps.GetNext(0, "Focused")
        target := row + delta
        if (row < 1 || target < 1 || target > steps.Length)
            return
        tmp := steps[row]
        steps[row] := steps[target]
        steps[target] := tmp
        this._RefreshStepsList(m["action"])
        this.lvSteps.Modify(target, "Select Focus")
        this._PersistAndSyncWidget(true)
    }

    _RemoveStep() {
        m := this._GetCurrentMapping()
        if !(m is Map)
            return
        steps := m["action"].Get("steps", [])
        row := this.lvSteps.GetNext(0, "Focused")
        if (row >= 1 && row <= steps.Length) {
            steps.RemoveAt(row)
            this._RefreshStepsList(m["action"])
            this._PersistAndSyncWidget(true)
        }
    }

    _ClearSteps() {
        m := this._GetCurrentMapping()
        if !(m is Map)
            return
        m["action"]["steps"] := []
        this._RefreshStepsList(m["action"])
        this._PersistAndSyncWidget(true)
    }

    ApplyDelayToAllSteps(msValue) {
        m := this._GetCurrentMapping()
        if !(m is Map)
            return 0
        act := m["action"]
        steps := act.Get("steps", [])
        if !(steps is Array) || steps.Length = 0
            return 0

        ms := Max(0, Integer(msValue))
        updated := 0
        for s in steps {
            if !(s is Map)
                continue
            if (s.Get("kind", "tap") = "wait") {
                s["ms"] := Max(10, ms)
            } else {
                s["delayAfterMs"] := ms
                if (s.Has("ms"))
                    s.Delete("ms")
            }
            updated += 1
        }
        this.edtStepMs.Value := String(ms)
        this._RefreshStepsList(act)
        this._PersistAndSyncWidget(true)
        return updated
    }

    _OnBulkChangeStepDelays() {
        m := this._GetCurrentMapping()
        if !(m is Map)
            return
        steps := m["action"].Get("steps", [])
        if !(steps is Array) || steps.Length = 0 {
            MsgBox("Adicione pelo menos um passo na macro antes de alterar os atrasos.", "Trocar Todos os Atrasos", "Iconi")
            return
        }
        defaultVal := Trim(this.edtStepMs.Value)
        if (defaultVal = "")
            defaultVal := "100"
        ib := InputBox(
            "Digite o novo valor de atraso (em ms) para aplicar em todos os " steps.Length " passos desta macro:",
            "Trocar Todos os Atrasos (ms)",
            "w360 h135",
            defaultVal
        )
        if (ib.Result != "OK")
            return
        raw := Trim(ib.Value)
        if !RegExMatch(raw, "^\d+$") {
            MsgBox("Informe um número inteiro válido em milissegundos (ex: 50, 100, 250).", "Valor inválido", "Icon!")
            return
        }
        this.ApplyDelayToAllSteps(Integer(raw))
    }

    _OpenSelectedStepStyle() {
        m := this._GetCurrentMapping()
        if !(m is Map)
            return
        steps := m["action"].Get("steps", [])
        row := this.lvSteps.GetNext(0, "Focused")
        if (row < 1 || row > steps.Length)
            return
        if (this._styleDlg)
            this._styleDlg.Close()
        captured := row
        this._styleDlg := StepStyleDialog(
            this.parentGui.Hwnd,
            row,
            steps[row],
            (styleMap) => this._OnStepStyleSaved(captured, styleMap)
        )
        this._styleDlg.Show()
    }

    _OnStepStyleSaved(row, styleMap) {
        this._styleDlg := ""
        m := this._GetCurrentMapping()
        if !(m is Map)
            return
        steps := m["action"].Get("steps", [])
        if (row < 1 || row > steps.Length)
            return
        s := steps[row]
        for k, v in styleMap
            s[k] := v
        this._RefreshStepsList(m["action"])
        this._PersistAndSyncWidget(false)
    }

    _OpenSelectedStepOverrides() {
        m := this._GetCurrentMapping()
        if !(m is Map)
            return
        steps := m["action"].Get("steps", [])
        row := this.lvSteps.GetNext(0, "Focused")
        if (row < 1 || row > steps.Length)
            return
        if (this._overridesDlg)
            this._overridesDlg.Close()
        captured := row
        this._overridesDlg := StepOverridesDialog(
            this.parentGui.Hwnd,
            this.config,
            m.Get("id", ""),
            row,
            steps[row].Get("overrides", []),
            (newOvs) => this._OnStepOverridesSaved(captured, newOvs)
        )
        this._overridesDlg.Show()
    }

    _OnStepOverridesSaved(row, newOvs) {
        this._overridesDlg := ""
        m := this._GetCurrentMapping()
        if !(m is Map)
            return
        steps := m["action"].Get("steps", [])
        if (row < 1 || row > steps.Length)
            return
        steps[row]["overrides"] := newOvs
        this._RefreshStepsList(m["action"])
        this._PersistAndSyncWidget(false)
    }

    ; =========================================================================
    ; ABA 4: TEMPORIZADOR & FADE
    ; =========================================================================
    _UpdateCooldownModeDesc() {
        idx := Max(1, Min(ConfigManager.COOLDOWN_DISPLAY_MODES.Length, this.ddlCdMode.Value))
        code := ConfigManager.COOLDOWN_DISPLAY_MODES[idx]
        if (code = "only_when_ready")
            this.lblCdDesc.Text := "O widget só aparece na tela quando o temporizador está zerado (pronto). Ao acionar, ele some imediatamente e volta em fade quando o tempo acaba."
        else if (code = "fade_in_during_cd")
            this.lblCdDesc.Text := "Ao acionar, o widget some e vai reaparecendo gradualmente em fade enquanto o cooldown carrega, exibindo também a contagem regressiva de segundos."
        else
            this.lblCdDesc.Text := "O widget permanece sempre visível na tela e mostra a contagem regressiva com barra/arco de recarga durante o cooldown."
    }

    _SaveTimerFields() {
        this._UpdateCooldownModeDesc()
        if (this._loading)
            return
        m := this._GetCurrentMapping()
        if !(m is Map)
            return
        act := m["action"]
        raw := Max(0, Integer(this.edtCdVal.Value != "" ? this.edtCdVal.Value : 0))
        act["cooldownSec"] := (this.ddlCdUnit.Value = 2) ? (raw * 60) : raw
        mIdx := Max(1, Min(ConfigManager.COOLDOWN_DISPLAY_MODES.Length, this.ddlCdMode.Value))
        act["cooldownDisplayMode"] := ConfigManager.COOLDOWN_DISPLAY_MODES[mIdx]
        act["fadeDurationMs"] := Max(0, Min(2000, Integer(this.edtFadeMs.Value != "" ? this.edtFadeMs.Value : 300)))
        this._PersistAndSyncWidget(true)
    }

    _OnTestTimer() {
        m := this._GetCurrentMapping()
        if !(m is Map) || !this.rotationMgr
            return
        this._SaveTimerFields()
        mid := m["id"]
        if (!this.rotationMgr.IsWindowOpen(mid))
            this.rotationMgr.OpenWindow(mid, "", "", true)
        w := this.rotationMgr.GetWindow(mid)
        if (w) {
            cdSec := Max(3, Min(15, Integer(m["action"].Get("cooldownSec", 0))))
            w.StartVisualCooldownPreview(cdSec)
        }
    }

    ; =========================================================================
    ; ABA 5: GERAL
    ; =========================================================================
    _SaveGeneralFields() {
        if (this._loading)
            return
        m := this._GetCurrentMapping()
        if !(m is Map)
            return
        nm := Trim(this.edtGenName.Value)
        if (nm != "") {
            m["name"] := nm
            this.lblWidHeader.Text := nm
        }
        m["enabled"] := this.chkGenEnabled.Value ? 1 : 0
        this._PersistAndSyncWidget(true)
    }

    _OnGeneralGroupChanged() {
        if (this._loading || this.currentMappingId = "")
            return
        idx := this.ddlGenGroup.Value
        if (idx < 1 || idx > this._genGroupIds.Length)
            return
        targetGid := this._genGroupIds[idx]
        if (this.config.MoveWidgetToGroup(this.currentMappingId, targetGid)) {
            if (this.rotationMgr && this.rotationMgr.IsWindowOpen(this.currentMappingId))
                this.rotationMgr.GetWindow(this.currentMappingId).Render()
            this._InvokeCallback("onTreeRefresh")
        }
    }

    _HasInArr(arr, needle) {
        if !(arr is Array)
            return false
        for item in arr {
            if (item = needle)
                return true
        }
        return false
    }

    _InvokeCallback(name, args*) {
        if (this.callbacks.Has(name) && this.callbacks[name])
            return this.callbacks[name].Call(args*)
    }
}
