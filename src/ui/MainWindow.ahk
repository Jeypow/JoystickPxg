#Requires AutoHotkey v2.0

/**
 * Janela principal do JoystickPxg (inspirada no JoyToKey, com detecção dinâmica
 * de botões em qualquer dispositivo e editor completo de teclas, combos, mouse e macros).
 */
class MainWindow {
    config := ""
    executor := ""
    inputMgr := ""

    gui := ""
    ddlProfile := ""
    edtTargetWin := ""
    ddlSendMode := ""
    edtDeadzone := ""
    btnToggleActive := ""
    lblBanner := ""
    lvMappings := ""
    sb := ""

    _detectDlg := ""
    _actionEd := ""
    _monitorDlg := ""
    rotationMgr := ""
    rotationMenu := ""
    _pressedRows := Map()

    __New(config, executor) {
        this.config := config
        this.executor := executor
        this.rotationMgr := RotationManager(
            this.config,
            this.executor,
            ObjBindMethod(this, "_RefreshRotationMenu"),
            ObjBindMethod(this, "_CreateNewWidget")
        )
        if (this.executor) {
            this.executor.stepCycleCallback := ObjBindMethod(this, "_OnMacroStepExecuted")
            this.executor.overridesChangedCallback := ObjBindMethod(this, "_OnOverridesChanged")
        }
        this._BuildGui()
        this._SetupTray()
    }

    AttachInputManager(inputMgr) {
        this.inputMgr := inputMgr
        this.inputMgr.uiHighlightCallback := ObjBindMethod(this, "_OnRowHighlight")
        this.inputMgr.mappingTriggerCallback := ObjBindMethod(this, "_OnMappingTriggered")
        this.RefreshUI()
    }

    Show() {
        this.gui.Show("w920 h580")
        this.RefreshUI()
    }

    HideToTray() {
        this.gui.Hide()
        TrayTip("JoystickPxg continua ativo na bandeja do sistema.", "JoystickPxg", "Mute")
    }

    ToggleActive() {
        if !this.inputMgr
            return
        this.inputMgr.SetActive(!this.inputMgr.isActive)
        this._UpdateActiveBanner()
    }

    RefreshUI() {
        this._RefreshProfilesDropdown()
        this.edtTargetWin.Value := this.config.currentProfile.Get("targetWindow", "")
        this.ddlSendMode.Choose(this.config.settings.Get("sendMode", "Event") = "Input" ? 2 : 1)
        this.edtDeadzone.Value := String(this.config.settings.Get("deadzonePercent", 35))
        this._RefreshMappingsList()
        this._UpdateActiveBanner()
        this._UpdateStatusBar()
    }

    _BuildGui() {
        g := Gui("+MinSize840x500", "JoystickPxg — Mapeador Universal de Controle para Teclado")
        g.SetFont("s9", "Segoe UI")
        g.BackColor := "F8FAFC"
        g.OnEvent("Close", (*) => this._OnExitApp())

        ; =====================================================================
        ; BARRA DE MENU
        ; =====================================================================
        this.rotationMenu := Menu()
        this._RefreshRotationMenu()
        mb := MenuBar()
        mb.Add("Widgets", this.rotationMenu)
        g.MenuBar := mb

        ; =====================================================================
        ; LINHA 1: PERFIS E CONFIGURAÇÕES RÁPIDAS
        ; =====================================================================
        g.AddGroupBox("x12 y8 w896 h62", "Perfil e Configurações")

        g.AddText("x24 y34 w40", "Perfil:")
        this.ddlProfile := g.AddDropDownList("x66 y30 w145")
        this.ddlProfile.OnEvent("Change", (*) => this._OnProfileChanged())

        btnNewProf := g.AddButton("x216 y29 w55 h24", "Novo")
        btnNewProf.OnEvent("Click", (*) => this._OnNewProfile())

        btnDelProf := g.AddButton("x275 y29 w60 h24", "Excluir")
        btnDelProf.OnEvent("Click", (*) => this._OnDeleteProfile())

        g.AddText("x348 y34 w112", "Janela alvo (opc.):")
        this.edtTargetWin := g.AddEdit("x460 y31 w125", "")
        btnSaveTarget := g.AddButton("x590 y30 w52 h24", "Aplicar")
        btnSaveTarget.OnEvent("Click", (*) => this._OnSaveQuickSettings())

        g.AddText("x654 y34 w38", "Envio:")
        this.ddlSendMode := g.AddDropDownList("x694 y30 w100 Choose1", ["Event (Jogos)", "Input (Rápido)"])
        this.ddlSendMode.OnEvent("Change", (*) => this._OnSaveQuickSettings())

        g.AddText("x802 y34 w58", "Deadzone:")
        this.edtDeadzone := g.AddEdit("x860 y31 w36 Number", "35")
        this.edtDeadzone.OnEvent("LoseFocus", (*) => this._OnSaveQuickSettings())

        ; =====================================================================
        ; LINHA 2: BANNER DE STATUS E BOTÃO LIGAR/PAUSAR
        ; =====================================================================
        g.SetFont("s10 Bold", "Segoe UI")
        this.lblBanner := g.AddText("x12 y78 w645 h34 Border +0x200 BackgroundE8F8F0 c0F5132", "  ● ATIVO — Mapeamentos em execução (Ctrl+Alt+P para pausar)")
        g.SetFont("s9 Norm", "Segoe UI")

        this.btnToggleActive := g.AddButton("x665 y78 w125 h34", "Pausar (Ctrl+Alt+P)")
        this.btnToggleActive.OnEvent("Click", (*) => this.ToggleActive())

        btnTray := g.AddButton("x796 y78 w112 h34", "Bandeja (Ocultar)")
        btnTray.OnEvent("Click", (*) => this.HideToTray())

        ; =====================================================================
        ; LINHA 3: BARRA DE AÇÕES PRINCIPAIS
        ; =====================================================================
        g.SetFont("s9 Bold", "Segoe UI")
        btnDetect := g.AddButton("x12 y120 w178 h32", "+ Detectar Botão")
        btnDetect.OnEvent("Click", (*) => this._OpenDetectDialog())

        btnNewWidget := g.AddButton("x196 y120 w128 h32", "+ Novo Widget")
        btnNewWidget.OnEvent("Click", (*) => this._CreateNewWidget())
        g.SetFont("s9 Norm", "Segoe UI")

        btnEdit := g.AddButton("x330 y120 w92 h32", "Editar Ação")
        btnEdit.OnEvent("Click", (*) => this._EditSelectedMapping())

        btnToggleRow := g.AddButton("x428 y120 w108 h32", "Ativar / Desativar")
        btnToggleRow.OnEvent("Click", (*) => this._ToggleSelectedMapping())

        btnDup := g.AddButton("x542 y120 w72 h32", "Duplicar")
        btnDup.OnEvent("Click", (*) => this._DuplicateSelectedMapping())

        btnDel := g.AddButton("x620 y120 w74 h32", "Remover")
        btnDel.OnEvent("Click", (*) => this._RemoveSelectedMapping())

        btnMonitor := g.AddButton("x710 y120 w198 h32", "Monitor ao Vivo (Debug HID)")
        btnMonitor.OnEvent("Click", (*) => this._OpenDeviceMonitor())

        ; =====================================================================
        ; TABELA DE MAPEAMENTOS (ESTILO JOYTOKEY COM DESTAQUE EM TEMPO REAL)
        ; =====================================================================
        this.lvMappings := g.AddListView("x12 y160 w896 h386 Grid -Multi NoSortHdr", [
            "Sinal",
            "Ativo",
            "Nome do Botão",
            "Dispositivo",
            "Motor / Código",
            "Tipo",
            "Ação Configurada"
        ])
        this.lvMappings.ModifyCol(1, 56)
        this.lvMappings.ModifyCol(2, 48)
        this.lvMappings.ModifyCol(3, 140)
        this.lvMappings.ModifyCol(4, 175)
        this.lvMappings.ModifyCol(5, 165)
        this.lvMappings.ModifyCol(6, 78)
        this.lvMappings.ModifyCol(7, 218)
        this.lvMappings.OnEvent("DoubleClick", (ctrl, row) => this._EditRow(row))

        ; Barra de status
        this.sb := g.AddStatusBar()
        this.sb.SetParts(260, 260)

        this.gui := g
    }

    _SetupTray() {
        A_TrayMenu.Delete()
        A_TrayMenu.Add("Abrir JoystickPxg", (*) => this.Show())
        A_TrayMenu.Add("Pausar / Retomar (Ctrl+Alt+P)", (*) => this.ToggleActive())
        A_TrayMenu.Add()
        A_TrayMenu.Add("Sair", (*) => this._OnExitApp())
        A_TrayMenu.Default := "Abrir JoystickPxg"
        A_TrayMenu.ClickCount := 1
    }

    _RefreshProfilesDropdown() {
        profiles := this.config.ListProfiles()
        this.ddlProfile.Delete()
        this.ddlProfile.Add(profiles)
        cur := this.config.currentProfileName
        selIdx := 1
        for i, name in profiles {
            if (name = cur) {
                selIdx := i
                break
            }
        }
        this.ddlProfile.Choose(selIdx)
    }

    _RefreshMappingsList(selectRow := 0) {
        this.lvMappings.Delete()
        this._pressedRows := Map()
        mappings := this.config.GetMappings()
        for idx, m in mappings {
            act := m.Has("action") ? m["action"] : ConfigManager.CreateDefaultAction()
            ovAct := this.executor ? this.executor.GetActiveOverrideAction(m.Get("id", "")) : ""
            shownAct := (ovAct is Map) ? ovAct : act
            actionSummary := (ovAct is Map)
                ? ("⚡ [Troca] " ConfigManager.FormatActionSummary(shownAct))
                : ConfigManager.FormatActionSummary(shownAct)
            enabledTxt := m.Get("enabled", 1) ? "Sim" : "Não"
            sigTxt := m.Get("backend", "") ": " m.Get("inputId", "")
            this.lvMappings.Add(,
                "",
                enabledTxt,
                m.Get("name", ""),
                m.Get("deviceName", ""),
                sigTxt,
                ConfigManager.FormatActionType(shownAct),
                actionSummary
            )
        }
        if (selectRow >= 1 && selectRow <= mappings.Length)
            this.lvMappings.Modify(selectRow, "Select Focus Vis")
        this._UpdateStatusBar()
        if (this.rotationMgr)
            this.rotationMgr.SyncAllFromConfig()
        this._RefreshRotationMenu()
    }

    _RefreshRotationMenu() {
        if (this.rotationMenu && this.rotationMgr)
            this.rotationMgr.BuildMenu(this.rotationMenu)
    }

    _UpdateActiveBanner() {
        if (!this.inputMgr || this.inputMgr.isActive) {
            this.lblBanner.Opt("BackgroundE8F8F0")
            this.lblBanner.SetFont("s10 Bold c0F5132", "Segoe UI")
            target := Trim(this.config.currentProfile.Get("targetWindow", ""))
            scopeTxt := (target = "") ? "Global (qualquer janela)" : "Somente em: " target
            this.lblBanner.Text := "  ● ATIVO — " scopeTxt "  |  Atalho: Ctrl+Alt+P"
            this.lblBanner.Redraw()
            this.btnToggleActive.Text := "Pausar"
        } else {
            this.lblBanner.Opt("BackgroundFEF2F2")
            this.lblBanner.SetFont("s10 Bold c991B1B", "Segoe UI")
            this.lblBanner.Text := "  ■ PAUSADO — Nenhuma tecla será simulada  |  Atalho: Ctrl+Alt+P"
            this.lblBanner.Redraw()
            this.btnToggleActive.Text := "Ativar"
        }
    }

    _UpdateStatusBar() {
        devCount := this.inputMgr ? this.inputMgr.GetAllDevices().Length : 0
        mapCount := this.config.GetMappings().Length
        this.sb.SetText(" Perfil: " this.config.currentProfileName " (" mapCount " botões)", 1)
        this.sb.SetText(" Dispositivos detectados: " devCount, 2)
        this.sb.SetText(" Duplo clique em uma linha para editar a ação", 3)
    }

    _OnRowHighlight(rowIdx, isDown) {
        if (!this.gui || rowIdx < 1 || rowIdx > this.lvMappings.GetCount())
            return
        this.lvMappings.Modify(rowIdx, "Col1", isDown ? "● ON" : "")
    }

    _OnMappingTriggered(mapping) {
        ; Eventos de rotação de macros cíclicas são notificados via _OnMacroStepExecuted
    }

    _OnMacroStepExecuted(mappingId, executedStepIdx, totalSteps) {
        if (this.rotationMgr)
            this.rotationMgr.OnMacroStepExecuted(mappingId, executedStepIdx)
    }

    _OnOverridesChanged() {
        if (!this.gui || !this.lvMappings)
            return
        mappings := this.config.GetMappings()
        rowCount := this.lvMappings.GetCount()
        limit := Min(mappings.Length, rowCount)
        loop limit {
            m := mappings[A_Index]
            act := m.Has("action") ? m["action"] : ConfigManager.CreateDefaultAction()
            ovAct := this.executor ? this.executor.GetActiveOverrideAction(m.Get("id", "")) : ""
            shownAct := (ovAct is Map) ? ovAct : act
            actionSummary := (ovAct is Map)
                ? ("⚡ [Troca] " ConfigManager.FormatActionSummary(shownAct))
                : ConfigManager.FormatActionSummary(shownAct)
            this.lvMappings.Modify(A_Index, "Col6", ConfigManager.FormatActionType(shownAct))
            this.lvMappings.Modify(A_Index, "Col7", actionSummary)
        }
    }

    ; =========================================================================
    ; AÇÕES DE PERFIL E CONFIGURAÇÕES
    ; =========================================================================
    _OnProfileChanged() {
        newName := this.ddlProfile.Text
        if (newName = "" || newName = this.config.currentProfileName)
            return
        if (this.rotationMgr)
            this.rotationMgr.CloseAll()
        this.executor.ReleaseAll()
        this.config.LoadProfile(newName)
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        this.RefreshUI()
    }

    _OnNewProfile() {
        ib := InputBox("Digite o nome do novo perfil (ex: PXG, DualShock3, Jogo):", "Novo Perfil", "w340 h130")
        if (ib.Result != "OK")
            return
        name := ConfigManager.SanitizeName(ib.Value)
        if (name = "") {
            MsgBox("Nome de perfil inválido.", "Perfil", "Icon!")
            return
        }
        if (this.rotationMgr)
            this.rotationMgr.CloseAll()
        this.executor.ReleaseAll()
        this.config.CreateProfile(name)
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        this.RefreshUI()
    }

    _OnDeleteProfile() {
        cur := this.config.currentProfileName
        if (cur = "default") {
            MsgBox("O perfil 'default' não pode ser excluído.", "Perfil", "Iconi")
            return
        }
        res := MsgBox("Deseja excluir o perfil '" cur "' permanentemente?", "Excluir Perfil", "YesNo Icon?")
        if (res != "Yes")
            return
        if (this.rotationMgr)
            this.rotationMgr.CloseAll()
        this.executor.ReleaseAll()
        this.config.DeleteProfile(cur)
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        this.RefreshUI()
    }

    _OnSaveQuickSettings() {
        this.config.currentProfile["targetWindow"] := Trim(this.edtTargetWin.Value)
        this.config.SaveProfile()

        sendMode := (this.ddlSendMode.Value = 2) ? "Input" : "Event"
        dz := (this.edtDeadzone.Value != "") ? Max(5, Min(90, Integer(this.edtDeadzone.Value))) : 35
        this.edtDeadzone.Value := String(dz)

        this.config.settings["sendMode"] := sendMode
        this.config.settings["deadzonePercent"] := dz
        this.config.SaveSettings()

        if (this.inputMgr)
            this.inputMgr.ApplySettings()
        this._UpdateActiveBanner()
    }

    ; =========================================================================
    ; MODAIS: DETECTAR, EDITAR E MONITOR
    ; =========================================================================
    _OpenDetectDialog() {
        if (this._detectDlg)
            this._detectDlg.Close()
        this._detectDlg := DetectDialog(
            this.gui.Hwnd,
            this.inputMgr,
            this.config,
            ObjBindMethod(this, "_OnNewButtonDetected")
        )
        this._detectDlg.Show()
    }

    _CreateNewWidget() {
        if (this._actionEd)
            this._actionEd.Close()

        nextNum := this.config.GetMappings().Length + 1
        newWidget := ConfigManager.CreateStandaloneWidgetMapping("Widget #" nextNum)
        this._actionEd := ActionEditor(
            this.gui.Hwnd,
            newWidget,
            (savedMapping) => this._OnNewWidgetSaved(savedMapping),
            this.config
        )
        this._actionEd.Show()
    }

    _OnNewWidgetSaved(savedMapping) {
        this._actionEd := ""
        added := this.config.AddMapping(savedMapping)
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        newIdx := this.config.GetMappings().Length
        this._RefreshMappingsList(newIdx)
        if (ConfigManager.IsRotationSyncedMacro(added) && this.rotationMgr)
            this.rotationMgr.OpenWindow(added["id"])
    }

    _OnNewButtonDetected(newMapping, openEditor) {
        this._detectDlg := ""
        this.config.AddMapping(newMapping)
        this.inputMgr.SyncWatchedMappings()
        newIdx := this.config.GetMappings().Length
        this._RefreshMappingsList(newIdx)

        if (openEditor)
            this._EditRow(newIdx)
    }

    _EditSelectedMapping() {
        row := this.lvMappings.GetNext()
        if (row <= 0) {
            MsgBox("Selecione um botão na lista para editar sua ação.", "Editar Ação", "Iconi")
            return
        }
        this._EditRow(row)
    }

    _EditRow(row) {
        mappings := this.config.GetMappings()
        if (row < 1 || row > mappings.Length)
            return
        if (this._actionEd)
            this._actionEd.Close()

        rowIndex := row
        this._actionEd := ActionEditor(
            this.gui.Hwnd,
            mappings[rowIndex],
            (updatedMapping) => this._OnActionSaved(rowIndex, updatedMapping),
            this.config
        )
        this._actionEd.Show()
    }

    _OnActionSaved(rowIndex, updatedMapping) {
        this._actionEd := ""
        this.executor.ReleaseAll()
        this.config.UpdateMapping(rowIndex, updatedMapping)
        this.inputMgr.SyncWatchedMappings()
        this._RefreshMappingsList(rowIndex)
    }

    _ToggleSelectedMapping() {
        row := this.lvMappings.GetNext()
        mappings := this.config.GetMappings()
        if (row < 1 || row > mappings.Length)
            return
        m := mappings[row]
        m["enabled"] := m.Get("enabled", 1) ? 0 : 1
        this.executor.ReleaseAll()
        this.config.UpdateMapping(row, m)
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        this._RefreshMappingsList(row)
    }

    _DuplicateSelectedMapping() {
        row := this.lvMappings.GetNext()
        mappings := this.config.GetMappings()
        if (row < 1 || row > mappings.Length)
            return
        copy := ConfigManager.DeepClone(mappings[row])
        copy["id"] := ""
        copy["name"] := copy.Get("name", "Botão") " (cópia)"
        this.config.AddMapping(copy)
        this.inputMgr.SyncWatchedMappings()
        this._RefreshMappingsList(this.config.GetMappings().Length)
    }

    _RemoveSelectedMapping() {
        row := this.lvMappings.GetNext()
        mappings := this.config.GetMappings()
        if (row < 1 || row > mappings.Length)
            return
        name := mappings[row].Get("name", "Botão")
        res := MsgBox("Remover o mapeamento '" name "'?", "Confirmar Exclusão", "YesNo Icon?")
        if (res != "Yes")
            return
        this.executor.ReleaseAll()
        this.config.RemoveMapping(row)
        this.inputMgr.SyncWatchedMappings()
        this._RefreshMappingsList(Min(row, this.config.GetMappings().Length))
    }

    _OpenDeviceMonitor() {
        if (this._monitorDlg)
            this._monitorDlg.Close()
        this._monitorDlg := DeviceMonitor(
            this.gui.Hwnd,
            this.inputMgr,
            this.config,
            ObjBindMethod(this, "_OnNewButtonDetected")
        )
        this._monitorDlg.Show()
    }

    _OnExitApp() {
        if (this.rotationMgr)
            this.rotationMgr.CloseAll()
        if (this.inputMgr)
            this.inputMgr.Stop()
        else if (this.executor)
            this.executor.ReleaseAll()
        ExitApp()
    }
}
