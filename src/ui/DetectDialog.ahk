#Requires AutoHotkey v2.0

/**
 * Modal "Detectar e Adicionar Botão".
 *
 * Escuta TODOS os controles conectados (HID Raw Input, Bits Brutos, XInput com botão Guide/PS
 * e WinMM), calibra ruído de repouso automaticamente e captura o primeiro botão/eixo pressionado.
 */
class DetectDialog {
    parentHwnd := 0
    inputMgr := ""
    config := ""
    onDetectedConfirm := "" ; callback(detectedInfo, openActionEditor)

    gui := ""
    ddlBackend := ""
    chkRawBits := ""
    lblStatus := ""
    edtDevice := ""
    edtBackend := ""
    edtInputId := ""
    edtLabel := ""
    lblDuplicate := ""
    chkOpenEditor := ""
    btnAdd := ""
    btnRetry := ""

    capturedEvent := ""
    isListening := false

    __New(parentHwnd, inputMgr, config, onDetectedConfirm) {
        this.parentHwnd := parentHwnd
        this.inputMgr := inputMgr
        this.config := config
        this.onDetectedConfirm := onDetectedConfirm
        this._BuildGui()
    }

    Show() {
        this.gui.Show("w500 h375")
        this._BeginCalibratedListen()
    }

    Close() {
        this.isListening := false
        this.inputMgr.StopDetectMode()
        if (this.gui) {
            this.gui.Destroy()
            this.gui := ""
        }
    }

    _BuildGui() {
        opts := "+ToolWindow"
        if (this.parentHwnd)
            opts .= " +Owner" this.parentHwnd
        g := Gui(opts, "Detectar e Adicionar Botão")
        g.SetFont("s9", "Segoe UI")
        g.BackColor := "FFFFFF"
        g.OnEvent("Close", (*) => this.Close())
        g.OnEvent("Escape", (*) => this.Close())

        g.SetFont("s11 Bold", "Segoe UI")
        g.AddText("x16 y12 w468", "Detectar Botão de Qualquer Dispositivo")
        g.SetFont("s9 Norm", "Segoe UI")

        ; Filtros de motor
        g.AddText("x16 y44 w90", "Motor de leitura:")
        this.ddlBackend := g.AddDropDownList("x112 y40 w230 Choose1", [
            "Todos (HID + XInput + WinMM)",
            "Somente HID Raw (DS3 / Extras)",
            "Somente XInput (Xbox / Guide PS)",
            "Somente WinMM (Legado)"
        ])
        this.ddlBackend.OnEvent("Change", (*) => this._RestartListening())

        btnCalib := g.AddButton("x352 y39 w132 h25", "Calibrar Repouso")
        btnCalib.OnEvent("Click", (*) => this._BeginCalibratedListen())

        this.chkRawBits := g.AddCheckBox("x16 y72 w468 Checked", "Ativar fallback de Bits Brutos HID (detecta botões extras/ocultos do DualShock 3)")
        this.chkRawBits.OnEvent("Click", (*) => this._RestartListening())

        ; Banner de status
        g.SetFont("s10 Bold", "Segoe UI")
        this.lblStatus := g.AddText("x16 y100 w468 h36 Center Border +0x200 BackgroundEBF5FF c0B5394", "Preparando calibração de repouso...")
        g.SetFont("s9 Norm", "Segoe UI")

        ; Detalhes do sinal detectado
        g.AddGroupBox("x16 y146 w468 h146", "Sinal Detectado")

        g.AddText("x28 y170 w95", "Dispositivo:")
        this.edtDevice := g.AddEdit("x126 y167 w344 ReadOnly", "")

        g.AddText("x28 y198 w95", "Motor / Código:")
        this.edtBackend := g.AddEdit("x126 y195 w82 ReadOnly", "")
        this.edtInputId := g.AddEdit("x214 y195 w256 ReadOnly", "")

        g.AddText("x28 y228 w95", "Nome amigável:")
        this.edtLabel := g.AddEdit("x126 y225 w344", "")

        this.lblDuplicate := g.AddText("x28 y258 w442 h24 cB45309", "")

        this.chkOpenEditor := g.AddCheckBox("x16 y302 w320 Checked", "Abrir Editor de Ação logo após adicionar")

        ; Botões inferiores
        this.btnRetry := g.AddButton("x16 y334 w135 h30", "Detectar Outro")
        this.btnRetry.OnEvent("Click", (*) => this._StartListeningNow())

        this.btnAdd := g.AddButton("x254 y334 w130 h30 Default Disabled", "Adicionar Botão")
        this.btnAdd.OnEvent("Click", (*) => this._OnConfirm())

        btnCancel := g.AddButton("x394 y334 w90 h30", "Cancelar")
        btnCancel.OnEvent("Click", (*) => this.Close())

        this.gui := g
    }

    _GetSelectedBackendFilter() {
        switch this.ddlBackend.Value {
            case 2: return "HID"
            case 3: return "XInput"
            case 4: return "WinMM"
            default: return "ALL"
        }
    }

    _SetStatusBanner(bgHex, fgHex, text) {
        this.lblStatus.Opt("Background" bgHex)
        this.lblStatus.SetFont("s10 Bold c" fgHex, "Segoe UI")
        this.lblStatus.Text := text
        this.lblStatus.Redraw()
    }

    _BeginCalibratedListen() {
        this.capturedEvent := ""
        this.isListening := false
        this.btnAdd.Enabled := false
        this.edtDevice.Value := ""
        this.edtBackend.Value := ""
        this.edtInputId.Value := ""
        this.edtLabel.Value := ""
        this.lblDuplicate.Text := ""
        this._SetStatusBanner("FFF7E6", "9A3412", "Solte o controle... Calibrando repouso (0.4s)...")

        this.inputMgr.StopDetectMode()
        this.inputMgr.StartCalibration(400, () => this._StartListeningNow())
    }

    _RestartListening() {
        if (this.isListening)
            this._StartListeningNow()
    }

    _StartListeningNow() {
        if !this.gui
            return
        this.capturedEvent := ""
        this.isListening := true
        this.btnAdd.Enabled := false
        this.lblDuplicate.Text := ""
        this._SetStatusBanner("EBF5FF", "0B5394", "AGUARDANDO: Aperte qualquer botão ou eixo no seu controle...")

        filter := this._GetSelectedBackendFilter()
        rawBits := !!this.chkRawBits.Value
        this.inputMgr.StartDetectMode(ObjBindMethod(this, "_OnSignalCaptured"), filter, rawBits)
    }

    _OnSignalCaptured(evt) {
        if (!this.isListening || !this.gui)
            return

        this.isListening := false
        this.inputMgr.StopDetectMode()
        this.capturedEvent := evt

        this.edtDevice.Value := evt.deviceName "  [" evt.deviceId "]"
        this.edtBackend.Value := evt.backend
        this.edtInputId.Value := evt.inputId
        this.edtLabel.Value := evt.label

        this._SetStatusBanner("E8F8F0", "0F5132", "DETECTADO! " evt.label "  (" evt.backend ": " evt.inputId ")")

        existingIdx := this.config.FindMappingIndexBySignal(evt.backend, evt.deviceId, evt.inputId)
        if (existingIdx > 0) {
            existingName := this.config.GetMappings()[existingIdx].Get("name", "")
            this.lblDuplicate.Text := "Aviso: este sinal já está mapeado em '" existingName "' (você ainda pode adicionar outro)."
        } else {
            this.lblDuplicate.Text := ""
        }

        this.btnAdd.Enabled := true
        this.edtLabel.Focus()
    }

    _OnConfirm() {
        if !this.capturedEvent
            return

        evt := this.capturedEvent
        customName := Trim(this.edtLabel.Value)
        if (customName = "")
            customName := evt.label

        result := Map(
            "name", customName,
            "enabled", 1,
            "backend", evt.backend,
            "deviceId", evt.deviceId,
            "deviceName", evt.deviceName,
            "inputId", evt.inputId,
            "inputLabel", evt.label,
            "action", ConfigManager.CreateDefaultAction()
        )
        openEditor := !!this.chkOpenEditor.Value
        cb := this.onDetectedConfirm

        this.Close()
        if (cb)
            cb.Call(result, openEditor)
    }
}
