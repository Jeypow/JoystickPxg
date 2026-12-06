#Requires AutoHotkey v2.0

/**
 * Motor XInput com suporte a XInputGetStateEx (ordinal 100), permitindo capturar
 * TODOS os 15 botões — inclusive o botão Guide / PS (0x0400) — além de gatilhos
 * LT/RT e analógicos com zona morta configurável.
 */
class XInputEngine {
    static BUTTONS := [
        { mask: 0x0001, id: "DPAD_UP",    label: "D-Pad Cima" },
        { mask: 0x0002, id: "DPAD_DOWN",  label: "D-Pad Baixo" },
        { mask: 0x0004, id: "DPAD_LEFT",  label: "D-Pad Esquerda" },
        { mask: 0x0008, id: "DPAD_RIGHT", label: "D-Pad Direita" },
        { mask: 0x0010, id: "START",      label: "Start / Options" },
        { mask: 0x0020, id: "BACK",       label: "Select / Back" },
        { mask: 0x0040, id: "L3",         label: "L3 (Analógico Esq.)" },
        { mask: 0x0080, id: "R3",         label: "R3 (Analógico Dir.)" },
        { mask: 0x0100, id: "LB",         label: "L1 / LB" },
        { mask: 0x0200, id: "RB",         label: "R1 / RB" },
        { mask: 0x0400, id: "GUIDE_PS",   label: "Botão PS / Guide" },
        { mask: 0x1000, id: "A",          label: "X / A" },
        { mask: 0x2000, id: "B",          label: "Bola / B" },
        { mask: 0x4000, id: "X",          label: "Quadrado / X" },
        { mask: 0x8000, id: "Y",          label: "Triângulo / Y" }
    ]

    onEventCallback := ""
    hDll := 0
    fnGetState := 0
    supportsGuide := false
    dllName := ""
    pollIntervalMs := 10
    deadzonePercent := 35
    triggerThreshold := 80 ; 0..255
    _pollFn := ""
    _running := false
    _slots := [] ; slots 0..3

    __New(onEventCallback) {
        this.onEventCallback := onEventCallback
        this._InitDll()
        loop 4 {
            slotIdx := A_Index - 1
            this._slots.Push({
                index: slotIdx,
                deviceId: "XINPUT_" slotIdx,
                name: "Controle XInput #" (slotIdx + 1),
                connected: false,
                lastCheckTick: 0,
                prevActive: Map(),
                stateBuf: Buffer(24, 0) ; 24 bytes seguro para XINPUT_STATE_EX
            })
        }
        this._pollFn := ObjBindMethod(this, "_Poll")
    }

    _InitDll() {
        for name in ["xinput1_4.dll", "xinput1_3.dll", "xinput9_1_0.dll"] {
            h := DllCall("kernel32\LoadLibraryW", "Str", name, "Ptr")
            if !h
                continue
            ; Tenta XInputGetStateEx pelo ordinal 100 (expõe botão Guide/PS 0x0400)
            fnEx := DllCall("kernel32\GetProcAddress", "Ptr", h, "Ptr", 100, "Ptr")
            if (fnEx) {
                this.hDll := h
                this.fnGetState := fnEx
                this.supportsGuide := true
                this.dllName := name " (Ex)"
                return
            }
            fnStd := DllCall("kernel32\GetProcAddress", "Ptr", h, "AStr", "XInputGetState", "Ptr")
            if (fnStd) {
                this.hDll := h
                this.fnGetState := fnStd
                this.supportsGuide := false
                this.dllName := name
                return
            }
            DllCall("kernel32\FreeLibrary", "Ptr", h)
        }
    }

    Start() {
        if (!this.fnGetState || this._running)
            return
        this._running := true
        SetTimer(this._pollFn, this.pollIntervalMs)
    }

    Stop() {
        if !this._running
            return
        this._running := false
        SetTimer(this._pollFn, 0)
    }

    GetDeviceList() {
        arr := []
        for slot in this._slots {
            if !slot.connected
                continue
            arr.Push({
                backend: "XInput",
                deviceId: slot.deviceId,
                name: slot.name (this.supportsGuide ? " [Guide/PS OK]" : ""),
                vid: "XInput",
                pid: "Slot " (slot.index + 1),
                usagePage: this.dllName,
                usage: "15 Botões",
                isXInputAlias: false,
                buttonCount: this.supportsGuide ? 15 : 14,
                valueCount: 6,
                lastRawHex: ""
            })
        }
        return arr
    }

    _Poll() {
        now := A_TickCount
        stickThreshold := Round(32767 * (this.deadzonePercent / 100.0))

        for slot in this._slots {
            ; Slots desconectados são verificados a cada 600ms para economizar CPU
            if (!slot.connected && (now - slot.lastCheckTick) < 600)
                continue
            slot.lastCheckTick := now

            res := DllCall(this.fnGetState, "UInt", slot.index, "Ptr", slot.stateBuf.Ptr, "UInt")
            if (res != 0) {
                if (slot.connected) {
                    slot.connected := false
                    ; Solta botões que estavam ativos se o controle desconectar
                    for inputId, label in slot.prevActive
                        this._Emit(slot, inputId, label, false)
                    slot.prevActive := Map()
                }
                continue
            }

            slot.connected := true
            buf := slot.stateBuf
            wButtons := NumGet(buf, 4, "UShort")
            bLT := NumGet(buf, 6, "UChar")
            bRT := NumGet(buf, 7, "UChar")
            sLX := NumGet(buf, 8, "Short")
            sLY := NumGet(buf, 10, "Short")
            sRX := NumGet(buf, 12, "Short")
            sRY := NumGet(buf, 14, "Short")

            curActive := Map()

            for btn in XInputEngine.BUTTONS {
                if (wButtons & btn.mask)
                    curActive[btn.id] := btn.label
            }

            if (bLT >= this.triggerThreshold)
                curActive["LT"] := "L2 / LT"
            if (bRT >= this.triggerThreshold)
                curActive["RT"] := "R2 / RT"

            if (sLX > stickThreshold)
                curActive["LX_POS"] := "Analógico Esq. Direita"
            else if (sLX < -stickThreshold)
                curActive["LX_NEG"] := "Analógico Esq. Esquerda"

            if (sLY > stickThreshold)
                curActive["LY_POS"] := "Analógico Esq. Cima"
            else if (sLY < -stickThreshold)
                curActive["LY_NEG"] := "Analógico Esq. Baixo"

            if (sRX > stickThreshold)
                curActive["RX_POS"] := "Analógico Dir. Direita"
            else if (sRX < -stickThreshold)
                curActive["RX_NEG"] := "Analógico Dir. Esquerda"

            if (sRY > stickThreshold)
                curActive["RY_POS"] := "Analógico Dir. Cima"
            else if (sRY < -stickThreshold)
                curActive["RY_NEG"] := "Analógico Dir. Baixo"

            ; Emite novos pressionamentos
            for inputId, label in curActive {
                if !slot.prevActive.Has(inputId)
                    this._Emit(slot, inputId, label, true)
            }
            ; Emite solturas
            for inputId, label in slot.prevActive {
                if !curActive.Has(inputId)
                    this._Emit(slot, inputId, label, false)
            }
            slot.prevActive := curActive
        }
    }

    _Emit(slot, inputId, label, isDown) {
        if (this.onEventCallback) {
            this.onEventCallback.Call({
                backend: "XInput",
                deviceId: slot.deviceId,
                deviceName: slot.name,
                inputId: inputId,
                label: label,
                isDown: isDown
            })
        }
    }
}
