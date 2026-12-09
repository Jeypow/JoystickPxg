#Requires AutoHotkey v2.0

/**
 * Janela sobreposta (AlwaysOnTop) transparente de Rotação para um botão de macro cíclica.
 *
 * - Fundo 100% transparente (WS_EX_LAYERED + UpdateLayeredWindow + GDI+ PARGB).
 * - Quantidade de círculos dinâmica = número de ações configuradas na macro do botão.
 * - Círculos preenchidos com 50% de opacidade (cinza translúcido inativo, verde translúcido +5px ativo).
 * - Orientação Vertical ou Horizontal configurável no editor e pelo clique direito.
 * - Tamanho dos círculos configurável pela barrinha (slider) na aba Macro / Sequência.
 * - Suporta múltiplas instâncias simultâneas independentes (GDI+ com contagem de referências).
 */
class RotationWindow {
    static DEFAULT_DIAMETER := 50
    static ACTIVE_BOOST := 5
    static MIN_DIAMETER := 22
    static MAX_DIAMETER := 100
    static PADDING := 8
    static GAP := 8

    ; Cores ARGB (50% de opacidade = 0x80 no preenchimento; fundo totalmente transparente = 0x00000000)
    static COLOR_BG := 0x00000000
    static COLOR_INACTIVE_FILL := 0x80334155
    static COLOR_INACTIVE_BORDER := 0x9994A3B8
    static COLOR_INACTIVE_TEXT := 0xCCF1F5F9
    static COLOR_ACTIVE_FILL := 0x8022C55E
    static COLOR_ACTIVE_BORDER := 0xCC86EFAC
    static COLOR_ACTIVE_TEXT := 0xF0FFFFFF

    ; GDI+ compartilhado entre múltiplas instâncias abertas simultaneamente
    static _gdipRefCount := 0
    static _gdipToken := 0
    static _hGdipMod := 0
    static _imgCache := Map() ; path -> { pBitmap, w, h }

    config := ""
    mappingId := ""
    executor := ""
    onCloseCallback := ""
    onLockCallback := ""
    snapPosCallback := ""
    onToggleGridCallback := ""
    isGridEnabledCallback := ""

    gui := ""
    activeSlot := 0

    _posX := 80
    _posY := 80
    _lastLayout := ""
    _ownsGdiRef := false
    _lastRenderOk := false

    _fnLButtonDown := ""
    _fnExitSizeMove := ""
    _fnMoving := ""
    _fnCooldownTick := ""
    _cdTimerRunning := false
    _styleDlg := ""

    __New(config, mappingId := "", executor := "", onCloseCallback := "", onLockCallback := "") {
        this.config := config
        this.mappingId := mappingId
        this.executor := executor
        this.onCloseCallback := onCloseCallback
        this.onLockCallback := onLockCallback
    }

    SetGridHooks(snapPosCb, toggleGridCb, isGridEnabledCb) {
        this.snapPosCallback := snapPosCb
        this.onToggleGridCallback := toggleGridCb
        this.isGridEnabledCallback := isGridEnabledCb
    }

    GetBounds() {
        layout := this._lastLayout ? this._lastLayout : this.ComputeLayout()
        x := this._posX
        y := this._posY
        if (this.gui) {
            try {
                this.gui.GetPos(&wx, &wy)
                x := wx
                y := wy
                this._posX := wx
                this._posY := wy
            }
        }
        return { x: Integer(x), y: Integer(y), w: layout.width, h: layout.height }
    }

    MoveTo(x, y, persist := true) {
        this._posX := Integer(x)
        this._posY := Integer(y)
        if (this.gui) {
            try this.gui.Move(this._posX, this._posY)
            this.Render()
        }
        if (persist && this.mappingId != "")
            this.config.SetRotationWindowPos(this.mappingId, this._posX, this._posY)
    }

    IsLocked() {
        return this.config.IsRotationLocked()
    }

    CanDragWindow() {
        return !this.IsLocked()
    }

    CanOpenContextMenu() {
        return !this.IsLocked()
    }

    IsOpen() {
        return (this.gui != "")
    }

    GetMapping() {
        if (this.mappingId != "")
            return this.config.FindMappingById(this.mappingId)
        return this.config.FindRotationSyncedMacro()
    }

    GetActionableSteps() {
        return ConfigManager.GetWidgetItems(this.GetMapping())
    }

    GetCircleSize() {
        m := this.GetMapping()
        if (m is Map && m.Has("action") && m["action"] is Map)
            return Max(RotationWindow.MIN_DIAMETER, Min(RotationWindow.MAX_DIAMETER, Integer(m["action"].Get("rotationCircleSize", RotationWindow.DEFAULT_DIAMETER))))
        return RotationWindow.DEFAULT_DIAMETER
    }

    GetShape() {
        m := this.GetMapping()
        if (m is Map && m.Has("action") && m["action"] is Map)
            return ConfigManager.NormalizeShape(m["action"].Get("widgetShape", "circle"))
        return "circle"
    }

    SetShape(shape) {
        norm := ConfigManager.NormalizeShape(shape)
        m := this.GetMapping()
        if (m is Map && m.Has("action") && m["action"] is Map) {
            m["action"]["widgetShape"] := norm
            this.config.SaveProfile()
        }
        if (this.gui)
            this.Render()
    }

    GetSlotShape(slotIndex) {
        steps := this.GetActionableSteps()
        if (slotIndex >= 1 && slotIndex <= steps.Length) {
            overrideShape := ConfigManager.NormalizeShape(steps[slotIndex].Get("circleShape", ""), true)
            if (overrideShape != "")
                return overrideShape
        }
        return this.GetShape()
    }

    GetOrientation() {
        m := this.GetMapping()
        if (m is Map && m.Has("action") && m["action"] is Map) {
            orient := StrLower(Trim(m["action"].Get("rotationOrientation", "vertical")))
            return (orient = "horizontal") ? "horizontal" : "vertical"
        }
        return "vertical"
    }

    SetOrientation(orientation) {
        orient := (StrLower(Trim(orientation)) = "horizontal") ? "horizontal" : "vertical"
        m := this.GetMapping()
        if (m is Map && m.Has("action") && m["action"] is Map) {
            m["action"]["rotationOrientation"] := orient
            this.config.SaveProfile()
        }
        if (this.gui)
            this.Render()
    }

    Show(defaultX := "", defaultY := "") {
        if (this.gui) {
            try {
                this.gui.Show("NA")
                WinSetAlwaysOnTop(1, this.gui.Hwnd)
            }
            this.Render()
            return
        }

        this._AcquireGdiPlus()
        this._BuildGui()

        layout := this.ComputeLayout()
        savedPos := (this.mappingId != "") ? this.config.GetRotationWindowPos(this.mappingId) : ""
        if (savedPos is Map && this._IsPosVisible(savedPos["x"], savedPos["y"], layout.width, layout.height)) {
            this._posX := savedPos["x"]
            this._posY := savedPos["y"]
        } else {
            this._posX := (defaultX != "") ? Integer(defaultX) : 80
            this._posY := (defaultY != "") ? Integer(defaultY) : 80
        }

        this.gui.Show("x" this._posX " y" this._posY " w" layout.width " h" layout.height " NA")
        try WinSetAlwaysOnTop(1, this.gui.Hwnd)
        this.Render()
        this._EnsureCooldownTimer()
    }

    Close() {
        this._StopCooldownTimer()
        if (this._styleDlg) {
            try this._styleDlg.Close()
            this._styleDlg := ""
        }
        this._UnregisterMessageHandlers()

        if (this.gui) {
            this._SaveWindowPos()
            try this.gui.Destroy()
            this.gui := ""
        }

        this._ReleaseGdiPlus()

        if (this.onCloseCallback) {
            cb := this.onCloseCallback
            try cb.Call(this.mappingId)
        }
    }

    SyncFromConfig() {
        steps := this.GetActionableSteps()
        if (this.activeSlot > steps.Length)
            this.activeSlot := 0
        if (this.gui)
            this.Render()
    }

    ActivateSlot(slotIndex) {
        count := this.GetActionableSteps().Length
        if (slotIndex < 1 || slotIndex > count)
            return false
        this.activeSlot := Integer(slotIndex)
        if (this.gui)
            this.Render()
        return true
    }

    /**
     * Ao clicar em um círculo: garante o foco na janela alvo (se configurada),
     * executa a ação real daquele passo, ativa o círculo, aplica os overrides
     * e posiciona o próximo passo do ciclo.
     */
    SelectSlotFromUser(slotIndex) {
        steps := this.GetActionableSteps()
        if (slotIndex < 1 || slotIndex > steps.Length)
            return false
        if (this.GetSlotCooldownInfo(slotIndex).remainingMs > 0)
            return false
        if !this._FocusTargetWindowIfConfigured()
            return false

        m := this.GetMapping()
        if (m is Map && this.executor) {
            if !this.executor.TriggerStepAt(m, slotIndex)
                return false
        }
        this.ActivateSlot(slotIndex)
        this._EnsureCooldownTimer()
        return true
    }

    GetSlotCooldownInfo(slotIndex) {
        m := this.GetMapping()
        if (!this.executor || !(m is Map))
            return { remainingMs: 0, totalMs: 0 }
        mid := m.Get("id", "")
        stepCd := this.executor.GetStepCooldownInfo(mid, slotIndex)
        mapCd := this.executor.GetMappingCooldownInfo(mid)
        return (mapCd.remainingMs > stepCd.remainingMs) ? mapCd : stepCd
    }

    _EnsureCooldownTimer() {
        if (!this.gui) {
            this._StopCooldownTimer()
            return
        }
        hasAny := false
        steps := this.GetActionableSteps()
        loop steps.Length {
            if (this.GetSlotCooldownInfo(A_Index).remainingMs > 0) {
                hasAny := true
                break
            }
        }
        if (hasAny && !this._cdTimerRunning) {
            if (!this._fnCooldownTick)
                this._fnCooldownTick := ObjBindMethod(this, "_OnCooldownTick")
            SetTimer(this._fnCooldownTick, 250)
            this._cdTimerRunning := true
        } else if (!hasAny && this._cdTimerRunning) {
            this._StopCooldownTimer()
        }
    }

    _StopCooldownTimer() {
        if (this._fnCooldownTick)
            SetTimer(this._fnCooldownTick, 0)
        this._cdTimerRunning := false
    }

    _OnCooldownTick() {
        if (!this.gui) {
            this._StopCooldownTimer()
            return
        }
        this.Render()
        this._EnsureCooldownTimer()
    }

    _FocusTargetWindowIfConfigured() {
        target := Trim(this.config.currentProfile.Get("targetWindow", ""))
        if (target = "")
            return true

        specs := [target]
        if !InStr(target, "ahk_") && RegExMatch(target, "i)\.exe$")
            specs.Push("ahk_exe " target)

        for spec in specs {
            try {
                if WinActive(spec)
                    return true
            }
        }
        for spec in specs {
            try {
                if WinExist(spec) {
                    WinActivate(spec)
                    WinWaitActive(spec, , 0.15)
                    return true
                }
            }
        }
        return false
    }

    OnMacroStepExecuted(mappingId, executedStepIdx) {
        m := this.GetMapping()
        if !(m is Map) || m.Get("id", "") != mappingId
            return false
        ok := this.ActivateSlot(executedStepIdx)
        this._EnsureCooldownTimer()
        return ok
    }

    /**
     * Calcula dimensões da janela e posições/tamanhos de todos os círculos
     * conforme a quantidade de ações da macro, tamanho configurado e orientação.
     */
    ComputeLayout() {
        steps := this.GetActionableSteps()
        count := Max(1, steps.Length)
        baseDia := this.GetCircleSize()
        boost := RotationWindow.ACTIVE_BOOST
        pad := RotationWindow.PADDING
        gap := RotationWindow.GAP
        orient := this.GetOrientation()

        slotSpan := baseDia + boost

        if (orient = "horizontal") {
            winW := (2 * pad) + (count * slotSpan) + ((count - 1) * gap)
            winH := (2 * pad) + slotSpan
        } else {
            winW := (2 * pad) + slotSpan
            winH := (2 * pad) + (count * slotSpan) + ((count - 1) * gap)
        }

        circles := []
        loop steps.Length {
            idx := A_Index
            isActive := (this.activeSlot = idx)
            dia := isActive ? (baseDia + boost) : baseDia
            if (orient = "horizontal") {
                cx := pad + ((idx - 1) * (slotSpan + gap)) + (slotSpan / 2.0)
                cy := winH / 2.0
            } else {
                cx := winW / 2.0
                cy := pad + ((idx - 1) * (slotSpan + gap)) + (slotSpan / 2.0)
            }
            circles.Push({
                index: idx,
                cx: cx,
                cy: cy,
                diameter: dia,
                radius: dia / 2.0,
                isActive: isActive
            })
        }

        return {
            width: Integer(winW),
            height: Integer(winH),
            baseDiameter: baseDia,
            orientation: orient,
            circles: circles
        }
    }

    HitTest(x, y) {
        layout := this._lastLayout ? this._lastLayout : this.ComputeLayout()
        for c in layout.circles {
            shape := this.GetSlotShape(c.index)
            if (RotationWindow._HitTestShape(x, y, c, shape))
                return c.index
        }
        return 0
    }

    static _HitTestShape(x, y, c, shape) {
        dx := x - c.cx
        dy := y - c.cy
        r := c.radius
        left := c.cx - r
        top := c.cy - r
        dia := c.diameter

        switch shape {
            case "square", "rounded_square":
                return (Abs(dx) <= (r + 2) && Abs(dy) <= (r + 2))
            case "diamond":
                return ((Abs(dx) / (r + 1.5)) + (Abs(dy) / (r + 1.5))) <= 1.04
            case "triangle", "hexagon":
                poly := RotationWindow._GetShapePolygon(shape, left, top, dia)
                return RotationWindow._PointInPolygon(x, y, poly)
            default:
                return ((dx * dx + dy * dy) <= ((r + 2) * (r + 2)))
        }
    }

    static _GetShapePolygon(shape, left, top, size) {
        cx := left + (size / 2.0)
        cy := top + (size / 2.0)
        r := size / 2.0
        pts := []
        if (shape = "triangle") {
            pts.Push({ x: cx, y: top })
            pts.Push({ x: left + size, y: top + (size * 0.94) })
            pts.Push({ x: left, y: top + (size * 0.94) })
        } else if (shape = "diamond") {
            pts.Push({ x: cx, y: top })
            pts.Push({ x: left + size, y: cy })
            pts.Push({ x: cx, y: top + size })
            pts.Push({ x: left, y: cy })
        } else if (shape = "hexagon") {
            static PI := 3.141592653589793
            loop 6 {
                ang := ((-90.0 + ((A_Index - 1) * 60.0)) * PI) / 180.0
                pts.Push({ x: cx + (r * Cos(ang)), y: cy + (r * Sin(ang)) })
            }
        }
        return pts
    }

    static _PointInPolygon(px, py, poly) {
        inside := false
        n := poly.Length
        if (n < 3)
            return false
        j := n
        loop n {
            i := A_Index
            xi := poly[i].x, yi := poly[i].y
            xj := poly[j].x, yj := poly[j].y
            if (((yi > py) != (yj > py)) && (px < ((xj - xi) * (py - yi) / (yj - yi) + xi)))
                inside := !inside
            j := i
        }
        return inside
    }

    static _BuildShapePath(shape, left, top, size) {
        pPath := 0
        if (DllCall("gdiplus\GdipCreatePath", "Int", 0, "Ptr*", &pPath) != 0 || !pPath)
            return 0

        switch shape {
            case "square":
                DllCall("gdiplus\GdipAddPathRectangle", "Ptr", pPath, "Float", left, "Float", top, "Float", size, "Float", size)

            case "rounded_square":
                rad := Max(2.0, size * 0.22)
                d := rad * 2.0
                DllCall("gdiplus\GdipAddPathArc", "Ptr", pPath, "Float", left, "Float", top, "Float", d, "Float", d, "Float", 180.0, "Float", 90.0)
                DllCall("gdiplus\GdipAddPathArc", "Ptr", pPath, "Float", left + size - d, "Float", top, "Float", d, "Float", d, "Float", 270.0, "Float", 90.0)
                DllCall("gdiplus\GdipAddPathArc", "Ptr", pPath, "Float", left + size - d, "Float", top + size - d, "Float", d, "Float", d, "Float", 0.0, "Float", 90.0)
                DllCall("gdiplus\GdipAddPathArc", "Ptr", pPath, "Float", left, "Float", top + size - d, "Float", d, "Float", d, "Float", 90.0, "Float", 90.0)
                DllCall("gdiplus\GdipClosePathFigure", "Ptr", pPath)

            case "triangle", "diamond", "hexagon":
                poly := RotationWindow._GetShapePolygon(shape, left, top, size)
                ptsBuf := Buffer(poly.Length * 8, 0)
                for idx, pt in poly {
                    off := (idx - 1) * 8
                    NumPut("Float", pt.x, "Float", pt.y, ptsBuf, off)
                }
                DllCall("gdiplus\GdipAddPathPolygon", "Ptr", pPath, "Ptr", ptsBuf, "Int", poly.Length)

            default:
                DllCall("gdiplus\GdipAddPathEllipse", "Ptr", pPath, "Float", left, "Float", top, "Float", size, "Float", size)
        }
        return pPath
    }

    GetSlotLabel(slotIndex) {
        steps := this.GetActionableSteps()
        if (slotIndex < 1 || slotIndex > steps.Length)
            return String(slotIndex)
        step := steps[slotIndex]
        customTxt := Trim(step.Get("circleText", ""))
        if (customTxt != "") {
            if (StrLen(customTxt) <= 12)
                return customTxt
            return SubStr(customTxt, 1, 11) "…"
        }
        return this._FormatStepCircleLabel(step)
    }

    /**
     * Resolve cores ARGB (fill, border, text) de um círculo respeitando opacidade de 50% no inativo,
     * cor personalizada por passo, destaque ativo e contraste automático de texto.
     */
    ResolveStepColors(slotIndex, isActive) {
        steps := this.GetActionableSteps()
        step := (slotIndex >= 1 && slotIndex <= steps.Length) ? steps[slotIndex] : ""

        cHex := (step is Map) ? StepStyleDialog.NormalizeHex(step.Get("circleColor", "")) : ""
        aHex := (step is Map) ? StepStyleDialog.NormalizeHex(step.Get("circleActiveColor", "")) : ""
        tHex := (step is Map) ? StepStyleDialog.NormalizeHex(step.Get("circleTextColor", "")) : ""

        if (isActive) {
            if (aHex != "") {
                rgb := Integer("0x" aHex)
                fillCol := (0xB0 << 24) | rgb
                borderCol := (0xE0 << 24) | RotationWindow._LightenRgb(rgb, 0.50)
            } else if (cHex != "") {
                rgb := RotationWindow._LightenRgb(Integer("0x" cHex), 0.18)
                fillCol := (0xB8 << 24) | rgb
                borderCol := (0xEE << 24) | RotationWindow._LightenRgb(rgb, 0.65)
            } else {
                fillCol := RotationWindow.COLOR_ACTIVE_FILL
                borderCol := RotationWindow.COLOR_ACTIVE_BORDER
            }
        } else {
            if (cHex != "") {
                rgb := Integer("0x" cHex)
                fillCol := (0x80 << 24) | rgb
                borderCol := (0xA6 << 24) | RotationWindow._LightenRgb(rgb, 0.35)
            } else {
                fillCol := RotationWindow.COLOR_INACTIVE_FILL
                borderCol := RotationWindow.COLOR_INACTIVE_BORDER
            }
        }

        if (tHex != "") {
            textAlpha := isActive ? 0xF5 : 0xDC
            textCol := (textAlpha << 24) | Integer("0x" tHex)
        } else {
            bgRgb := fillCol & 0x00FFFFFF
            if (RotationWindow._IsLightRgb(bgRgb)) {
                textCol := ((isActive ? 0xF5 : 0xE6) << 24) | 0x0F172A
            } else {
                textCol := isActive ? RotationWindow.COLOR_ACTIVE_TEXT : RotationWindow.COLOR_INACTIVE_TEXT
            }
        }

        return { fill: fillCol, border: borderCol, text: textCol }
    }

    static _LightenRgb(rgb, factor) {
        r := (rgb >> 16) & 0xFF
        g := (rgb >> 8) & 0xFF
        b := rgb & 0xFF
        nr := Min(255, r + Round((255 - r) * factor))
        ng := Min(255, g + Round((255 - g) * factor))
        nb := Min(255, b + Round((255 - b) * factor))
        return (nr << 16) | (ng << 8) | nb
    }

    static _IsLightRgb(rgb) {
        r := (rgb >> 16) & 0xFF
        g := (rgb >> 8) & 0xFF
        b := rgb & 0xFF
        return ((0.299 * r) + (0.587 * g) + (0.114 * b)) >= 160
    }

    /**
     * Calcula o retângulo de desenho da imagem dentro do círculo conforme o modo ("cover" ou "contain").
     */
    static ComputeImageDrawRect(left, top, dia, imgW, imgH, fitMode := "cover") {
        if (imgW <= 0 || imgH <= 0)
            return { x: left, y: top, w: dia, h: dia }

        if (StrLower(Trim(fitMode)) = "contain") {
            innerDia := dia * 0.86
            scale := Min(innerDia / imgW, innerDia / imgH)
        } else {
            scale := Max(dia / imgW, dia / imgH)
        }

        drawW := imgW * scale
        drawH := imgH * scale
        drawX := left + ((dia - drawW) / 2.0)
        drawY := top + ((dia - drawH) / 2.0)
        return { x: drawX, y: drawY, w: drawW, h: drawH }
    }

    /**
     * Decide se o texto deve ser desenhado sobre o círculo:
     * - Sem foto: sempre desenha (texto customizado ou tecla automática).
     * - Com foto: só desenha se o usuário preencheu um circleText customizado.
     */
    ShouldDrawSlotText(slotIndex, hasImage) {
        if (!hasImage)
            return true
        steps := this.GetActionableSteps()
        if (slotIndex < 1 || slotIndex > steps.Length)
            return false
        return (Trim(steps[slotIndex].Get("circleText", "")) != "")
    }

    _GetStepImageInfo(slotIndex) {
        steps := this.GetActionableSteps()
        if (slotIndex < 1 || slotIndex > steps.Length)
            return ""
        step := steps[slotIndex]
        path := Trim(step.Get("circleImage", ""))
        if (path = "")
            return ""
        cached := RotationWindow._GetCachedImage(path)
        if !(cached is Object)
            return ""
        return {
            pBitmap: cached.pBitmap,
            w: cached.w,
            h: cached.h,
            fit: step.Get("circleImageFit", "cover")
        }
    }

    static _GetCachedImage(path) {
        if (path = "" || !RotationWindow._gdipToken)
            return ""
        if (RotationWindow._imgCache.Has(path))
            return RotationWindow._imgCache[path]
        if !FileExist(path)
            return ""

        pFileImg := 0
        if (DllCall("gdiplus\GdipCreateBitmapFromFile", "WStr", path, "Ptr*", &pFileImg) != 0 || !pFileImg)
            return ""

        imgW := 0, imgH := 0
        DllCall("gdiplus\GdipGetImageWidth", "Ptr", pFileImg, "UInt*", &imgW)
        DllCall("gdiplus\GdipGetImageHeight", "Ptr", pFileImg, "UInt*", &imgH)

        ; Clona para bitmap em memória RAM para liberar imediatamente o arquivo em disco
        pMemBmp := 0
        if (imgW > 0 && imgH > 0
            && DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", imgW, "Int", imgH, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &pMemBmp) = 0
            && pMemBmp) {
            pG := 0
            if (DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", pMemBmp, "Ptr*", &pG) = 0 && pG) {
                DllCall("gdiplus\GdipDrawImageRectI", "Ptr", pG, "Ptr", pFileImg, "Int", 0, "Int", 0, "Int", imgW, "Int", imgH)
                DllCall("gdiplus\GdipDeleteGraphics", "Ptr", pG)
            }
            DllCall("gdiplus\GdipDisposeImage", "Ptr", pFileImg)
            entry := { pBitmap: pMemBmp, w: imgW, h: imgH }
            RotationWindow._imgCache[path] := entry
            return entry
        }

        DllCall("gdiplus\GdipDisposeImage", "Ptr", pFileImg)
        return ""
    }

    static ClearImageCache() {
        for _, entry in RotationWindow._imgCache {
            if (entry && entry.pBitmap)
                try DllCall("gdiplus\GdipDisposeImage", "Ptr", entry.pBitmap)
        }
        RotationWindow._imgCache := Map()
    }

    _DrawShapeImage(pGraphics, pPath, imgInfo, left, top, dia, opacity) {
        if (!pPath)
            return

        state := 0
        DllCall("gdiplus\GdipSaveGraphics", "Ptr", pGraphics, "UInt*", &state)
        DllCall("gdiplus\GdipSetClipPath", "Ptr", pGraphics, "Ptr", pPath, "Int", 0) ; CombineModeReplace
        DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", pGraphics, "Int", 7)       ; HighQualityBicubic

        pAttr := 0
        if (DllCall("gdiplus\GdipCreateImageAttributes", "Ptr*", &pAttr) = 0 && pAttr) {
            cm := Buffer(100, 0)
            NumPut("Float", 1.0, cm, 0)
            NumPut("Float", 1.0, cm, 24)
            NumPut("Float", 1.0, cm, 48)
            NumPut("Float", opacity, cm, 72)
            NumPut("Float", 1.0, cm, 96)
            DllCall("gdiplus\GdipSetImageAttributesColorMatrix", "Ptr", pAttr, "Int", 1, "Int", 1, "Ptr", cm, "Ptr", 0, "Int", 0)

            r := RotationWindow.ComputeImageDrawRect(left, top, dia, imgInfo.w, imgInfo.h, imgInfo.fit)
            DllCall("gdiplus\GdipDrawImageRectRect",
                "Ptr", pGraphics,
                "Ptr", imgInfo.pBitmap,
                "Float", r.x, "Float", r.y, "Float", r.w, "Float", r.h,
                "Float", 0.0, "Float", 0.0, "Float", Float(imgInfo.w), "Float", Float(imgInfo.h),
                "Int", 2, ; UnitPixel
                "Ptr", pAttr,
                "Ptr", 0,
                "Ptr", 0)
            DllCall("gdiplus\GdipDisposeImageAttributes", "Ptr", pAttr)
        }

        DllCall("gdiplus\GdipRestoreGraphics", "Ptr", pGraphics, "UInt", state)
    }

    _FormatStepCircleLabel(step) {
        if (step.Has("kind")) {
            kind := step.Get("kind", "tap")
            if (kind = "mouse")
                return this._ShortMouseLabel(step.Get("mouseButton", "LButton"))
            txt := ConfigManager.FormatStepShort(step)
            return (StrLen(txt) <= 10) ? txt : (SubStr(txt, 1, 9) "…")
        }

        ; Widget de ação única (step é a própria action)
        t := step.Get("type", "key")
        if (t = "mouse")
            return this._ShortMouseLabel(step.Get("mouseButton", "LButton"))
        if (t = "combo") {
            txt := ConfigManager._FormatStepCombo(step)
            return (StrLen(txt) <= 10) ? txt : (SubStr(txt, 1, 9) "…")
        }
        k := Trim(step.Get("key", ""))
        if (k = "") {
            m := this.GetMapping()
            k := (m is Map) ? Trim(m.Get("name", "W")) : "W"
        }
        return (StrLen(k) <= 10) ? k : (SubStr(k, 1, 9) "…")
    }

    _ShortMouseLabel(btn) {
        switch btn {
            case "LButton":   return "LBtn"
            case "RButton":   return "RBtn"
            case "MButton":   return "MBtn"
            case "XButton1":  return "X1"
            case "XButton2":  return "X2"
            case "WheelUp":   return "Scr↑"
            case "WheelDown": return "Scr↓"
            default:          return btn
        }
    }

    /**
     * Renderiza os círculos em um DIBSection 32bpp PARGB (fundo 100% transparente,
     * círculos em 50% de opacidade) e atualiza a janela via UpdateLayeredWindow.
     */
    Render() {
        if (!this.gui || !RotationWindow._gdipToken)
            return

        layout := this.ComputeLayout()
        this._lastLayout := layout
        w := Max(1, layout.width)
        h := Max(1, layout.height)

        ; Lê posição atual da janela antes de atualizar a superfície em camadas
        try {
            this.gui.GetPos(&wx, &wy)
            this._posX := wx
            this._posY := wy
        }

        hMemDC := DllCall("CreateCompatibleDC", "Ptr", 0, "Ptr")
        if (!hMemDC)
            return

        bi := Buffer(40, 0)
        NumPut("UInt", 40, bi, 0)     ; biSize
        NumPut("Int", w, bi, 4)       ; biWidth
        NumPut("Int", -h, bi, 8)      ; biHeight (top-down para casar com Scan0 do GDI+)
        NumPut("UShort", 1, bi, 12)   ; biPlanes
        NumPut("UShort", 32, bi, 14)  ; biBitCount = 32bpp
        NumPut("UInt", 0, bi, 16)     ; biCompression = BI_RGB

        pBits := 0
        hDib := DllCall("CreateDIBSection", "Ptr", hMemDC, "Ptr", bi, "UInt", 0, "Ptr*", &pBits, "Ptr", 0, "UInt", 0, "Ptr")
        if (!hDib || !pBits) {
            DllCall("DeleteDC", "Ptr", hMemDC)
            return
        }

        hOldBmp := DllCall("SelectObject", "Ptr", hMemDC, "Ptr", hDib, "Ptr")

        ; Envolve o buffer DIBSection diretamente como Bitmap PARGB 32bpp (0x000E200B)
        pBitmap := 0
        pGraphics := 0
        if (DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", w, "Int", h, "Int", w * 4, "Int", 0x000E200B, "Ptr", pBits, "Ptr*", &pBitmap) = 0 && pBitmap) {
            if (DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", pBitmap, "Ptr*", &pGraphics) = 0 && pGraphics) {
                DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", pGraphics, "Int", 4)      ; AntiAlias
                DllCall("gdiplus\GdipSetTextRenderingHint", "Ptr", pGraphics, "Int", 4)  ; AntiAlias (preserva canal alpha)
                DllCall("gdiplus\GdipGraphicsClear", "Ptr", pGraphics, "UInt", RotationWindow.COLOR_BG)

                pFontFamily := 0
                DllCall("gdiplus\GdipCreateFontFamilyFromName", "WStr", "Segoe UI", "Ptr", 0, "Ptr*", &pFontFamily)
                pFormat := 0
                DllCall("gdiplus\GdipCreateStringFormat", "Int", 0, "UShort", 0, "Ptr*", &pFormat)
                if (pFormat) {
                    DllCall("gdiplus\GdipSetStringFormatAlign", "Ptr", pFormat, "Int", 1)
                    DllCall("gdiplus\GdipSetStringFormatLineAlign", "Ptr", pFormat, "Int", 1)
                    DllCall("gdiplus\GdipSetStringFormatTrimming", "Ptr", pFormat, "Int", 3)
                }

                for c in layout.circles {
                    cols := this.ResolveStepColors(c.index, c.isActive)
                    fillCol := cols.fill
                    borderCol := cols.border
                    textCol := cols.text

                    left := c.cx - c.radius
                    top := c.cy - c.radius
                    dia := c.diameter
                    shape := this.GetSlotShape(c.index)

                    imgInfo := this._GetStepImageInfo(c.index)
                    hasImage := (imgInfo is Object)
                    cdInfo := this.GetSlotCooldownInfo(c.index)
                    onCd := (cdInfo.remainingMs > 0)
                    borderW := c.isActive ? (hasImage ? 2.6 : 2.2) : 1.6

                    pPath := RotationWindow._BuildShapePath(shape, left, top, dia)
                    if (!pPath)
                        continue

                    pBrush := 0
                    DllCall("gdiplus\GdipCreateSolidFill", "UInt", fillCol, "Ptr*", &pBrush)
                    if (pBrush) {
                        DllCall("gdiplus\GdipFillPath", "Ptr", pGraphics, "Ptr", pBrush, "Ptr", pPath)
                        DllCall("gdiplus\GdipDeleteBrush", "Ptr", pBrush)
                    }

                    if (hasImage) {
                        imgOpacity := onCd ? 0.35 : (c.isActive ? 0.90 : 0.50)
                        this._DrawShapeImage(pGraphics, pPath, imgInfo, left, top, dia, imgOpacity)
                    }

                    if (onCd) {
                        ; Máscara escura recortada na forma + indicador de progresso do cooldown
                        pCdBrush := 0
                        DllCall("gdiplus\GdipCreateSolidFill", "UInt", 0x990F172A, "Ptr*", &pCdBrush)
                        if (pCdBrush) {
                            DllCall("gdiplus\GdipFillPath", "Ptr", pGraphics, "Ptr", pCdBrush, "Ptr", pPath)
                            DllCall("gdiplus\GdipDeleteBrush", "Ptr", pCdBrush)
                        }
                        ratio := Min(1.0, Max(0.0, cdInfo.remainingMs / Max(1.0, Float(cdInfo.totalMs))))
                        if (shape = "circle") {
                            sweep := 360.0 * ratio
                            pArcPen := 0
                            DllCall("gdiplus\GdipCreatePen1", "UInt", 0xE6FBBF24, "Float", 3.0, "Int", 2, "Ptr*", &pArcPen)
                            if (pArcPen) {
                                DllCall("gdiplus\GdipDrawArc", "Ptr", pGraphics, "Ptr", pArcPen,
                                    "Float", left + 1.5, "Float", top + 1.5, "Float", Max(1.0, dia - 3.0), "Float", Max(1.0, dia - 3.0),
                                    "Float", -90.0, "Float", sweep)
                                DllCall("gdiplus\GdipDeletePen", "Ptr", pArcPen)
                            }
                        } else {
                            ; Para formas poligonais: barra de progresso recortada na forma + contorno âmbar
                            cdState := 0
                            DllCall("gdiplus\GdipSaveGraphics", "Ptr", pGraphics, "UInt*", &cdState)
                            DllCall("gdiplus\GdipSetClipPath", "Ptr", pGraphics, "Ptr", pPath, "Int", 0)
                            pBarBrush := 0
                            DllCall("gdiplus\GdipCreateSolidFill", "UInt", 0xCC0F172A, "Ptr*", &pBarBrush)
                            if (pBarBrush) {
                                barH := Max(4.0, dia * 0.14)
                                DllCall("gdiplus\GdipFillRectangle", "Ptr", pGraphics, "Ptr", pBarBrush, "Float", left, "Float", top + dia - barH, "Float", dia, "Float", barH)
                                DllCall("gdiplus\GdipDeleteBrush", "Ptr", pBarBrush)
                            }
                            pProgBrush := 0
                            DllCall("gdiplus\GdipCreateSolidFill", "UInt", 0xE6FBBF24, "Ptr*", &pProgBrush)
                            if (pProgBrush) {
                                barH := Max(4.0, dia * 0.14)
                                DllCall("gdiplus\GdipFillRectangle", "Ptr", pGraphics, "Ptr", pProgBrush, "Float", left, "Float", top + dia - barH, "Float", dia * ratio, "Float", barH)
                                DllCall("gdiplus\GdipDeleteBrush", "Ptr", pProgBrush)
                            }
                            DllCall("gdiplus\GdipRestoreGraphics", "Ptr", pGraphics, "UInt", cdState)

                            pCdPen := 0
                            DllCall("gdiplus\GdipCreatePen1", "UInt", 0xE6FBBF24, "Float", 2.2, "Int", 2, "Ptr*", &pCdPen)
                            if (pCdPen) {
                                DllCall("gdiplus\GdipDrawPath", "Ptr", pGraphics, "Ptr", pCdPen, "Ptr", pPath)
                                DllCall("gdiplus\GdipDeletePen", "Ptr", pCdPen)
                            }
                        }
                    } else {
                        pPen := 0
                        DllCall("gdiplus\GdipCreatePen1", "UInt", borderCol, "Float", borderW, "Int", 2, "Ptr*", &pPen)
                        if (pPen) {
                            DllCall("gdiplus\GdipDrawPath", "Ptr", pGraphics, "Ptr", pPen, "Ptr", pPath)
                            DllCall("gdiplus\GdipDeletePen", "Ptr", pPen)
                        }
                    }

                    DllCall("gdiplus\GdipDeletePath", "Ptr", pPath)

                    if (pFontFamily && pFormat && (onCd || this.ShouldDrawSlotText(c.index, hasImage))) {
                        label := onCd ? ConfigManager.FormatCooldownRemaining(cdInfo.remainingMs) : this.GetSlotLabel(c.index)
                        fontPx := onCd ? Max(9.0, dia * 0.25) : Max(8.0, dia * 0.22)
                        fontStyle := (onCd || c.isActive) ? 1 : 0
                        drawTextCol := onCd ? 0xFFFFFFFF : textCol
                        pFont := 0
                        DllCall("gdiplus\GdipCreateFont", "Ptr", pFontFamily, "Float", fontPx, "Int", fontStyle, "Int", 2, "Ptr*", &pFont)

                        pTextBrush := 0
                        DllCall("gdiplus\GdipCreateSolidFill", "UInt", drawTextCol, "Ptr*", &pTextBrush)

                        if (pFont && pTextBrush) {
                            boxSize := (shape = "triangle") ? (dia * 0.62) : (dia * 0.84)
                            textCy := (shape = "triangle") ? (c.cy + (dia * 0.12)) : c.cy
                            rectF := Buffer(16, 0)
                            NumPut("Float", c.cx - (boxSize / 2.0), "Float", textCy - (boxSize / 2.0), "Float", boxSize, "Float", boxSize, rectF)
                            DllCall("gdiplus\GdipDrawString", "Ptr", pGraphics, "WStr", label, "Int", -1, "Ptr", pFont, "Ptr", rectF, "Ptr", pFormat, "Ptr", pTextBrush)
                        }

                        if (pTextBrush)
                            DllCall("gdiplus\GdipDeleteBrush", "Ptr", pTextBrush)
                        if (pFont)
                            DllCall("gdiplus\GdipDeleteFont", "Ptr", pFont)
                    }
                }

                if (pFormat)
                    DllCall("gdiplus\GdipDeleteStringFormat", "Ptr", pFormat)
                if (pFontFamily)
                    DllCall("gdiplus\GdipDeleteFontFamily", "Ptr", pFontFamily)

                DllCall("gdiplus\GdipDeleteGraphics", "Ptr", pGraphics)
            }
            DllCall("gdiplus\GdipDisposeImage", "Ptr", pBitmap)
        }

        ptDst := Buffer(8, 0)
        NumPut("Int", this._posX, "Int", this._posY, ptDst)
        sz := Buffer(8, 0)
        NumPut("Int", w, "Int", h, sz)
        ptSrc := Buffer(8, 0)
        blend := Buffer(4, 0)
        NumPut("UChar", 0, "UChar", 0, "UChar", 255, "UChar", 1, blend) ; AC_SRC_OVER, alpha 255, AC_SRC_ALPHA

        ok := DllCall("UpdateLayeredWindow",
            "Ptr", this.gui.Hwnd,
            "Ptr", 0,
            "Ptr", ptDst,
            "Ptr", sz,
            "Ptr", hMemDC,
            "Ptr", ptSrc,
            "UInt", 0,
            "Ptr", blend,
            "UInt", 2,
            "Int")
        this._lastRenderOk := (ok != 0)

        DllCall("SelectObject", "Ptr", hMemDC, "Ptr", hOldBmp)
        DllCall("DeleteObject", "Ptr", hDib)
        DllCall("DeleteDC", "Ptr", hMemDC)
    }

    ; =========================================================================
    ; CONSTRUÇÃO DA GUI E EVENTOS
    ; =========================================================================
    _BuildGui() {
        ; +E0x80000 = WS_EX_LAYERED (transparência por pixel sem fundo nem borda).
        ; +E0x08000000 = WS_EX_NOACTIVATE (clicar nos círculos não rouba foco da janela do jogo).
        ; Sem +Owner para não ocultar quando a janela principal vai para a bandeja.
        ; Sem Escape para fechar somente pela opção Fechar no menu direito ou ao fechar o app.
        g := Gui("+AlwaysOnTop -Caption -Border +ToolWindow -DPIScale +E0x80000 +E0x08000000", "Rotação")
        g.OnEvent("Close", (*) => this.Close())
        g.OnEvent("ContextMenu", (guiObj, ctrlObj, item, isRightClick, x, y) => this._OnContextMenu(x, y))

        this.gui := g
        this._RegisterMessageHandlers()
    }

    _RegisterMessageHandlers() {
        this._fnLButtonDown := ObjBindMethod(this, "_OnLButtonDown")
        this._fnExitSizeMove := ObjBindMethod(this, "_OnExitSizeMove")
        this._fnMoving := ObjBindMethod(this, "_OnMoving")

        OnMessage(0x0201, this._fnLButtonDown)  ; WM_LBUTTONDOWN
        OnMessage(0x0232, this._fnExitSizeMove) ; WM_EXITSIZEMOVE
        OnMessage(0x0216, this._fnMoving)       ; WM_MOVING
    }

    _UnregisterMessageHandlers() {
        if (this._fnLButtonDown) {
            OnMessage(0x0201, this._fnLButtonDown, 0)
            this._fnLButtonDown := ""
        }
        if (this._fnExitSizeMove) {
            OnMessage(0x0232, this._fnExitSizeMove, 0)
            this._fnExitSizeMove := ""
        }
        if (this._fnMoving) {
            OnMessage(0x0216, this._fnMoving, 0)
            this._fnMoving := ""
        }
    }

    _OnMoving(wParam, lParam, msg, hwnd) {
        if (!this.gui || hwnd != this.gui.Hwnd || !this.snapPosCallback)
            return
        left := NumGet(lParam, 0, "Int")
        top := NumGet(lParam, 4, "Int")
        right := NumGet(lParam, 8, "Int")
        bottom := NumGet(lParam, 12, "Int")
        w := right - left
        h := bottom - top
        snapped := this.snapPosCallback.Call(this.mappingId, left, top, w, h)
        if (snapped is Object) {
            NumPut("Int", snapped.x, "Int", snapped.y, "Int", snapped.x + w, "Int", snapped.y + h, lParam)
            this._posX := snapped.x
            this._posY := snapped.y
            return true
        }
    }

    _OnExitSizeMove(wParam, lParam, msg, hwnd) {
        if (!this.gui || hwnd != this.gui.Hwnd)
            return
        this._SaveWindowPos()
    }

    _OnLButtonDown(wParam, lParam, msg, hwnd) {
        if (!this.gui || hwnd != this.gui.Hwnd)
            return

        x := this._SignedLowWord(lParam)
        y := this._SignedHighWord(lParam)
        slotIdx := this.HitTest(x, y)

        ; Modo bloqueado: nunca arrasta; clique no círculo executa a ação imediatamente na janela alvo
        if (!this.CanDragWindow()) {
            if (slotIdx > 0)
                this.SelectSlotFromUser(slotIdx)
            return 0
        }

        if (slotIdx <= 0) {
            PostMessage(0x00A1, 2, 0, this.gui.Hwnd) ; WM_NCLBUTTONDOWN, HTCAPTION
            return
        }

        ; Desbloqueado: se arrastar, move a janela; se apenas clicar, executa o círculo
        pt := 0
        DllCall("GetCursorPos", "Int64*", &pt)
        if DllCall("DragDetect", "Ptr", this.gui.Hwnd, "Int64", pt, "Int") {
            PostMessage(0x00A1, 2, 0, this.gui.Hwnd)
            return
        }
        this.SelectSlotFromUser(slotIdx)
    }

    _BuildContextMenu(slotIdx := 0) {
        ctx := Menu()
        m := this.GetMapping()
        steps := this.GetActionableSteps()
        name := (m is Map) ? m.Get("name", "Widget") : "Widget"
        orient := this.GetOrientation()
        curShape := this.GetShape()

        header := name " (" steps.Length (steps.Length = 1 ? " item)" : " itens)")
        ctx.Add(header, (*) => "")
        ctx.Disable(header)
        ctx.Add()

        if (slotIdx >= 1 && slotIdx <= steps.Length) {
            capturedSlot := slotIdx
            styleLbl := (steps.Length = 1) ? "Estilo deste widget..." : ("Estilo deste item (#" slotIdx ")...")
            ctx.Add(styleLbl, ((s, *) => this._OpenStepStyleDialog(s)).Bind(capturedSlot))
            ctx.Add()
        }

        ; Submenu de Forma geométrica do Widget
        shapeMenu := Menu()
        for i, lbl in ConfigManager.SHAPE_LABELS {
            code := ConfigManager.SHAPE_CODES[i]
            shapeMenu.Add(lbl, ((sh, *) => this.SetShape(sh)).Bind(code))
            if (code = curShape)
                shapeMenu.Check(lbl)
        }
        ctx.Add("Forma do widget", shapeMenu)

        if (steps.Length > 1) {
            ctx.Add()
            ctx.Add("Orientação: Vertical", (*) => this.SetOrientation("vertical"))
            ctx.Add("Orientação: Horizontal", (*) => this.SetOrientation("horizontal"))
            if (orient = "horizontal")
                ctx.Check("Orientação: Horizontal")
            else
                ctx.Check("Orientação: Vertical")
        }

        ctx.Add()
        if (this.onToggleGridCallback) {
            ctx.Add("Grid de alinhamento", (*) => this.onToggleGridCallback.Call())
            if (this.isGridEnabledCallback && this.isGridEnabledCallback.Call())
                ctx.Check("Grid de alinhamento")
        }
        ctx.Add("Bloquear widgets", (*) => this._LockRotations())
        ctx.Add("Fechar", (*) => this.Close())
        return ctx
    }

    _LockRotations() {
        if (this.onLockCallback) {
            cb := this.onLockCallback
            cb.Call()
        } else {
            this.config.SetRotationLocked(true)
        }
    }

    _OpenStepStyleDialog(slotIdx) {
        steps := this.GetActionableSteps()
        if (slotIdx < 1 || slotIdx > steps.Length)
            return
        if (this._styleDlg)
            this._styleDlg.Close()

        capturedSlot := slotIdx
        this._styleDlg := StepStyleDialog(
            this.gui ? this.gui.Hwnd : 0,
            slotIdx,
            steps[slotIdx],
            (styleMap) => this._OnStepStyleSaved(capturedSlot, styleMap)
        )
        this._styleDlg.Show()
    }

    _OnStepStyleSaved(slotIdx, styleMap) {
        this._styleDlg := ""
        steps := this.GetActionableSteps()
        if (slotIdx < 1 || slotIdx > steps.Length)
            return
        step := steps[slotIdx]
        step["circleText"] := styleMap.Get("circleText", "")
        step["circleColor"] := styleMap.Get("circleColor", "")
        step["circleActiveColor"] := styleMap.Get("circleActiveColor", "")
        step["circleTextColor"] := styleMap.Get("circleTextColor", "")
        step["circleImage"] := styleMap.Get("circleImage", "")
        step["circleImageFit"] := styleMap.Get("circleImageFit", "cover")
        step["cooldownSec"] := Max(0, Integer(styleMap.Get("cooldownSec", 0)))
        step["circleShape"] := styleMap.Get("circleShape", "")
        this.config.SaveProfile()
        if (this.gui)
            this.Render()
    }

    _OnContextMenu(x, y) {
        if (!this.CanOpenContextMenu())
            return
        slotIdx := this.HitTest(x, y)
        ctx := this._BuildContextMenu(slotIdx)
        try DllCall("SetForegroundWindow", "Ptr", this.gui.Hwnd)
        ctx.Show()
        if (this.gui)
            try WinSetAlwaysOnTop(1, this.gui.Hwnd)
    }

    _SaveWindowPos() {
        if (!this.gui || this.mappingId = "")
            return
        try {
            this.gui.GetPos(&wx, &wy)
            this._posX := wx
            this._posY := wy
            this.config.SetRotationWindowPos(this.mappingId, wx, wy)
        }
    }

    _IsPosVisible(x, y, w, h) {
        vx := SysGet(76) ; SM_XVIRTUALSCREEN
        vy := SysGet(77) ; SM_YVIRTUALSCREEN
        vw := SysGet(78) ; SM_CXVIRTUALSCREEN
        vh := SysGet(79) ; SM_CYVIRTUALSCREEN
        return (x + w > vx + 20 && x < vx + vw - 20 && y + h > vy + 20 && y < vy + vh - 20)
    }

    _SignedLowWord(val) {
        n := val & 0xFFFF
        return (n >= 0x8000) ? (n - 0x10000) : n
    }

    _SignedHighWord(val) {
        n := (val >> 16) & 0xFFFF
        return (n >= 0x8000) ? (n - 0x10000) : n
    }

    ; =========================================================================
    ; GDI+ COMPARTILHADO (REF-COUNTED PARA MÚLTIPLAS JANELAS SIMULTÂNEAS)
    ; =========================================================================
    _AcquireGdiPlus() {
        if (this._ownsGdiRef)
            return
        if (RotationWindow._gdipRefCount = 0) {
            RotationWindow._hGdipMod := DllCall("LoadLibrary", "Str", "gdiplus", "Ptr")
            si := Buffer(A_PtrSize = 8 ? 24 : 16, 0)
            NumPut("UInt", 1, si, 0)
            token := 0
            if (DllCall("gdiplus\GdiplusStartup", "Ptr*", &token, "Ptr", si, "Ptr", 0) = 0)
                RotationWindow._gdipToken := token
        }
        RotationWindow._gdipRefCount += 1
        this._ownsGdiRef := true
    }

    _ReleaseGdiPlus() {
        if (!this._ownsGdiRef)
            return
        this._ownsGdiRef := false
        RotationWindow._gdipRefCount := Max(0, RotationWindow._gdipRefCount - 1)
        if (RotationWindow._gdipRefCount = 0) {
            RotationWindow.ClearImageCache()
            if (RotationWindow._gdipToken) {
                DllCall("gdiplus\GdiplusShutdown", "Ptr", RotationWindow._gdipToken)
                RotationWindow._gdipToken := 0
            }
            if (RotationWindow._hGdipMod) {
                DllCall("FreeLibrary", "Ptr", RotationWindow._hGdipMod)
                RotationWindow._hGdipMod := 0
            }
        }
    }
}
