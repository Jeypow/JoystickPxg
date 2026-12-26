#Requires AutoHotkey v2.0

/**
 * Orquestrador unificado de entrada (HID Raw Input + XInput + WinMM).
 *
 * Centraliza eventos de todos os controles conectados, controla o Modo Aprender
 * ("Detectar e Adicionar"), envia feedbacks ao vivo para a interface e aciona o ActionExecutor.
 */
class InputManager {
    config := ""
    executor := ""
    hid := ""
    xinput := ""
    winmm := ""
    kbdSync := ""

    isActive := true            ; Liga/Desliga execução de mapeamentos
    detectCallback := ""        ; Callback ativo durante modal "Detectar e Adicionar"
    detectBackendFilter := "ALL" ; "ALL", "HID", "XInput", "WinMM"
    monitorCallback := ""       ; Callback para janela Monitor ao Vivo
    rawPacketCallback := ""     ; Callback para dump hex ao vivo do HID
    uiHighlightCallback := ""   ; Callback(mappingIndex, isDown) para feedback na ListView
    mappingTriggerCallback := "" ; Callback(mapping) ao pressionar botão mapeado habilitado
    groupRadialTriggerCallback := "" ; Callback(groupId, isDown) ao pressionar atalho radial de grupo
    _savedWinMMState := false

    __New(hwnd, config, executor) {
        this.config := config
        this.executor := executor

        evtHandler := ObjBindMethod(this, "_OnInputEvent")
        rawHandler := ObjBindMethod(this, "_OnRawPacket")

        this.hid := HidRawInput(hwnd, evtHandler, rawHandler)
        this.xinput := XInputEngine(evtHandler)
        this.winmm := WinMMJoystick(evtHandler)
        this.kbdSync := KeyboardSync(
            config,
            executor,
            ObjBindMethod(this, "_CanSyncKeyboard"),
            ObjBindMethod(this, "_OnKeyboardTriggerHighlight"),
            ObjBindMethod(this, "_OnGroupRadialTrigger")
        )

        this.ApplySettings()
    }

    Start() {
        this.SyncWatchedMappings()
        this.hid.Start()
        this.xinput.Start()
        this.winmm.Start()
    }

    Stop() {
        if (this.kbdSync)
            this.kbdSync.Stop()
        this.executor.ReleaseAll()
        this.hid.Stop()
        this.xinput.Stop()
        this.winmm.Stop()
    }

    ApplySettings() {
        s := this.config.settings
        dz := Integer(s.Get("deadzonePercent", 35))
        this.hid.deadzonePercent := dz
        this.xinput.deadzonePercent := dz
        this.winmm.deadzonePercent := dz
        this.hid.ignoreXInputHid := !!s.Get("ignoreXInputHid", 1)
        this.winmm.enabled := !!s.Get("enableWinMM", 0)
        this.executor.Configure(s.Get("sendMode", "Event"), Integer(s.Get("keyPressDuration", 35)))
    }

    SyncWatchedMappings() {
        mappings := this.config.GetMappings()
        this.hid.SetWatchedRawBits(mappings)

        ; Se o perfil atual tiver algum mapeamento WinMM, ativa WinMM automaticamente
        hasWinMM := false
        for m in mappings {
            if (m.Get("backend", "") = "WinMM") {
                hasWinMM := true
                break
            }
        }
        if (hasWinMM)
            this.winmm.enabled := true

        if (this.kbdSync)
            this.kbdSync.SyncFromConfig()
    }

    SetActive(enabled) {
        this.isActive := !!enabled
        if (!this.isActive)
            this.executor.ReleaseAll()
    }

    RefreshDevices() {
        this.hid.RefreshDevices()
    }

    GetAllDevices() {
        all := []
        for d in this.hid.GetDeviceList()
            all.Push(d)
        for d in this.xinput.GetDeviceList()
            all.Push(d)
        for d in this.winmm.GetDeviceList()
            all.Push(d)
        return all
    }

    /**
     * Inicia modo "Detectar e Adicionar Botão".
     * Pausa a execução normal de teclas para o usuário apertar qualquer botão livremente.
     */
    StartDetectMode(callback, backendFilter := "ALL", enableRawBits := true) {
        this.executor.ReleaseAll()
        this.detectCallback := callback
        this.detectBackendFilter := backendFilter
        this.hid.rawBitDiscovery := !!enableRawBits
        this._savedWinMMState := this.winmm.enabled
        if (backendFilter = "ALL" || backendFilter = "WinMM")
            this.winmm.enabled := true
        this.hid.RefreshDevices()
    }

    StopDetectMode() {
        this.detectCallback := ""
        this.detectBackendFilter := "ALL"
        this.hid.rawBitDiscovery := (this.monitorCallback != "")
        this.winmm.enabled := this._savedWinMMState
        this.SyncWatchedMappings()
    }

    StartCalibration(durationMs := 500, onDone := "") {
        this.hid.StartCalibration(durationMs, onDone)
    }

    SetMonitorCallbacks(eventCb := "", rawPacketCb := "") {
        this.monitorCallback := eventCb
        this.rawPacketCallback := rawPacketCb
        this.hid.rawBitDiscovery := (eventCb != "" || this.detectCallback != "")
    }

    _OnRawPacket(dev, reportPtr, reportLen) {
        if (this.rawPacketCallback)
            this.rawPacketCallback.Call(dev, reportPtr, reportLen)
    }

    _OnInputEvent(evt) {
        ; 1. Notifica Monitor ao Vivo se estiver aberto
        if (this.monitorCallback)
            this.monitorCallback.Call(evt)

        ; 2. Se estiver no modo "Detectar e Adicionar", captura apenas o clique (isDown)
        if (this.detectCallback) {
            if (!evt.isDown)
                return
            if (this.detectBackendFilter != "ALL" && evt.backend != this.detectBackendFilter)
                return
            cb := this.detectCallback
            ; Dispara assincronamente para sair imediatamente do WM_INPUT
            SetTimer(() => cb.Call(evt), -1)
            return
        }

        ; 3. Procura mapeamentos correspondentes no perfil atual
        mappings := this.config.GetMappings()
        for idx, m in mappings {
            if (m.Get("backend", "") != evt.backend)
                continue
            if (m.Get("deviceId", "") != evt.deviceId)
                continue
            if (m.Get("inputId", "") != evt.inputId)
                continue

            ; Atualiza destaque visual na janela principal (mesmo se pausado, ajuda a testar!)
            if (this.uiHighlightCallback)
                SetTimer(this.uiHighlightCallback.Bind(idx, evt.isDown), -1)

            ; Notifica observadores de mapeamento (ex: janela de Rotação)
            if (evt.isDown && m.Get("enabled", 1) && this.mappingTriggerCallback)
                SetTimer(this.mappingTriggerCallback.Bind(m), -1)

            if (!this.isActive)
                continue

            ; Grupo com hotkeys desativadas bloqueia novos disparos (soltar tecla continua passando!)
            if (evt.isDown && !this.config.IsMappingHotkeysEnabled(m.Get("id", "")))
                continue

            ; Filtro de janela alvo (sempre permite soltar teclas para nunca ficarem presas!)
            if (evt.isDown && !this._MatchesTargetWindow())
                continue

            ; Despacha execução de ação fora do thread WM_INPUT
            SetTimer(ObjBindMethod(this.executor, "HandleMapping", m, evt.isDown), -1)
        }
    }

    _OnKeyboardTriggerHighlight(mappingId, isDown) {
        if (!this.uiHighlightCallback || mappingId = "")
            return
        mappings := this.config.GetMappings()
        for idx, m in mappings {
            if (m.Get("id", "") = mappingId) {
                SetTimer(this.uiHighlightCallback.Bind(idx, isDown), -1)
                break
            }
        }
    }

    _OnGroupRadialTrigger(groupId, isDown) {
        if (this.groupRadialTriggerCallback)
            try this.groupRadialTriggerCallback.Call(groupId, isDown)
    }

    _CanSyncKeyboard() {
        if (!this.isActive || this.detectCallback != "")
            return false
        try {
            if WinActive("ahk_pid " DllCall("GetCurrentProcessId", "UInt"))
                return false
        }
        return this._MatchesTargetWindow()
    }

    _MatchesTargetWindow() {
        target := Trim(this.config.currentProfile.Get("targetWindow", ""))
        if (target = "")
            return true
        try {
            if WinActive(target)
                return true
            ; Também permite digitar apenas o nome do executável (ex: "pxg.exe")
            if !InStr(target, "ahk_") && RegExMatch(target, "i)\.exe$") {
                if WinActive("ahk_exe " target)
                    return true
            }
        }
        return false
    }
}
