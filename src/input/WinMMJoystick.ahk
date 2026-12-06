#Requires AutoHotkey v2.0

/**
 * Motor fallback WinMM (winmm.dll\joyGetPosEx) para controles DirectInput/legados
 * ou virtuais (vJoy, adaptadores USB genéricos, etc.) com até 32 botões, 6 eixos e POV.
 */
class WinMMJoystick {
    static JOY_RETURNALL := 0x000000FF
    static JOYERR_NOERROR := 0

    onEventCallback := ""
    enabled := false ; ativado sob demanda ou em modo universal quando necessário
    pollIntervalMs := 15
    deadzonePercent := 35
    _pollFn := ""
    _running := false
    _slots := []

    __New(onEventCallback) {
        this.onEventCallback := onEventCallback
        loop 16 {
            id := A_Index - 1
            this._slots.Push({
                joyId: id,
                deviceId: "WINMM_" id,
                name: "Joystick WinMM #" (id + 1),
                connected: false,
                lastCheckTick: 0,
                numButtons: 32,
                caps: 0,
                restAxes: Map(),
                prevActive: Map(),
                infoBuf: Buffer(52, 0)
            })
        }
        this._pollFn := ObjBindMethod(this, "_Poll")
    }

    Start() {
        if (this._running)
            return
        this._running := true
        SetTimer(this._pollFn, this.pollIntervalMs)
    }

    Stop() {
        if (!this._running)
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
                backend: "WinMM",
                deviceId: slot.deviceId,
                name: slot.name,
                vid: "WinMM",
                pid: "Joy " (slot.joyId + 1),
                usagePage: "DirectInput",
                usage: slot.numButtons " Botões",
                isXInputAlias: false,
                buttonCount: slot.numButtons,
                valueCount: 6,
                lastRawHex: ""
            })
        }
        return arr
    }

    _QueryCaps(slot) {
        capsBuf := Buffer(728, 0) ; sizeof(JOYCAPSW) = 728
        if (DllCall("winmm\joyGetDevCapsW", "UInt", slot.joyId, "Ptr", capsBuf.Ptr, "UInt", 728, "UInt") = 0) {
            pname := Trim(StrGet(capsBuf.Ptr + 4, 32, "UTF-16"))
            if (pname != "")
                slot.name := pname " (WinMM #" (slot.joyId + 1) ")"
            slot.numButtons := NumGet(capsBuf, 92, "UInt")
            slot.caps := NumGet(capsBuf, 128, "UInt")
        }
    }

    _Poll() {
        if (!this.enabled)
            return

        now := A_TickCount
        threshold := Round(32767 * (this.deadzonePercent / 100.0))

        for slot in this._slots {
            if (!slot.connected && (now - slot.lastCheckTick) < 1000)
                continue
            slot.lastCheckTick := now

            buf := slot.infoBuf
            NumPut("UInt", 52, buf, 0)
            NumPut("UInt", WinMMJoystick.JOY_RETURNALL, buf, 4)

            res := DllCall("winmm\joyGetPosEx", "UInt", slot.joyId, "Ptr", buf.Ptr, "UInt")
            if (res != WinMMJoystick.JOYERR_NOERROR) {
                if (slot.connected) {
                    slot.connected := false
                    for inputId, label in slot.prevActive
                        this._Emit(slot, inputId, label, false)
                    slot.prevActive := Map()
                    slot.restAxes := Map()
                }
                continue
            }

            if (!slot.connected) {
                slot.connected := true
                this._QueryCaps(slot)
                slot.restAxes := Map(
                    "X", NumGet(buf, 8, "UInt"),
                    "Y", NumGet(buf, 12, "UInt"),
                    "Z", NumGet(buf, 16, "UInt"),
                    "R", NumGet(buf, 20, "UInt"),
                    "U", NumGet(buf, 24, "UInt"),
                    "V", NumGet(buf, 28, "UInt")
                )
            }

            curActive := Map()

            ; Botões 1..32
            dwButtons := NumGet(buf, 32, "UInt")
            if (dwButtons != 0) {
                loop 32 {
                    if (dwButtons & (1 << (A_Index - 1)))
                        curActive["BTN_" A_Index] := "Botão " A_Index
                }
            }

            ; Eixos (com base no repouso capturado)
            static axisOffsets := [
                { key: "X", off: 8,  flag: 0 },
                { key: "Y", off: 12, flag: 0 },
                { key: "Z", off: 16, flag: 0x01 },
                { key: "R", off: 20, flag: 0x02 },
                { key: "U", off: 24, flag: 0x04 },
                { key: "V", off: 28, flag: 0x08 }
            ]
            for ax in axisOffsets {
                if (ax.flag != 0 && !(slot.caps & ax.flag))
                    continue
                val := NumGet(buf, ax.off, "UInt")
                rest := slot.restAxes.Get(ax.key, 32767)
                delta := val - rest
                if (delta > threshold)
                    curActive["AXIS_" ax.key "_POS"] := "Eixo " ax.key " (+)"
                else if (-delta > threshold)
                    curActive["AXIS_" ax.key "_NEG"] := "Eixo " ax.key " (-)"
            }

            ; POV / D-Pad
            dwPOV := NumGet(buf, 40, "UInt")
            if (dwPOV != 0xFFFF && dwPOV <= 35999) {
                povDir := WinMMJoystick._PovToDir(dwPOV)
                if (povDir != "")
                    curActive["POV_" povDir.code] := "D-Pad " povDir.name
            }

            for inputId, label in curActive {
                if !slot.prevActive.Has(inputId)
                    this._Emit(slot, inputId, label, true)
            }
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
                backend: "WinMM",
                deviceId: slot.deviceId,
                deviceName: slot.name,
                inputId: inputId,
                label: label,
                isDown: isDown
            })
        }
    }

    static _PovToDir(pov) {
        if (pov >= 33750 || pov < 2250)
            return { code: "UP", name: "Cima" }
        if (pov < 6750)
            return { code: "UP_RIGHT", name: "Cima-Direita" }
        if (pov < 11250)
            return { code: "RIGHT", name: "Direita" }
        if (pov < 15750)
            return { code: "DOWN_RIGHT", name: "Baixo-Direita" }
        if (pov < 20250)
            return { code: "DOWN", name: "Baixo" }
        if (pov < 24750)
            return { code: "DOWN_LEFT", name: "Baixo-Esquerda" }
        if (pov < 29250)
            return { code: "LEFT", name: "Esquerda" }
        return { code: "UP_LEFT", name: "Cima-Esquerda" }
    }
}
