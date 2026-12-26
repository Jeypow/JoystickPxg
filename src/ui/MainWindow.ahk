#Requires AutoHotkey v2.0

/**
 * Janela principal do JoystickPxg — Central Unificada estilo WeakAuras.
 *
 * - Paleta estrita de 3 cores (Slate escuro #1E293B/#334155, Verde #22C55E, Claro #F1F5F9/#94A3B8).
 * - Fundo levemente transparente configurável (padrão 88%).
 * - Esquerda: SidebarTree com Grupos expansíveis, busca, ícones customizáveis e drag-and-drop.
 * - Direita: InspectorPanel contextual com abas para Grupo ou Widget.
 * - Reabre automaticamente grupos e widgets marcados como visíveis ao iniciar ou trocar de perfil.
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
    sldWinOpacity := ""
    lblWinOpacity := ""
    btnToggleActive := ""
    btnGridToggle := ""
    btnLockToggle := ""
    btnMonitor := ""
    btnTray := ""
    lblStatusBadge := ""
    sb := ""

    sidebar := ""
    inspector := ""

    _detectDlg := ""
    _rebindTargetId := ""
    _monitorDlg := ""
    _packsDlg := ""
    _restoredOnce := false
    _startupUpdateChecked := false
    rotationMgr := ""
    rotationMenu := ""
    profileMenu := ""
    updater := ""
    updateMenu := ""

    __New(config, executor) {
        this.config := config
        this.executor := executor
        this.updater := UpdateManager(this.config.baseDir)
        this.rotationMgr := RotationManager(
            this.config,
            this.executor,
            ObjBindMethod(this, "_OnRotationManagerChanged"),
            ObjBindMethod(this, "_CreateNewWidget"),
            ObjBindMethod(this, "_OpenWidgetPacksDialog")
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
        this.inputMgr.groupRadialTriggerCallback := ObjBindMethod(this, "_OnGroupRadialTrigger")
        this.RefreshUI()
    }

    Show() {
        this.gui.Show("w1060 h640")
        ThemeHelper.SetWindowOpacity(this.gui, this.config.GetMainWindowOpacity())
        if (!this._restoredOnce && this.rotationMgr) {
            this._restoredOnce := true
            this.rotationMgr.RestoreVisibleWidgets()
        }
        if (this.rotationMgr)
            this.rotationMgr.StartTargetMonitor()
        if (!this._startupUpdateChecked && A_ScriptName = "JoystickPxg.ahk" && this.config.settings.Get("checkUpdatesOnStartup", 1)) {
            this._startupUpdateChecked := true
            SetTimer(ObjBindMethod(this, "_RunStartupUpdateCheck"), -2500)
        }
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

        winOp := this.config.GetMainWindowOpacity()
        this.sldWinOpacity.Value := winOp
        this.lblWinOpacity.Text := winOp "%"
        ThemeHelper.SetWindowOpacity(this.gui, winOp)

        this._RefreshTreeAndInspector(true)
        this._UpdateActiveBanner()
        this._UpdateQuickButtons()
        this._UpdateStatusBar()
        this._RefreshRotationMenu()
    }

    GetMappingDisplaySummary(mappingId) {
        if (this.sidebar) {
            lbl := this.sidebar.GetMappingNodeLabel(mappingId)
            if (lbl != "")
                return lbl
        }
        m := this.config.FindMappingById(mappingId)
        if !(m is Map)
            return ""
        act := m.Has("action") ? m["action"] : ConfigManager.CreateDefaultAction()
        ovAct := this.executor ? this.executor.GetActiveOverrideAction(mappingId) : ""
        shownAct := (ovAct is Map) ? ovAct : act
        return (ovAct is Map)
            ? ("⚡ [Troca] " ConfigManager.FormatActionSummary(shownAct))
            : ConfigManager.FormatActionSummary(shownAct)
    }

    _BuildGui() {
        appVer := this.updater ? this.updater.GetLocalVersion() : "1.0.0"
        g := Gui("+Resize +MinSize920x560", "JoystickPxg v" appVer " — Central de Widgets, Grupos & Controle")
        ThemeHelper.ApplyDarkWindow(g, this.config.GetMainWindowOpacity())
        g.OnEvent("Close", (*) => this._OnExitApp())
        g.OnEvent("Size", (guiObj, minMax, w, h) => this._OnResize(minMax, w, h))

        ; =====================================================================
        ; BARRA DE MENU
        ; =====================================================================
        this.profileMenu := Menu()
        this._RefreshProfileMenu()
        this.rotationMenu := Menu()
        this._RefreshRotationMenu()
        this.updateMenu := Menu()
        this._RefreshUpdateMenu()
        mb := MenuBar()
        mb.Add("Widgets", this.rotationMenu)
        mb.Add("Perfis", this.profileMenu)
        mb.Add("Atualizações", this.updateMenu)
        g.MenuBar := mb

        surf := "Background" ThemeHelper.COLOR_SURFACE " c" ThemeHelper.COLOR_TEXT
        muted := "c" ThemeHelper.COLOR_MUTED

        ; =====================================================================
        ; LINHA 1: STATUS, ATIVAR/PAUSAR, GRID, TRAVA, MONITOR E BANDEJA
        ; =====================================================================
        g.SetFont("s9 Bold c" ThemeHelper.COLOR_TEXT, "Segoe UI")
        this.lblStatusBadge := g.AddText("x12 y8 w460 h28 Border +0x200 Background" ThemeHelper.COLOR_SURFACE " c" ThemeHelper.COLOR_ACCENT,
            "  ● ATIVO — Global  |  Ctrl+Alt+P")
        g.SetFont("s9 Norm c" ThemeHelper.COLOR_TEXT, "Segoe UI")

        this.btnToggleActive := g.AddButton("x478 y8 w92 h28", "Pausar")
        this.btnToggleActive.OnEvent("Click", (*) => this.ToggleActive())
        ThemeHelper.ApplyDarkButton(this.btnToggleActive)

        this.btnGridToggle := g.AddButton("x576 y8 w96 h28", "Grid: OFF")
        this.btnGridToggle.OnEvent("Click", (*) => this._OnToggleGrid())
        ThemeHelper.ApplyDarkButton(this.btnGridToggle)

        this.btnLockToggle := g.AddButton("x678 y8 w112 h28", "Destravado")
        this.btnLockToggle.OnEvent("Click", (*) => this._OnToggleLock())
        ThemeHelper.ApplyDarkButton(this.btnLockToggle)

        this.btnMonitor := g.AddButton("x796 y8 w122 h28", "Monitor HID")
        this.btnMonitor.OnEvent("Click", (*) => this._OpenDeviceMonitor())
        ThemeHelper.ApplyDarkButton(this.btnMonitor)

        this.btnTray := g.AddButton("x924 y8 w122 h28", "Ocultar Bandeja")
        this.btnTray.OnEvent("Click", (*) => this.HideToTray())
        ThemeHelper.ApplyDarkButton(this.btnTray)

        ; =====================================================================
        ; LINHA 2: PERFIL, JANELA ALVO, ENVIO, DEADZONE E TRANSPARÊNCIA DA JANELA
        ; =====================================================================
        g.AddText("x12 y46 w38 " muted, "Perfil:")
        this.ddlProfile := g.AddDropDownList("x52 y42 w132")
        this.ddlProfile.OnEvent("Change", (*) => this._OnProfileChanged())
        ThemeHelper.ApplyDarkControl(this.ddlProfile)

        btnNewProf := g.AddButton("x188 y41 w46 h24", "+")
        btnNewProf.OnEvent("Click", (*) => this._OnNewProfile())
        ThemeHelper.ApplyDarkButton(btnNewProf)

        btnDelProf := g.AddButton("x238 y41 w52 h24", "Excluir")
        btnDelProf.OnEvent("Click", (*) => this._OnDeleteProfile())
        ThemeHelper.ApplyDarkButton(btnDelProf)

        g.AddText("x302 y46 w74 " muted, "Janela alvo:")
        this.edtTargetWin := g.AddEdit("x378 y43 w118 h23 " surf, "")
        this.edtTargetWin.OnEvent("LoseFocus", (*) => this._OnSaveQuickSettings())
        ThemeHelper.ApplyDarkControl(this.edtTargetWin)

        btnSaveTarget := g.AddButton("x500 y42 w48 h24", "OK")
        btnSaveTarget.OnEvent("Click", (*) => this._OnSaveQuickSettings())
        ThemeHelper.ApplyDarkButton(btnSaveTarget)

        g.AddText("x558 y46 w38 " muted, "Envio:")
        this.ddlSendMode := g.AddDropDownList("x598 y42 w105 Choose1", ["Event (Jogos)", "Input (Rápido)"])
        this.ddlSendMode.OnEvent("Change", (*) => this._OnSaveQuickSettings())
        ThemeHelper.ApplyDarkControl(this.ddlSendMode)

        g.AddText("x712 y46 w26 " muted, "DZ:")
        this.edtDeadzone := g.AddEdit("x740 y43 w38 h23 Number " surf, "35")
        this.edtDeadzone.OnEvent("LoseFocus", (*) => this._OnSaveQuickSettings())
        ThemeHelper.ApplyDarkControl(this.edtDeadzone)

        g.AddText("x788 y46 w78 " muted, "Transp. Tela:")
        this.sldWinOpacity := g.AddSlider("x866 y42 w132 h24 Range65-100 ToolTip", this.config.GetMainWindowOpacity())
        this.sldWinOpacity.OnEvent("Change", (*) => this._OnWindowOpacityChanged())
        g.SetFont("s8 Bold c" ThemeHelper.COLOR_ACCENT, "Segoe UI")
        this.lblWinOpacity := g.AddText("x1002 y46 w44 Right", this.config.GetMainWindowOpacity() "%")
        g.SetFont("s9 Norm c" ThemeHelper.COLOR_TEXT, "Segoe UI")

        ; =====================================================================
        ; CORPO SPLIT-VIEW: ESQUERDA (SIDEBARTREE) + DIREITA (INSPECTORPANEL)
        ; =====================================================================
        this.sidebar := SidebarTree(g, this.config, this.rotationMgr, this.executor, Map(
            "onSelect", ObjBindMethod(this, "_OnSidebarSelect"),
            "onNewGroup", ObjBindMethod(this, "_OnCreateNewGroup"),
            "onNewWidget", ObjBindMethod(this, "_CreateNewWidget"),
            "onNewWidgetInGroup", ObjBindMethod(this, "_CreateNewWidgetInGroup"),
            "onDetectControl", ObjBindMethod(this, "_OpenDetectDialog"),
            "onDuplicateWidget", ObjBindMethod(this, "_DuplicateMappingById"),
            "onDeleteWidget", ObjBindMethod(this, "_RemoveMappingById"),
            "onDeleteGroup", ObjBindMethod(this, "_DeleteGroupById"),
            "onGroupHotkeysToggled", ObjBindMethod(this, "_OnGroupHotkeysToggled"),
            "onStructureChanged", ObjBindMethod(this, "_OnStructureChanged")
        ))

        this.inspector := InspectorPanel(g, this.config, this.rotationMgr, this.executor, Map(
            "onTreeRefresh", ObjBindMethod(this, "_OnInspectorTreeRefresh"),
            "onMappingUpdated", ObjBindMethod(this, "_OnInspectorMappingUpdated"),
            "onNewWidgetInGroup", ObjBindMethod(this, "_CreateNewWidgetInGroup"),
            "onDeleteGroup", ObjBindMethod(this, "_DeleteGroupById"),
            "onDuplicateWidget", ObjBindMethod(this, "_DuplicateMappingById"),
            "onDeleteWidget", ObjBindMethod(this, "_RemoveMappingById"),
            "onRebindControl", ObjBindMethod(this, "_OpenRebindDetectDialog"),
            "onToggleGrid", ObjBindMethod(this, "_OnToggleGrid")
        ))

        ; Barra de status
        this.sb := g.AddStatusBar()
        this.sb.SetParts(280, 260)

        this.gui := g
    }

    _OnResize(minMax, w, h) {
        if (minMax = -1 || w < 400 || h < 300)
            return
        bodyY := 82
        bodyH := Max(280, h - bodyY - 28)
        sideW := Max(240, Min(340, Integer(w * 0.28)))
        inspX := 12 + sideW + 12
        inspW := Max(480, w - inspX - 12)

        if (this.sidebar)
            this.sidebar.Resize(12, bodyY, sideW, bodyH)
        if (this.inspector)
            this.inspector.Resize(inspX, bodyY, inspW, bodyH)
    }

    _SetupTray() {
        A_TrayMenu.Delete()
        A_TrayMenu.Add("Abrir JoystickPxg", (*) => this.Show())
        A_TrayMenu.Add("Pausar / Retomar (Ctrl+Alt+P)", (*) => this.ToggleActive())
        A_TrayMenu.Add("Resetar todos os Cooldowns", (*) => (this.rotationMgr ? this.rotationMgr.ResetAllCooldowns() : this.executor.ClearCooldowns()))
        A_TrayMenu.Add("Verificar atualizações...", (*) => this.CheckForUpdates(false))
        A_TrayMenu.Add()
        A_TrayMenu.Add("Sair", (*) => this._OnExitApp())
        A_TrayMenu.Default := "Abrir JoystickPxg"
        A_TrayMenu.ClickCount := 1
    }

    _RefreshProfileMenu() {
        if !this.profileMenu
            return
        this.profileMenu.Delete()
        this.profileMenu.Add("Exportar perfil atual...", (*) => this._OnExportProfile())
        this.profileMenu.Add("Importar perfil...", (*) => this._OnImportProfile())
        this.profileMenu.Add()
        this.profileMenu.Add("Novo perfil...", (*) => this._OnNewProfile())
        this.profileMenu.Add("Excluir perfil atual", (*) => this._OnDeleteProfile())
    }

    _OnExportProfile() {
        if (this.rotationMgr)
            this.rotationMgr.PersistAllOpenPositions()
        defaultFile := this.config.currentProfileName "_export.json"
        destPath := FileSelect("S16", defaultFile, "Exportar Perfil Completo — JoystickPxg", "Perfil JoystickPxg (*.json)")
        if (destPath = "")
            return
        if !RegExMatch(destPath, "i)\.json$")
            destPath .= ".json"
        res := this.config.ExportProfile(destPath)
        if (res["ok"]) {
            MsgBox(
                "Perfil '" res["profileName"] "' exportado com sucesso!`n`n"
                . "• Widgets / mapeamentos: " res["widgets"] "`n"
                . "• Grupos: " res["groups"] "`n"
                . "• Posições na tela salvas: " res["positions"] "`n`n"
                . "Você pode enviar este arquivo .json para outra pessoa ou importar em outra instalação do JoystickPxg.",
                "Exportar Perfil — JoystickPxg",
                "Iconi"
            )
        } else {
            MsgBox("Não foi possível exportar o perfil:`n" res["error"], "Exportar Perfil — JoystickPxg", "Icon!")
        }
    }

    _OnImportProfile() {
        srcPath := FileSelect(3, "", "Importar Perfil — JoystickPxg", "Perfil JoystickPxg (*.json)")
        if (srcPath = "")
            return
        suggested := this.config.ReadExportedProfileName(srcPath)
        if (suggested = "")
            suggested := "importado"
        ib := InputBox("Digite o nome para salvar o perfil importado:", "Importar Perfil — JoystickPxg", "w360 h130", suggested)
        if (ib.Result != "OK")
            return
        targetName := ConfigManager.SanitizeName(ib.Value)
        if (targetName = "") {
            MsgBox("Nome de perfil inválido.", "Importar Perfil — JoystickPxg", "Icon!")
            return
        }
        existingPath := this.config.profilesDir "\" targetName ".json"
        if FileExist(existingPath) {
            ans := MsgBox("Já existe um perfil chamado '" targetName "'.`nDeseja substituí-lo pelo perfil importado?", "Confirmar Substituição", "YesNo Icon?")
            if (ans != "Yes")
                return
        }
        if (this.rotationMgr)
            this.rotationMgr.CloseAll()
        this.executor.ReleaseAll()
        res := this.config.ImportProfile(srcPath, targetName, true)
        if (!res["ok"]) {
            MsgBox("Não foi possível importar o perfil:`n" res["error"], "Importar Perfil — JoystickPxg", "Icon!")
            return
        }
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        if (this.rotationMgr)
            this.rotationMgr.RestoreVisibleWidgets()
        this.RefreshUI()
        MsgBox(
            "Perfil '" res["profileName"] "' importado e ativado com sucesso!`n`n"
            . "• Widgets / mapeamentos: " res["widgets"] "`n"
            . "• Grupos: " res["groups"] "`n"
            . "• Posições na tela restauradas: " res["positions"],
            "Importar Perfil — JoystickPxg",
            "Iconi"
        )
    }

    _RefreshUpdateMenu() {
        if !this.updateMenu
            return
        this.updateMenu.Delete()
        this.updateMenu.Add("Verificar atualizações agora...", (*) => this.CheckForUpdates(false))
        autoLabel := "Verificar automaticamente ao iniciar"
        this.updateMenu.Add(autoLabel, (*) => this._ToggleAutoUpdateCheck())
        if (this.config.settings.Get("checkUpdatesOnStartup", 1))
            this.updateMenu.Check(autoLabel)
        this.updateMenu.Add()
        verLabel := "Versão atual: v" (this.updater ? this.updater.GetLocalVersion() : "1.0.0")
        this.updateMenu.Add(verLabel, (*) => "")
        this.updateMenu.Disable(verLabel)
    }

    _ToggleAutoUpdateCheck() {
        cur := this.config.settings.Get("checkUpdatesOnStartup", 1) ? 1 : 0
        this.config.settings["checkUpdatesOnStartup"] := cur ? 0 : 1
        this.config.SaveSettings()
        this._RefreshUpdateMenu()
    }

    _RunStartupUpdateCheck() {
        try this.CheckForUpdates(true)
    }

    CheckForUpdates(silent := false) {
        if !this.updater
            return Map("ok", false, "error", "UpdateManager não inicializado.")

        if (!silent && this.sb)
            this.sb.SetText("  Verificando atualizações no GitHub...", 1)

        res := this.updater.CheckForUpdate()

        if (!silent)
            this._UpdateStatusBar()

        if (!res["ok"]) {
            if (!silent)
                MsgBox("Não foi possível verificar atualizações agora.`n`nDetalhes: " res["error"], "Atualizações — JoystickPxg", "Icon!")
            return res
        }

        if (!res["updateAvailable"]) {
            if (!silent)
                MsgBox("Você já está na versão mais recente do JoystickPxg (v" res["localVersion"] ").", "Atualizações — JoystickPxg", "Iconi")
            return res
        }

        notes := Trim(res.Get("notes", ""))
        notesBlock := (notes != "") ? ("`n`nNovidades:`n" notes) : ""
        prompt := "Uma nova versão do JoystickPxg está disponível!`n`n"
            . "Versão instalada: v" res["localVersion"] "`n"
            . "Nova versão: v" res["remoteVersion"]
            . notesBlock
            . "`n`nSeus perfis (profiles/), imagens (assets/) e configurações (settings.json) serão mantidos intactos."
            . "`n`nDeseja baixar e atualizar agora?"

        ans := MsgBox(prompt, "Nova Atualização Disponível — JoystickPxg", "YesNo Iconi")
        if (ans != "Yes")
            return res

        if (this.sb)
            this.sb.SetText("  Baixando atualização v" res["remoteVersion"] "...", 1)

        inst := this.updater.DownloadAndInstallUpdate(res["downloadUrl"])
        this._UpdateStatusBar()

        if (inst["ok"]) {
            MsgBox(
                "Atualização para v" res["remoteVersion"] " concluída com sucesso! (" inst["updatedFiles"] " arquivos atualizados)`n`n"
                . "Seus perfis, imagens e configurações foram preservados.`n"
                . "O JoystickPxg será reiniciado agora.",
                "Atualização Concluída — JoystickPxg",
                "Iconi"
            )
            Reload()
        } else {
            openPage := MsgBox(
                "Não foi possível aplicar a atualização automaticamente.`n`nMotivo: " inst["error"]
                . "`n`nDeseja abrir a página de releases no GitHub?",
                "Erro na Atualização — JoystickPxg",
                "YesNo Icon!"
            )
            if (openPage = "Yes" && res.Get("releaseUrl", "") != "")
                try Run(res["releaseUrl"])
        }
        return res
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

    _RefreshTreeAndInspector(preserveSelection := true) {
        if (this.sidebar) {
            this.sidebar.Refresh(preserveSelection)
            sel := this.sidebar.GetSelection()
            this._OnSidebarSelect(sel.type, sel.id)
        }
        if (this.rotationMgr)
            this.rotationMgr.SyncAllFromConfig()
        this._UpdateStatusBar()
        this._RefreshRotationMenu()
    }

    _RefreshMappingsList(selectRow := 0) {
        this._RefreshTreeAndInspector(true)
    }

    _OnSidebarSelect(type, id) {
        if (!this.inspector)
            return
        if (type = "group" && id != "")
            this.inspector.ShowGroup(id)
        else if (type = "widget" && id != "")
            this.inspector.ShowWidget(id)
        else
            this.inspector.ShowEmpty()
    }

    _OnInspectorTreeRefresh() {
        if (this.sidebar)
            this.sidebar.Refresh(true)
        this._UpdateStatusBar()
        this._RefreshRotationMenu()
    }

    _OnInspectorMappingUpdated() {
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        this._RefreshRotationMenu()
    }

    _OnGroupHotkeysToggled(groupId, enabled) {
        if (!enabled && this.executor)
            this.executor.ReleaseAll()
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        if (this.inspector)
            this.inspector.SyncCurrentFromConfig()
    }

    _OnStructureChanged() {
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        this._UpdateStatusBar()
        this._RefreshRotationMenu()
    }

    _OnRotationManagerChanged() {
        this._RefreshRotationMenu()
        this._UpdateQuickButtons()
        if (this.sidebar)
            this.sidebar.Refresh(true)
        if (this.inspector)
            this.inspector.SyncCurrentFromConfig()
    }

    _RefreshRotationMenu() {
        if (this.rotationMenu && this.rotationMgr)
            this.rotationMgr.BuildMenu(this.rotationMenu)
    }

    _UpdateQuickButtons() {
        if (!this.rotationMgr)
            return
        this.btnGridToggle.Text := this.rotationMgr.IsGridEnabled() ? "Grid: ON" : "Grid: OFF"
        this.btnLockToggle.Text := this.rotationMgr.IsLocked() ? "Travado" : "Destravado"
    }

    _UpdateActiveBanner() {
        if (!this.inputMgr || this.inputMgr.isActive) {
            target := Trim(this.config.currentProfile.Get("targetWindow", ""))
            scopeTxt := (target = "") ? "Global" : target
            this.lblStatusBadge.SetFont("s9 Bold c" ThemeHelper.COLOR_ACCENT, "Segoe UI")
            this.lblStatusBadge.Text := "  ● ATIVO — " scopeTxt "  |  Ctrl+Alt+P"
            this.lblStatusBadge.Redraw()
            this.btnToggleActive.Text := "Pausar"
        } else {
            this.lblStatusBadge.SetFont("s9 Bold c" ThemeHelper.COLOR_MUTED, "Segoe UI")
            this.lblStatusBadge.Text := "  ■ PAUSADO — Mapeamentos suspensos  |  Ctrl+Alt+P"
            this.lblStatusBadge.Redraw()
            this.btnToggleActive.Text := "Ativar"
        }
    }

    _UpdateStatusBar() {
        devCount := this.inputMgr ? this.inputMgr.GetAllDevices().Length : 0
        mapCount := this.config.GetMappings().Length
        grpCount := this.config.ListWidgetGroups().Length
        this.sb.SetText(" Perfil: " this.config.currentProfileName " (" grpCount " grupos, " mapCount " widgets)", 1)
        this.sb.SetText(" Dispositivos detectados: " devCount, 2)
        this.sb.SetText(" Arraste widgets entre grupos • Duplo clique alterna na tela", 3)
    }

    _OnRowHighlight(rowIdx, isDown) {
        if (!this.gui || !this.sidebar)
            return
        mappings := this.config.GetMappings()
        if (rowIdx >= 1 && rowIdx <= mappings.Length)
            this.sidebar.SetPressedHighlight(mappings[rowIdx].Get("id", ""), isDown)
    }

    _OnGroupRadialTrigger(groupId, isDown) {
        if (this.rotationMgr)
            this.rotationMgr.HandleRadialTrigger(groupId, isDown)
    }

    _OnMappingTriggered(mapping) {
    }

    _OnMacroStepExecuted(mappingId, executedStepIdx, totalSteps) {
        if (this.rotationMgr)
            this.rotationMgr.OnMacroStepExecuted(mappingId, executedStepIdx)
    }

    _OnOverridesChanged() {
        if (this.sidebar)
            this.sidebar.RefreshMappingLabels()
    }

    ; =========================================================================
    ; AÇÕES RÁPIDAS: GRID, TRAVA, TRANSPARÊNCIA E PERFIS
    ; =========================================================================
    _OnToggleGrid() {
        if (this.rotationMgr)
            this.rotationMgr.ToggleGrid()
        this._UpdateQuickButtons()
    }

    _OnToggleLock() {
        if (this.rotationMgr)
            this.rotationMgr.ToggleLocked()
        this._UpdateQuickButtons()
    }

    _OnWindowOpacityChanged() {
        val := this.config.SetMainWindowOpacity(Integer(this.sldWinOpacity.Value))
        this.lblWinOpacity.Text := val "%"
        ThemeHelper.SetWindowOpacity(this.gui, val)
    }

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
        if (this.rotationMgr)
            this.rotationMgr.RestoreVisibleWidgets()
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
        if (this.rotationMgr)
            this.rotationMgr.RestoreVisibleWidgets()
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
    ; CRIAÇÃO / EDIÇÃO / EXCLUSÃO DE GRUPOS E WIDGETS
    ; =========================================================================
    _OnCreateNewGroup() {
        nextNum := this.config.ListWidgetGroups().Length + 1
        ib := InputBox("Nome do novo Grupo de Widgets:", "Novo Grupo", "w320 h125", "Grupo " nextNum)
        if (ib.Result != "OK")
            return
        grp := this.config.CreateWidgetGroup(Trim(ib.Value))
        this._RefreshTreeAndInspector(false)
        if (this.sidebar && grp is Map) {
            this.sidebar.SelectItem("group", grp["id"])
            this._OnSidebarSelect("group", grp["id"])
        }
    }

    _DeleteGroupById(groupId) {
        grp := this.config.GetWidgetGroup(groupId)
        if !(grp is Map)
            return
        res := MsgBox("Excluir o grupo '" grp["name"] "'?`n(Os widgets dentro dele não serão excluídos — ficarão em Sem Grupo.)", "Excluir Grupo", "YesNo Icon?")
        if (res != "Yes")
            return
        this.config.DeleteWidgetGroup(groupId)
        this._RefreshTreeAndInspector(false)
    }

    _CreateNewWidget() {
        sel := this.sidebar ? this.sidebar.GetSelection() : { type: "", id: "" }
        targetGid := (sel.type = "group") ? sel.id : ""
        this._CreateNewWidgetInGroup(targetGid)
    }

    _CreateNewWidgetInGroup(groupId := "") {
        nextNum := this.config.GetMappings().Length + 1
        newWidget := ConfigManager.CreateStandaloneWidgetMapping("Widget #" nextNum)
        added := this.config.AddMapping(newWidget)
        if (groupId != "")
            this.config.MoveWidgetToGroup(added["id"], groupId)
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        if (this.rotationMgr)
            this.rotationMgr.OpenWindow(added["id"])
        if (groupId = "")
            this.config.SetWidgetVisible(added["id"], true)
        this._RefreshTreeAndInspector(false)
        if (this.sidebar) {
            this.sidebar.SelectItem("widget", added["id"])
            this._OnSidebarSelect("widget", added["id"])
        }
    }

    _OpenDetectDialog() {
        if (!this.inputMgr)
            return
        this._rebindTargetId := ""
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

    _OpenRebindDetectDialog(mappingId) {
        if (!this.inputMgr || mappingId = "")
            return
        this._rebindTargetId := mappingId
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

    _OnNewButtonDetected(newMapping, openEditor) {
        this._detectDlg := ""
        if (this._rebindTargetId != "") {
            target := this.config.FindMappingById(this._rebindTargetId)
            rebindId := this._rebindTargetId
            this._rebindTargetId := ""
            if (target is Map) {
                target["backend"] := newMapping.Get("backend", target["backend"])
                target["deviceId"] := newMapping.Get("deviceId", target["deviceId"])
                target["deviceName"] := newMapping.Get("deviceName", target["deviceName"])
                target["inputId"] := newMapping.Get("inputId", target["inputId"])
                target["inputLabel"] := newMapping.Get("inputLabel", target.Get("inputLabel", ""))
                this.config.SaveProfile()
                if (this.inputMgr)
                    this.inputMgr.SyncWatchedMappings()
                this._RefreshTreeAndInspector(false)
                if (this.sidebar) {
                    this.sidebar.SelectItem("widget", rebindId)
                    this._OnSidebarSelect("widget", rebindId)
                }
                return
            }
        }

        added := this.config.AddMapping(newMapping)
        sel := this.sidebar ? this.sidebar.GetSelection() : { type: "", id: "" }
        if (sel.type = "group" && sel.id != "")
            this.config.MoveWidgetToGroup(added["id"], sel.id)
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        this._RefreshTreeAndInspector(false)
        if (this.sidebar) {
            this.sidebar.SelectItem("widget", added["id"])
            this._OnSidebarSelect("widget", added["id"])
        }
    }

    _DuplicateMappingById(mappingId) {
        m := this.config.FindMappingById(mappingId)
        if !(m is Map)
            return
        copy := ConfigManager.DeepClone(m)
        copy["id"] := ""
        copy["name"] := copy.Get("name", "Widget") " (cópia)"
        added := this.config.AddMapping(copy)
        gid := this.config.FindWidgetGroupId(mappingId)
        if (gid != "")
            this.config.MoveWidgetToGroup(added["id"], gid)
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        this._RefreshTreeAndInspector(false)
        if (this.sidebar) {
            this.sidebar.SelectItem("widget", added["id"])
            this._OnSidebarSelect("widget", added["id"])
        }
    }

    _RemoveMappingById(mappingId) {
        mappings := this.config.GetMappings()
        foundIdx := 0
        for idx, m in mappings {
            if (m.Get("id", "") = mappingId) {
                foundIdx := idx
                break
            }
        }
        if (foundIdx = 0)
            return
        name := mappings[foundIdx].Get("name", "Widget")
        res := MsgBox("Remover o widget / mapeamento '" name "'?", "Confirmar Exclusão", "YesNo Icon?")
        if (res != "Yes")
            return
        if (this.rotationMgr)
            this.rotationMgr.CloseWindow(mappingId)
        this.executor.ReleaseAll()
        this.config.RemoveMapping(foundIdx)
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        this._RefreshTreeAndInspector(false)
    }

    _OpenDeviceMonitor() {
        if (!this.inputMgr)
            return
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

    _OpenWidgetPacksDialog() {
        if (this._packsDlg)
            this._packsDlg.Close()
        this._packsDlg := WidgetPacksDialog(
            this.gui.Hwnd,
            this.config,
            this.rotationMgr,
            ObjBindMethod(this, "_RefreshRotationMenu")
        )
        this._packsDlg.Show()
    }

    _OnExitApp() {
        if (this.inspector)
            this.inspector.CloseSubDialogs()
        if (this.sidebar)
            this.sidebar.Destroy()
        if (this._detectDlg)
            this._detectDlg.Close()
        if (this._monitorDlg)
            this._monitorDlg.Close()
        if (this._packsDlg)
            this._packsDlg.Close()
        if (this.rotationMgr) {
            this.rotationMgr.StopTargetMonitor()
            this.rotationMgr.CloseAll()
        }
        if (this.inputMgr)
            this.inputMgr.Stop()
        else if (this.executor)
            this.executor.ReleaseAll()
        ExitApp()
    }
}
