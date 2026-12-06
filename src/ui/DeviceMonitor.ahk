#Requires AutoHotkey v2.0

/**
 * Monitor ao Vivo & Diagnóstico HID/XInput/WinMM.
 *
 * Ideal para testar o DualShock 3 e descobrir botões extras: exibe todos os dispositivos
 * conectados, eventos em tempo real, dump hexadecimal de pacotes HID brutos e permite
 * adicionar diretamente o último sinal capturado ao perfil atual.
 */
class DeviceMonitor {
    parentHwnd := 0
    inputMgr := ""
    config := ""
    onQuickAddCallback := ""

    gui := ""
    lvDevices := ""
    lvEvents := ""
    edtRawHex := ""
    lblLastSignal := ""
    btnQuickAdd := ""
    chkShowXInputHid := ""
    chkWinMM := ""

    lastEvent := ""
    _lastHexTick := 0
    _eventCount := 0
    _savedWinMM := false

    __New(parentHwnd, inputMgr, config, onQuickAddCallback) {
        this.parentHwnd := parentHwnd
        this.inputMgr := inputMgr
        this.config := config
        this.onQuickAddCallback := onQuickAddCallback
        this._BuildGui()
    }

    Show() {
        this._savedWinMM := this.inputMgr.winmm.enabled
        this.chkShowXInputHid.Value := !this.inputMgr.hid.ignoreXInputHid ? 1 : 0
        this.chkWinMM.Value := this.inputMgr.winmm.enabled ? 1 : 0

        this.inputMgr.RefreshDevices()
        this._RefreshDevicesList()
        this.inputMgr.SetMonitorCallbacks(
            ObjBindMethod(this, "_OnLiveEvent"),
            ObjBindMethod(this, "_OnRawPacket")
        )
        this.gui.Show("w740 h540")
    }

    Close() {
        this.inputMgr.SetMonitorCallbacks("", "")
        this.inputMgr.ApplySettings()
        if (this.gui) {
            this.gui.Destroy()
            this.gui := ""
        }
    }

    _BuildGui() {
        opts := "+ToolWindow"
        if (this.parentHwnd)
            opts .= " +Owner" this.parentHwnd
        g := Gui(opts, "Monitor de Dispositivos e Debug HID (Tempo Real)")
        g.SetFont("s9", "Segoe UI")
        g.BackColor := "FFFFFF"
        g.OnEvent("Close", (*) => this.Close())
        g.OnEvent("Escape", (*) => this.Close())

        g.SetFont("s10 Bold", "Segoe UI")
        g.AddText("x14 y10 w450", "Dispositivos Conectados (HID / XInput / WinMM)")
        g.SetFont("s9 Norm", "Segoe UI")

        btnRefresh := g.AddButton("x516 y8 w100 h24", "Atualizar")
        btnRefresh.OnEvent("Click", (*) => this._OnRefreshDevices())

        btnCalib := g.AddButton("x622 y8 w104 h24", "Calibrar Repouso")
        btnCalib.OnEvent("Click", (*) => this._OnCalibrate())

        this.lvDevices := g.AddListView("x14 y36 w712 h130 Grid -Multi", ["Motor", "Nome do Dispositivo", "ID Persistente", "VID/PID", "Uso / Caps"])
        this.lvDevices.ModifyCol(1, 65)
        this.lvDevices.ModifyCol(2, 235)
        this.lvDevices.ModifyCol(3, 185)
        this.lvDevices.ModifyCol(4, 95)
        this.lvDevices.ModifyCol(5, 115)

        this.chkShowXInputHid := g.AddCheckBox("x14 y172 w340", "Exibir também HID bruto de controles XInput (IG_)")
        this.chkShowXInputHid.OnEvent("Click", (*) => this._OnToggleFilters())

        this.chkWinMM := g.AddCheckBox("x365 y172 w240", "Ativar motor legado WinMM")
        this.chkWinMM.OnEvent("Click", (*) => this._OnToggleFilters())

        ; Eventos ao vivo
        g.SetFont("s10 Bold", "Segoe UI")
        g.AddText("x14 y200 w420", "Sinais Detectados em Tempo Real (aperte os botões do controle)")
        g.SetFont("s9 Norm", "Segoe UI")

        btnClearLog := g.AddButton("x626 y197 w100 h24", "Limpar Log")
        btnClearLog.OnEvent("Click", (*) => this._ClearEvents())

        this.lvEvents := g.AddListView("x14 y224 w712 h170 Grid -Multi NoSortHdr", ["Motor", "Dispositivo", "Código do Sinal", "Descrição", "Estado"])
        this.lvEvents.ModifyCol(1, 65)
        this.lvEvents.ModifyCol(2, 195)
        this.lvEvents.ModifyCol(3, 185)
        this.lvEvents.ModifyCol(4, 155)
        this.lvEvents.ModifyCol(5, 95)

        ; Dump hexadecimal HID bruto
        g.AddText("x14 y402 w450", "Pacote HID Bruto (Hexadecimal — útil para inspecionar botões extras do DS3):")
        g.SetFont("s9", "Consolas")
        this.edtRawHex := g.AddEdit("x14 y422 w712 h48 ReadOnly Multi -Wrap", "(Aguardando pacotes HID...)")
        g.SetFont("s9", "Segoe UI")

        ; Barra inferior com Quick Add
        this.lblLastSignal := g.AddText("x14 y480 w430 h22 c0B5394", "Último sinal: nenhum")
        this.btnQuickAdd := g.AddButton("x456 y492 w175 h32 Disabled", "+ Adicionar Último Sinal")
        this.btnQuickAdd.OnEvent("Click", (*) => this._OnQuickAdd())

        btnClose := g.AddButton("x638 y492 w88 h32", "Fechar")
        btnClose.OnEvent("Click", (*) => this.Close())

        this.gui := g
    }

    _OnRefreshDevices() {
        this.inputMgr.RefreshDevices()
        this._RefreshDevicesList()
    }

    _OnCalibrate() {
        this.lblLastSignal.Text := "Calibrando repouso (0.4s)... não mexa nos analógicos!"
        this.inputMgr.StartCalibration(400, () => this._OnCalibrationDone())
    }

    _OnCalibrationDone() {
        if (this.gui)
            this.lblLastSignal.Text := "Repouso calibrado! Agora aperte os botões extras para testar."
    }

    _OnToggleFilters() {
        this.inputMgr.hid.ignoreXInputHid := !this.chkShowXInputHid.Value
        this.inputMgr.winmm.enabled := !!this.chkWinMM.Value
        this.config.settings["ignoreXInputHid"] := this.inputMgr.hid.ignoreXInputHid ? 1 : 0
        this.config.settings["enableWinMM"] := this.inputMgr.winmm.enabled ? 1 : 0
        this.config.SaveSettings()
        this._RefreshDevicesList()
    }

    _RefreshDevicesList() {
        if !this.gui
            return
        this.lvDevices.Delete()
        for d in this.inputMgr.GetAllDevices() {
            capsStr := d.buttonCount " btn / " d.valueCount " eixos"
            if (d.isXInputAlias && this.inputMgr.hid.ignoreXInputHid)
                capsStr .= " (oculto)"
            this.lvDevices.Add(, d.backend, d.name, d.deviceId, d.vid ":" d.pid, capsStr)
        }
    }

    _ClearEvents() {
        this.lvEvents.Delete()
        this._eventCount := 0
    }

    _OnLiveEvent(evt) {
        if !this.gui
            return
        SetTimer(ObjBindMethod(this, "_AppendEventRow", evt), -1)
    }

    _AppendEventRow(evt) {
        if !this.gui
            return
        if (this._eventCount >= 80) {
            this.lvEvents.Delete(this.lvEvents.GetCount())
            this._eventCount -= 1
        }
        stateTxt := evt.isDown ? "PRESSIONADO" : "Solto"
        this.lvEvents.Insert(1, , evt.backend, evt.deviceName, evt.inputId, evt.label, stateTxt)
        this._eventCount += 1

        if (evt.isDown) {
            this.lastEvent := evt
            this.lblLastSignal.Text := Format("Último sinal: [{}] {} -> {} ({})", evt.backend, evt.deviceName, evt.inputId, evt.label)
            this.btnQuickAdd.Enabled := true
        }
    }

    _OnRawPacket(dev, reportPtr, reportLen) {
        if !this.gui
            return
        now := A_TickCount
        if (now - this._lastHexTick < 60)
            return
        this._lastHexTick := now
        txt := dev.name " [" dev.deviceId "] (" reportLen " bytes):`r`n" dev.lastRawHex
        SetTimer(ObjBindMethod(this, "_UpdateHexBox", txt), -1)
    }

    _UpdateHexBox(txt) {
        if (this.gui)
            this.edtRawHex.Value := txt
    }

    _OnQuickAdd() {
        if (!this.lastEvent || !this.onQuickAddCallback)
            return
        evt := this.lastEvent
        mapping := Map(
            "name", evt.label,
            "enabled", 1,
            "backend", evt.backend,
            "deviceId", evt.deviceId,
            "deviceName", evt.deviceName,
            "inputId", evt.inputId,
            "inputLabel", evt.label,
            "action", ConfigManager.CreateDefaultAction()
        )
        cb := this.onQuickAddCallback
        this.Close()
        cb.Call(mapping, true)
    }
}
