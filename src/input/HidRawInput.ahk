#Requires AutoHotkey v2.0

/**
 * Motor Raw Input HID para AutoHotkey v2.
 *
 * Captura controles em segundo plano (RIDEV_INPUTSINK) usando user32.dll + hid.dll:
 *  - Botões HID em QUALQUER Usage Page (incluindo páginas extras/vendor)
 *  - Eixos analógicos, gatilhos, botões sensíveis à pressão e Hat Switch (D-Pad)
 *  - Fallback de Bits Brutos (RAWBIT) para botões extras do DualShock 3 / controles
 *    que não aparecem nos descritores padrão ou em emuladores comuns.
 */
class HidRawInput {
    static WM_INPUT := 0x00FF
    static WM_INPUT_DEVICE_CHANGE := 0x00FE
    static RID_INPUT := 0x10000003
    static RIDI_PREPARSEDDATA := 0x20000005
    static RIDI_DEVICENAME := 0x20000007
    static RIDI_DEVICEINFO := 0x2000000B
    static RIDEV_INPUTSINK := 0x00000100
    static RIDEV_DEVNOTIFY := 0x00002000
    static RIM_TYPEHID := 2
    static HIDP_STATUS_SUCCESS := 0x00110000

    hwnd := 0
    onEventCallback := ""
    onRawPacketCallback := ""
    devices := Map()           ; hDevice (Int) -> device info object
    devicesById := Map()       ; persistent deviceId -> device info object
    registeredPages := Map()   ; "page:usage" -> true
    ignoreXInputHid := true    ; evita duplicata com XInput em dispositivos com "IG_"
    deadzonePercent := 35
    rawBitDiscovery := false   ; ativa detecção automática de bits brutos (modo aprender/monitor)
    calibrating := false
    watchedRawBits := Map()    ; deviceId -> Map(inputId -> {reportId, byteIdx, mask, lastDown})
    _wmInputHandler := ""
    _wmDevChangeHandler := ""
    _hidLib := 0

    __New(hwnd, onEventCallback, onRawPacketCallback := "") {
        this.hwnd := hwnd
        this.onEventCallback := onEventCallback
        this.onRawPacketCallback := onRawPacketCallback
        this._hidLib := DllCall("LoadLibraryW", "Str", "hid.dll", "Ptr")
        this._wmInputHandler := ObjBindMethod(this, "_OnWmInput")
        this._wmDevChangeHandler := ObjBindMethod(this, "_OnDeviceChange")
    }

    Start() {
        OnMessage(HidRawInput.WM_INPUT, this._wmInputHandler)
        OnMessage(HidRawInput.WM_INPUT_DEVICE_CHANGE, this._wmDevChangeHandler)
        this.RefreshDevices()
    }

    Stop() {
        OnMessage(HidRawInput.WM_INPUT, this._wmInputHandler, 0)
        OnMessage(HidRawInput.WM_INPUT_DEVICE_CHANGE, this._wmDevChangeHandler, 0)
    }

    /**
     * Registra quais sinais RAWBIT devem ser monitorados continuamente (mapeamentos ativos).
     */
    SetWatchedRawBits(mappings) {
        this.watchedRawBits := Map()
        for m in mappings {
            if (m.Get("backend", "") != "HID")
                continue
            inputId := m.Get("inputId", "")
            if !RegExMatch(inputId, "^RAWBIT_R(\d+)_B(\d+)_M(\d+)$", &match)
                continue
            devId := m.Get("deviceId", "")
            if !this.watchedRawBits.Has(devId)
                this.watchedRawBits[devId] := Map()
            this.watchedRawBits[devId][inputId] := {
                reportId: Integer(match[1]),
                byteIdx: Integer(match[2]),
                mask: Integer(match[3]),
                lastDown: false
            }
        }
    }

    /**
     * Inicia calibração de repouso: durante `durationMs`, qualquer bit bruto que oscilar
     * em repouso (ex: giroscópio/acelerômetro/drift) é marcado como ruído e ignorado.
     */
    StartCalibration(durationMs := 500, onDone := "") {
        this.calibrating := true
        for _, dev in this.devices {
            dev.rawBaselines := Map()
            dev.rawNoiseMask := Map()
            for vc in dev.valueCaps
                vc.hasRest := false
        }
        SetTimer(() => this._FinishCalibration(onDone), -durationMs)
    }

    _FinishCalibration(onDone) {
        this.calibrating := false
        if (onDone)
            onDone()
    }

    /**
     * Descobre todos os dispositivos HID conectados e registra Raw Input para
     * gamepads, joysticks, multi-axis, consumer controls e coleções Sony/DualShock.
     */
    RefreshDevices() {
        ; Registra coleções padrão de controles sempre
        this._RegisterUsage(0x01, 0x04) ; Generic Desktop -> Joystick
        this._RegisterUsage(0x01, 0x05) ; Generic Desktop -> Game Pad
        this._RegisterUsage(0x01, 0x08) ; Generic Desktop -> Multi-axis Controller
        this._RegisterUsage(0x0C, 0x01) ; Consumer -> Consumer Control (botões extras/mídia)

        numDevices := 0
        elemSize := A_PtrSize * 2 ; RAWINPUTDEVICELIST: HANDLE hDevice + DWORD dwType (+ pad x64)
        res := DllCall("user32\GetRawInputDeviceList", "Ptr", 0, "UInt*", &numDevices, "UInt", elemSize, "UInt")
        if (res = 0xFFFFFFFF || numDevices = 0)
            return

        listBuf := Buffer(numDevices * elemSize, 0)
        res := DllCall("user32\GetRawInputDeviceList", "Ptr", listBuf.Ptr, "UInt*", &numDevices, "UInt", elemSize, "UInt")
        if (res = 0xFFFFFFFF)
            return

        seenHandles := Map()
        idCounts := Map()

        loop numDevices {
            offset := (A_Index - 1) * elemSize
            hDevice := NumGet(listBuf, offset, "Ptr")
            dwType := NumGet(listBuf, offset + A_PtrSize, "UInt")
            if (dwType != HidRawInput.RIM_TYPEHID)
                continue

            seenHandles[hDevice] := true
            if this.devices.Has(hDevice)
                continue

            dev := this._InspectHidDevice(hDevice, idCounts)
            if !dev
                continue

            ; Ignora teclado/mouse HID puros; registra controles e dispositivos Sony/Vendor relevantes
            if (dev.usagePage = 0x01 && (dev.usage = 0x02 || dev.usage = 0x06))
                continue

            this.devices[hDevice] := dev
            this.devicesById[dev.deviceId] := dev

            ; Se for controle Sony (VID 0x054C) ou coleção de jogo/vendor com botões, garante registro
            if (dev.vid = 0x054C || dev.usagePage = 0x01 || dev.usagePage = 0x05 || dev.usagePage >= 0xFF00) {
                if (dev.usagePage != 0x01 || (dev.usage != 0x02 && dev.usage != 0x06))
                    this._RegisterUsage(dev.usagePage, dev.usage)
            }
        }

        ; Remove dispositivos desconectados
        toRemove := []
        for hDev, _ in this.devices {
            if !seenHandles.Has(hDev)
                toRemove.Push(hDev)
        }
        for hDev in toRemove {
            dev := this.devices[hDev]
            this.devices.Delete(hDev)
            if this.devicesById.Has(dev.deviceId)
                this.devicesById.Delete(dev.deviceId)
        }
    }

    GetDeviceList() {
        arr := []
        for _, dev in this.devices {
            arr.Push({
                backend: "HID",
                deviceId: dev.deviceId,
                name: dev.name,
                vid: Format("{:04X}", dev.vid),
                pid: Format("{:04X}", dev.pid),
                usagePage: Format("0x{:02X}", dev.usagePage),
                usage: Format("0x{:02X}", dev.usage),
                isXInputAlias: dev.isXInputAlias,
                buttonCount: dev.totalButtons,
                valueCount: dev.valueCaps.Length,
                lastRawHex: dev.lastRawHex
            })
        }
        return arr
    }

    _RegisterUsage(usagePage, usage) {
        key := usagePage ":" usage
        if this.registeredPages.Has(key)
            return true

        ridSize := 8 + A_PtrSize ; RAWINPUTDEVICE: UShort + UShort + UInt + HWND
        rid := Buffer(ridSize, 0)
        NumPut("UShort", usagePage, rid, 0)
        NumPut("UShort", usage, rid, 2)
        NumPut("UInt", HidRawInput.RIDEV_INPUTSINK | HidRawInput.RIDEV_DEVNOTIFY, rid, 4)
        NumPut("Ptr", this.hwnd, rid, 8)

        ok := DllCall("user32\RegisterRawInputDevices", "Ptr", rid.Ptr, "UInt", 1, "UInt", ridSize, "Int")
        if (ok)
            this.registeredPages[key] := true
        return ok
    }

    _InspectHidDevice(hDevice, idCounts) {
        ; 1. RID_DEVICE_INFO (32 bytes)
        infoBuf := Buffer(32, 0)
        NumPut("UInt", 32, infoBuf, 0)
        cbSize := 32
        if (DllCall("user32\GetRawInputDeviceInfoW", "Ptr", hDevice, "UInt", HidRawInput.RIDI_DEVICEINFO, "Ptr", infoBuf.Ptr, "UInt*", &cbSize, "UInt") = 0xFFFFFFFF)
            return ""

        dwType := NumGet(infoBuf, 4, "UInt")
        if (dwType != HidRawInput.RIM_TYPEHID)
            return ""

        vid := NumGet(infoBuf, 8, "UInt")
        pid := NumGet(infoBuf, 12, "UInt")
        ver := NumGet(infoBuf, 16, "UInt")
        usagePage := NumGet(infoBuf, 20, "UShort")
        usage := NumGet(infoBuf, 22, "UShort")

        ; 2. Device Path (RIDI_DEVICENAME)
        nameLen := 0
        DllCall("user32\GetRawInputDeviceInfoW", "Ptr", hDevice, "UInt", HidRawInput.RIDI_DEVICENAME, "Ptr", 0, "UInt*", &nameLen, "UInt")
        devPath := ""
        if (nameLen > 0) {
            pathBuf := Buffer(nameLen * 2, 0)
            if (DllCall("user32\GetRawInputDeviceInfoW", "Ptr", hDevice, "UInt", HidRawInput.RIDI_DEVICENAME, "Ptr", pathBuf.Ptr, "UInt*", &nameLen, "UInt") != 0xFFFFFFFF)
                devPath := StrGet(pathBuf, "UTF-16")
        }

        isXInputAlias := InStr(devPath, "IG_") > 0

        ; 3. Nome amigável via HidD_GetProductString (acesso 0 não bloqueia o controle!)
        friendlyName := this._QueryProductName(devPath, vid, pid, usagePage, usage)

        ; 4. Preparsed Data (RIDI_PREPARSEDDATA)
        ppSize := 0
        DllCall("user32\GetRawInputDeviceInfoW", "Ptr", hDevice, "UInt", HidRawInput.RIDI_PREPARSEDDATA, "Ptr", 0, "UInt*", &ppSize, "UInt")
        preparsed := ""
        buttonUsagePages := []
        valueCaps := []
        totalButtons := 0

        if (ppSize > 0) {
            preparsed := Buffer(ppSize, 0)
            if (DllCall("user32\GetRawInputDeviceInfoW", "Ptr", hDevice, "UInt", HidRawInput.RIDI_PREPARSEDDATA, "Ptr", preparsed.Ptr, "UInt*", &ppSize, "UInt") != 0xFFFFFFFF) {
                this._ParseHidCapabilities(preparsed, &buttonUsagePages, &valueCaps, &totalButtons)
            } else {
                preparsed := ""
            }
        }

        ; Gera ID persistente estável entre reconexões
        baseId := Format("HID_{:04X}_{:04X}_P{:02X}U{:02X}", vid, pid, usagePage, usage)
        idx := idCounts.Get(baseId, 0) + 1
        idCounts[baseId] := idx
        deviceId := (idx = 1) ? baseId : baseId "#" idx

        return {
            hDevice: hDevice,
            deviceId: deviceId,
            name: friendlyName,
            path: devPath,
            vid: vid,
            pid: pid,
            ver: ver,
            usagePage: usagePage,
            usage: usage,
            isXInputAlias: isXInputAlias,
            preparsed: preparsed,
            buttonUsagePages: buttonUsagePages,
            valueCaps: valueCaps,
            totalButtons: totalButtons,
            prevButtons: Map(),
            prevValues: Map(),
            rawBaselines: Map(),
            rawNoiseMask: Map(),
            rawSampleCount: Map(),
            lastRawHex: ""
        }
    }

    _QueryProductName(devPath, vid, pid, usagePage, usage) {
        prodName := ""
        if (devPath != "") {
            ; FILE_SHARE_READ | FILE_SHARE_WRITE = 3, OPEN_EXISTING = 3, dwDesiredAccess = 0
            hFile := DllCall("kernel32\CreateFileW", "Str", devPath, "UInt", 0, "UInt", 3, "Ptr", 0, "UInt", 3, "UInt", 0, "Ptr", 0, "Ptr")
            if (hFile != -1 && hFile != 0) {
                nameBuf := Buffer(256, 0)
                if DllCall("hid\HidD_GetProductString", "Ptr", hFile, "Ptr", nameBuf.Ptr, "UInt", 256, "Int")
                    prodName := Trim(StrGet(nameBuf, "UTF-16"))
                DllCall("kernel32\CloseHandle", "Ptr", hFile)
            }
        }

        if (prodName != "")
            return prodName

        ; Fallback com identificação conhecida para DualShock / PlayStation
        if (vid = 0x054C) {
            if (pid = 0x0268)
                return "DualShock 3 (PS3)"
            if (pid = 0x05C4 || pid = 0x09CC)
                return "DualShock 4 (PS4)"
            if (pid = 0x0CE6 || pid = 0x0DF2)
                return "DualSense (PS5)"
            return Format("Sony Controller ({:04X})", pid)
        }
        return Format("HID {:04X}:{:04X} (P{:02X}/U{:02X})", vid, pid, usagePage, usage)
    }

    _ParseHidCapabilities(preparsed, &buttonUsagePages, &valueCaps, &totalButtons) {
        capsBuf := Buffer(64, 0) ; HIDP_CAPS = 64 bytes
        status := DllCall("hid\HidP_GetCaps", "Ptr", preparsed.Ptr, "Ptr", capsBuf.Ptr, "UInt")
        if (status != HidRawInput.HIDP_STATUS_SUCCESS)
            return

        numBtnCaps := NumGet(capsBuf, 46, "UShort")
        numValCaps := NumGet(capsBuf, 48, "UShort")

        ; Botões (HIDP_BUTTON_CAPS = 72 bytes cada)
        seenPages := Map()
        if (numBtnCaps > 0) {
            btnBuf := Buffer(numBtnCaps * 72, 0)
            count := numBtnCaps
            if (DllCall("hid\HidP_GetButtonCaps", "Int", 0, "Ptr", btnBuf.Ptr, "UShort*", &count, "Ptr", preparsed.Ptr, "UInt") = HidRawInput.HIDP_STATUS_SUCCESS) {
                loop count {
                    off := (A_Index - 1) * 72
                    uPage := NumGet(btnBuf, off + 0, "UShort")
                    isRange := NumGet(btnBuf, off + 12, "UChar")
                    uMin := NumGet(btnBuf, off + 56, "UShort")
                    uMax := NumGet(btnBuf, off + 58, "UShort")
                    if !seenPages.Has(uPage) {
                        seenPages[uPage] := true
                        buttonUsagePages.Push(uPage)
                    }
                    totalButtons += isRange ? (uMax - uMin + 1) : 1
                }
            }
        }

        ; Valores / Eixos / POV / Pressão (HIDP_VALUE_CAPS = 72 bytes cada)
        if (numValCaps > 0) {
            valBuf := Buffer(numValCaps * 72, 0)
            count := numValCaps
            if (DllCall("hid\HidP_GetValueCaps", "Int", 0, "Ptr", valBuf.Ptr, "UShort*", &count, "Ptr", preparsed.Ptr, "UInt") = HidRawInput.HIDP_STATUS_SUCCESS) {
                loop count {
                    off := (A_Index - 1) * 72
                    uPage := NumGet(valBuf, off + 0, "UShort")
                    linkCol := NumGet(valBuf, off + 6, "UShort")
                    isRange := NumGet(valBuf, off + 12, "UChar")
                    bitSize := NumGet(valBuf, off + 18, "UShort")
                    logMin := NumGet(valBuf, off + 40, "Int")
                    logMax := NumGet(valBuf, off + 44, "Int")
                    uMin := NumGet(valBuf, off + 56, "UShort")
                    uMax := isRange ? NumGet(valBuf, off + 58, "UShort") : uMin

                    if (logMax <= logMin) {
                        logMin := 0
                        logMax := (bitSize >= 1 && bitSize <= 16) ? ((1 << bitSize) - 1) : 255
                    }

                    ; Evita explodir se um descritor vendor tiver range enorme
                    if (uMax - uMin > 32)
                        uMax := uMin + 32

                    u := uMin
                    while (u <= uMax) {
                        isHat := (uPage = 0x01 && u = 0x39)
                        valueCaps.Push({
                            usagePage: uPage,
                            usage: u,
                            linkCol: linkCol,
                            bitSize: bitSize,
                            logMin: logMin,
                            logMax: logMax,
                            range: Max(1, logMax - logMin),
                            isHat: isHat,
                            hasRest: false,
                            restValue: (logMin + logMax) // 2,
                            label: HidRawInput._GetUsageLabel(uPage, u)
                        })
                        u += 1
                    }
                }
            }
        }
    }

    _OnDeviceChange(wParam, lParam, msg, hwnd) {
        ; Atualiza lista de dispositivos quando um controle é plugado/desplugado
        SetTimer(() => this.RefreshDevices(), -150)
    }

    _OnWmInput(wParam, lParam, msg, hwnd) {
        headerSize := 8 + A_PtrSize * 2 ; 16 (x86) ou 24 (x64)
        cbSize := 0
        if (DllCall("user32\GetRawInputData", "Ptr", lParam, "UInt", HidRawInput.RID_INPUT, "Ptr", 0, "UInt*", &cbSize, "UInt", headerSize, "UInt") != 0 || cbSize <= headerSize)
            return

        rawBuf := Buffer(cbSize, 0)
        if (DllCall("user32\GetRawInputData", "Ptr", lParam, "UInt", HidRawInput.RID_INPUT, "Ptr", rawBuf.Ptr, "UInt*", &cbSize, "UInt", headerSize, "UInt") = 0xFFFFFFFF)
            return

        dwType := NumGet(rawBuf, 0, "UInt")
        if (dwType != HidRawInput.RIM_TYPEHID)
            return

        hDevice := NumGet(rawBuf, 8, "Ptr")
        if !this.devices.Has(hDevice) {
            this.RefreshDevices()
            if !this.devices.Has(hDevice)
                return
        }

        dev := this.devices[hDevice]
        if (this.ignoreXInputHid && dev.isXInputAlias)
            return

        dwSizeHid := NumGet(rawBuf, headerSize, "UInt")
        dwCount := NumGet(rawBuf, headerSize + 4, "UInt")
        if (dwSizeHid = 0 || dwCount = 0)
            return

        dataBase := rawBuf.Ptr + headerSize + 8
        loop dwCount {
            reportPtr := dataBase + (A_Index - 1) * dwSizeHid
            this._ProcessReport(dev, reportPtr, dwSizeHid)
        }
    }

    _ProcessReport(dev, reportPtr, reportLen) {
        standardChanged := false

        ; 1. Atualiza string hex para o Monitor ao Vivo (somente se alguém estiver ouvindo ou descobrindo)
        if (this.onRawPacketCallback || this.rawBitDiscovery) {
            hexStr := ""
            maxShow := Min(reportLen, 48)
            loop maxShow {
                b := NumGet(reportPtr + (A_Index - 1), "UChar")
                hexStr .= Format("{:02X} ", b)
            }
            dev.lastRawHex := RTrim(hexStr)
            if (this.onRawPacketCallback)
                this.onRawPacketCallback.Call(dev, reportPtr, reportLen)
        }

        ; 2. Botões HID padronizados (em todas as Usage Pages do dispositivo)
        if (dev.preparsed is Buffer && dev.buttonUsagePages.Length > 0) {
            curButtons := Map()
            for uPage in dev.buttonUsagePages {
                maxUsages := 64
                usageBuf := Buffer(maxUsages * 2, 0)
                usageLen := maxUsages
                status := DllCall("hid\HidP_GetUsages",
                    "Int", 0,
                    "UShort", uPage,
                    "UShort", 0,
                    "Ptr", usageBuf.Ptr,
                    "UInt*", &usageLen,
                    "Ptr", dev.preparsed.Ptr,
                    "Ptr", reportPtr,
                    "UInt", reportLen,
                    "UInt")
                if (status = HidRawInput.HIDP_STATUS_SUCCESS && usageLen > 0) {
                    loop usageLen {
                        u := NumGet(usageBuf, (A_Index - 1) * 2, "UShort")
                        inputId := (uPage = 0x09)
                            ? "BTN_" u
                            : Format("BTN_P{:02X}_{}", uPage, u)
                        curButtons[inputId] := (uPage = 0x09)
                            ? "Botão " u
                            : Format("Botão Extra P{:02X}:{}", uPage, u)
                    }
                }
            }

            ; Novos pressionamentos
            for inputId, label in curButtons {
                if !dev.prevButtons.Has(inputId) {
                    standardChanged := true
                    this._Emit(dev, inputId, label, true)
                }
            }
            ; Solturas
            for inputId, label in dev.prevButtons {
                if !curButtons.Has(inputId) {
                    standardChanged := true
                    this._Emit(dev, inputId, label, false)
                }
            }
            dev.prevButtons := curButtons
        }

        ; 3. Valores HID (Hat Switch / D-Pad, Analógicos, Gatilhos, Pressão)
        if (dev.preparsed is Buffer && dev.valueCaps.Length > 0) {
            curValues := Map()
            for vc in dev.valueCaps {
                rawVal := 0
                status := DllCall("hid\HidP_GetUsageValue",
                    "Int", 0,
                    "UShort", vc.usagePage,
                    "UShort", vc.linkCol,
                    "UShort", vc.usage,
                    "UInt*", &rawVal,
                    "Ptr", dev.preparsed.Ptr,
                    "Ptr", reportPtr,
                    "UInt", reportLen,
                    "UInt")
                if (status != HidRawInput.HIDP_STATUS_SUCCESS)
                    continue

                ; Sign-extend quando LogicalMin < 0
                val := rawVal
                if (vc.logMin < 0 && vc.bitSize > 0 && vc.bitSize < 32) {
                    signBit := 1 << (vc.bitSize - 1)
                    if (val >= signBit)
                        val -= (1 << vc.bitSize)
                }

                if (vc.isHat) {
                    dir := HidRawInput._HatToDirection(val, vc.logMin, vc.logMax)
                    if (dir != "") {
                        id := "POV_" dir.code
                        curValues[id] := "D-Pad " dir.name
                    }
                } else {
                    if (!vc.hasRest || this.calibrating) {
                        vc.restValue := val
                        vc.hasRest := true
                        continue
                    }
                    threshold := Max(2, Round(vc.range * (this.deadzonePercent / 100.0)))
                    delta := val - vc.restValue
                    if (delta > threshold) {
                        id := Format("AXIS_P{:02X}U{:02X}_POS", vc.usagePage, vc.usage)
                        curValues[id] := vc.label " (+)"
                    } else if (-delta > threshold) {
                        id := Format("AXIS_P{:02X}U{:02X}_NEG", vc.usagePage, vc.usage)
                        curValues[id] := vc.label " (-)"
                    }
                }
            }

            for inputId, label in curValues {
                if !dev.prevValues.Has(inputId) {
                    standardChanged := true
                    this._Emit(dev, inputId, label, true)
                }
            }
            for inputId, label in dev.prevValues {
                if !curValues.Has(inputId) {
                    standardChanged := true
                    this._Emit(dev, inputId, label, false)
                }
            }
            dev.prevValues := curValues
        }

        ; 4. Motor de Bits Brutos (RAWBIT) — captura botões ocultos / extras do DualShock 3!
        this._ProcessRawBits(dev, reportPtr, reportLen, standardChanged)
    }

    _ProcessRawBits(dev, reportPtr, reportLen, standardChanged) {
        if (reportLen < 2)
            return

        reportId := NumGet(reportPtr, "UChar")

        ; Inicializa baseline para este ReportID
        if !dev.rawBaselines.Has(reportId) {
            baseArr := []
            noiseArr := []
            loop reportLen {
                baseArr.Push(NumGet(reportPtr + (A_Index - 1), "UChar"))
                noiseArr.Push(0)
            }
            dev.rawBaselines[reportId] := baseArr
            dev.rawNoiseMask[reportId] := noiseArr
            dev.rawSampleCount[reportId] := 1
            return
        }

        baseArr := dev.rawBaselines[reportId]
        noiseArr := dev.rawNoiseMask[reportId]
        if (baseArr.Length != reportLen)
            return

        ; Durante calibração (ou nos 6 primeiros pacotes), marca bits oscilantes como ruído
        samples := dev.rawSampleCount.Get(reportId, 1)
        if (this.calibrating || samples < 6) {
            dev.rawSampleCount[reportId] := samples + 1
            loop reportLen {
                idx := A_Index
                if (idx = 1) ; ReportID
                    continue
                curByte := NumGet(reportPtr + (idx - 1), "UChar")
                diff := curByte ^ baseArr[idx]
                if (diff != 0)
                    noiseArr[idx] := noiseArr[idx] | diff
            }
            return
        }

        ; A) Avalia todos os RAWBITs já mapeados pelo usuário (sempre ativos!)
        if this.watchedRawBits.Has(dev.deviceId) {
            for inputId, spec in this.watchedRawBits[dev.deviceId] {
                if (spec.reportId != reportId || spec.byteIdx >= reportLen)
                    continue
                curByte := NumGet(reportPtr + spec.byteIdx, "UChar")
                baseByte := baseArr[spec.byteIdx + 1]
                isDown := ((curByte & spec.mask) != (baseByte & spec.mask))
                if (isDown != spec.lastDown) {
                    spec.lastDown := isDown
                    label := Format("Raw Bit R{} B{}.0x{:02X}", spec.reportId, spec.byteIdx, spec.mask)
                    this._Emit(dev, inputId, label, isDown)
                }
            }
        }

        ; B) No modo Descoberta/Aprender, se nenhum botão/eixo HID padrão mudou,
        ;    detecta automaticamente qualquer bit bruto limpo que mudou!
        if (this.rawBitDiscovery && !standardChanged) {
            loop reportLen - 1 {
                byteIdx := A_Index ; 1-based byte offset (pula byte 0 = ReportID)
                curByte := NumGet(reportPtr + byteIdx, "UChar")
                baseByte := baseArr[byteIdx + 1]
                noise := noiseArr[byteIdx + 1]
                diff := (curByte ^ baseByte) & (~noise & 0xFF)
                if (diff = 0)
                    continue

                ; Checa se é mudança de bit discreta (1 ou 2 bits mudando, não ruído analógico inteiro)
                bitCount := 0
                loop 8 {
                    if (diff & (1 << (A_Index - 1)))
                        bitCount += 1
                }
                if (bitCount >= 1 && bitCount <= 2) {
                    loop 8 {
                        bitNum := A_Index - 1
                        mask := 1 << bitNum
                        if (diff & mask) {
                            inputId := Format("RAWBIT_R{}_B{}_M{}", reportId, byteIdx, mask)
                            label := Format("Botão Raw R{} B{}.b{}", reportId, byteIdx, bitNum)
                            this._Emit(dev, inputId, label, true)
                            break
                        }
                    }
                    break
                }
            }
        }
    }

    _Emit(dev, inputId, label, isDown) {
        if (this.onEventCallback) {
            this.onEventCallback.Call({
                backend: "HID",
                deviceId: dev.deviceId,
                deviceName: dev.name,
                inputId: inputId,
                label: label,
                isDown: isDown
            })
        }
    }

    static _HatToDirection(val, logMin, logMax) {
        if (val < logMin || val > logMax)
            return ""
        idx := val - logMin
        span := logMax - logMin + 1
        if (span = 8) {
            static dirs8 := [
                { code: "UP", name: "Cima" },
                { code: "UP_RIGHT", name: "Cima-Direita" },
                { code: "RIGHT", name: "Direita" },
                { code: "DOWN_RIGHT", name: "Baixo-Direita" },
                { code: "DOWN", name: "Baixo" },
                { code: "DOWN_LEFT", name: "Baixo-Esquerda" },
                { code: "LEFT", name: "Esquerda" },
                { code: "UP_LEFT", name: "Cima-Esquerda" }
            ]
            return (idx >= 0 && idx < 8) ? dirs8[idx + 1] : ""
        } else if (span = 4) {
            static dirs4 := [
                { code: "UP", name: "Cima" },
                { code: "RIGHT", name: "Direita" },
                { code: "DOWN", name: "Baixo" },
                { code: "LEFT", name: "Esquerda" }
            ]
            return (idx >= 0 && idx < 4) ? dirs4[idx + 1] : ""
        }
        return ""
    }

    static _GetUsageLabel(usagePage, usage) {
        if (usagePage = 0x01) {
            static names := Map(
                0x30, "Eixo X",
                0x31, "Eixo Y",
                0x32, "Eixo Z",
                0x33, "Eixo Rx",
                0x34, "Eixo Ry",
                0x35, "Eixo Rz",
                0x36, "Slider",
                0x37, "Dial",
                0x38, "Wheel",
                0x39, "D-Pad"
            )
            if names.Has(usage)
                return names[usage]
        }
        return Format("Eixo P{:02X}:U{:02X}", usagePage, usage)
    }
}
