#Requires AutoHotkey v2.0

/**
 * Menu Radial Flutuante estilo OPie (World of Warcraft) renderizado em GDI+ transparente.
 *
 * - Anel central luminoso com ponteiro direcional (chevron) girando suavemente em direção ao mouse.
 * - Exibe todos os widgets de uma Pasta/Grupo distribuídos em círculo a partir do topo (-90°).
 * - Preserva foto, cor, forma geométrica, texto e contagem regressiva de cooldown real de cada widget.
 * - Suporta dois modos:
 *     * "hold_release" (OPie clássico): abre ao segurar a tecla, aponta o mouse e executa ao soltar.
 *     * "toggle_click" (clique): abre ao clicar na Pasta ou apertar a tecla, clica no item e fecha.
 * - Nunca rouba foco da janela alvo (WS_EX_LAYERED | WS_EX_TOPMOST | WS_EX_NOACTIVATE).
 */
class RadialRingWindow {
    static PI := 3.141592653589793
    static DEADZONE_RADIUS := 26
    static HOVER_GROW := 6

    config := ""
    executor := ""
    onExecutedCallback := ""
    onClosedCallback := ""

    gui := ""
    groupId := ""
    mode := "toggle_click"
    selectedIndex := 0
    pointerAngleRad := 1.5707963 ; aponta para baixo por padrão (como na referência OPie)
    pointerActive := false

    _centerX := 0
    _centerY := 0
    _winX := 0
    _winY := 0
    _lastLayout := ""
    _items := [] ; Array de { mappingId, mapping }
    _ownsGdiRef := false
    _fnTrackTick := ""
    _fnLButtonDown := ""
    _fnRButtonDown := ""
    _fnEscHotkey := false
    _openedTick := 0
    _tracking := false

    __New(config, executor, onExecutedCallback := "", onClosedCallback := "") {
        this.config := config
        this.executor := executor
        this.onExecutedCallback := onExecutedCallback
        this.onClosedCallback := onClosedCallback
    }

    IsOpen() {
        return (this.gui != "")
    }

    GetCurrentGroupId() {
        return this.groupId
    }

    /**
     * Calcula a geometria completa da roda radial para N widgets.
     */
    static ComputeRingLayout(itemCount, radius := 115, itemSize := 52) {
        cnt := Max(0, Integer(itemCount))
        rad := Max(65, Min(240, Integer(radius)))
        sz := Max(32, Min(96, Integer(itemSize)))
        ; Garante que itens não se sobreponham quando há muitos widgets na pasta
        if (cnt > 1) {
            minRad := Ceil(((sz + 14) * cnt) / (2.0 * RadialRingWindow.PI))
            if (rad < minRad)
                rad := Min(280, minRad)
        }
        pad := Integer(Ceil(sz / 2.0)) + RadialRingWindow.HOVER_GROW + 26
        canvas := (rad + pad) * 2
        cx := canvas / 2.0
        cy := canvas / 2.0

        slots := []
        if (cnt > 0) {
            stepAngle := (2.0 * RadialRingWindow.PI) / cnt
            loop cnt {
                idx := A_Index
                ; Começa no topo (-PI/2) em sentido horário (idêntico ao OPie)
                ang := (-RadialRingWindow.PI / 2.0) + ((idx - 1) * stepAngle)
                sx := cx + (Cos(ang) * rad)
                sy := cy + (Sin(ang) * rad)
                slots.Push({
                    index: idx,
                    angle: ang,
                    cx: sx,
                    cy: sy,
                    size: sz
                })
            }
        }

        return {
            width: canvas,
            height: canvas,
            cx: cx,
            cy: cy,
            radius: rad,
            itemSize: sz,
            deadRadius: RadialRingWindow.DEADZONE_RADIUS,
            outerCancelRadius: rad + (sz / 2.0) + 48,
            slots: slots
        }
    }

    /**
     * Determina qual slot (1..N) está selecionado dada a posição relativa (relX, relY) ao centro da roda.
     * Retorna 0 na zona morta central (cancelar).
     */
    static HitTestSector(relX, relY, layout) {
        if !(layout is Object) || layout.slots.Length = 0
            return 0
        dist := Sqrt((relX * relX) + (relY * relY))
        if (dist < layout.deadRadius)
            return 0

        ; 1) Prioriza acerto direto sobre o quadrado/círculo de algum ícone
        half := (layout.itemSize + RadialRingWindow.HOVER_GROW) / 2.0
        for s in layout.slots {
            dx := (layout.cx + relX) - s.cx
            dy := (layout.cy + relY) - s.cy
            if (Abs(dx) <= half && Abs(dy) <= half)
                return s.index
        }

        ; 2) Seleção angular por setor (estilo OPie clássico)
        cnt := layout.slots.Length
        ang := RadialRingWindow._Atan2(relY, relX)
        ; Normaliza a partir do topo (-PI/2) em [0, 2*PI)
        shifted := ang + (RadialRingWindow.PI / 2.0)
        while (shifted < 0)
            shifted += 2.0 * RadialRingWindow.PI
        while (shifted >= 2.0 * RadialRingWindow.PI)
            shifted -= 2.0 * RadialRingWindow.PI

        stepAngle := (2.0 * RadialRingWindow.PI) / cnt
        sectorIdx := Integer(Floor((shifted + (stepAngle / 2.0)) / stepAngle))
        sectorIdx := Mod(sectorIdx, cnt) + 1
        return sectorIdx
    }

    static _Atan2(y, x) {
        if (x > 0)
            return ATan(y / x)
        if (x < 0 && y >= 0)
            return ATan(y / x) + RadialRingWindow.PI
        if (x < 0 && y < 0)
            return ATan(y / x) - RadialRingWindow.PI
        if (x = 0 && y > 0)
            return RadialRingWindow.PI / 2.0
        if (x = 0 && y < 0)
            return -RadialRingWindow.PI / 2.0
        return 0.0
    }

    Open(groupId, mode := "toggle_click", centerX := "", centerY := "") {
        grp := this.config.GetWidgetGroup(groupId)
        if !(grp is Map)
            return false

        items := this._CollectGroupItems(grp)
        if (items.Length = 0)
            return false

        ; Fecha roda anterior se estiver aberta
        if (this.gui)
            this.Close(false)

        this.groupId := groupId
        this.mode := (mode = "hold_release") ? "hold_release" : "toggle_click"
        this._items := items
        this.selectedIndex := 0
        this.pointerActive := false
        this.pointerAngleRad := RadialRingWindow.PI / 2.0
        this._openedTick := A_TickCount

        rCfg := this.config.GetGroupRadialConfig(groupId)
        layout := RadialRingWindow.ComputeRingLayout(items.Length, rCfg["radialRadius"], rCfg["radialItemSize"])
        this._lastLayout := layout

        if (centerX = "" || centerY = "") {
            pt := Buffer(8, 0)
            DllCall("GetCursorPos", "Ptr", pt)
            cx := NumGet(pt, 0, "Int")
            cy := NumGet(pt, 4, "Int")
        } else {
            cx := Integer(centerX)
            cy := Integer(centerY)
        }

        ; Mantém toda a roda dentro da área visível do monitor virtual
        vLeft := SysGet(76)
        vTop := SysGet(77)
        vW := SysGet(78)
        vH := SysGet(79)
        halfW := layout.width // 2
        halfH := layout.height // 2
        cx := Max(vLeft + halfW + 8, Min(vLeft + vW - halfW - 8, cx))
        cy := Max(vTop + halfH + 8, Min(vTop + vH - halfH - 8, cy))

        this._centerX := cx
        this._centerY := cy
        this._winX := cx - halfW
        this._winY := cy - halfH

        if (!this._EnsureGdiPlus())
            return false

        g := Gui("-Caption +AlwaysOnTop +ToolWindow +E0x80000 +E0x08000000")
        g.Show("x" this._winX " y" this._winY " w" layout.width " h" layout.height " NA")
        this.gui := g

        this._fnLButtonDown := ObjBindMethod(this, "_OnWmLButtonDown")
        this._fnRButtonDown := ObjBindMethod(this, "_OnWmRButtonDown")
        OnMessage(0x0201, this._fnLButtonDown)
        OnMessage(0x0204, this._fnRButtonDown)

        ; Escape fecha a roda imediatamente sem executar
        try {
            HotIf()
            Hotkey("~*Escape", ObjBindMethod(this, "_OnEscapePressed"), "On")
            this._fnEscHotkey := true
        }

        this.Render()

        this._fnTrackTick := ObjBindMethod(this, "_OnTrackTick")
        this._tracking := true
        SetTimer(this._fnTrackTick, 30)
        return true
    }

    Close(executeSelected := false) {
        if (!this.gui)
            return

        chosenIdx := executeSelected ? this.selectedIndex : 0
        chosenMapping := (chosenIdx >= 1 && chosenIdx <= this._items.Length) ? this._items[chosenIdx].mapping : ""

        this._tracking := false
        if (this._fnTrackTick) {
            SetTimer(this._fnTrackTick, 0)
            this._fnTrackTick := ""
        }
        if (this._fnEscHotkey) {
            try {
                HotIf()
                Hotkey("~*Escape", "Off")
            }
            this._fnEscHotkey := false
        }
        if (this._fnLButtonDown) {
            OnMessage(0x0201, this._fnLButtonDown, 0)
            this._fnLButtonDown := ""
        }
        if (this._fnRButtonDown) {
            OnMessage(0x0204, this._fnRButtonDown, 0)
            this._fnRButtonDown := ""
        }

        try this.gui.Destroy()
        this.gui := ""
        this.groupId := ""
        this.selectedIndex := 0
        this._items := []
        this._ReleaseGdiPlus()

        if (chosenMapping is Map)
            this._ExecuteWidgetMapping(chosenMapping)

        if (this.onClosedCallback)
            try this.onClosedCallback.Call()
    }

    _CollectGroupItems(grp) {
        out := []
        wids := grp.Get("widgetIds", [])
        if !(wids is Array)
            return out
        for wid in wids {
            m := this.config.FindMappingById(wid)
            if (m is Map && m.Get("enabled", 1))
                out.Push({ mappingId: wid, mapping: m })
        }
        return out
    }

    _OnEscapePressed(*) {
        if (this.gui)
            SetTimer(() => this.Close(false), -1)
    }

    _OnTrackTick() {
        if (!this._tracking || !this.gui || !this._lastLayout)
            return

        pt := Buffer(8, 0)
        DllCall("GetCursorPos", "Ptr", pt)
        mx := NumGet(pt, 0, "Int")
        my := NumGet(pt, 4, "Int")
        relX := mx - this._centerX
        relY := my - this._centerY
        dist := Sqrt((relX * relX) + (relY * relY))

        ; No modo clique, clicar fora da roda fecha automaticamente
        if (this.mode = "toggle_click" && (A_TickCount - this._openedTick) > 220) {
            if (GetKeyState("LButton", "P") && dist > this._lastLayout.outerCancelRadius) {
                this.Close(false)
                return
            }
        }

        newSel := RadialRingWindow.HitTestSector(relX, relY, this._lastLayout)
        newActive := (dist >= this._lastLayout.deadRadius)
        newAngle := newActive ? RadialRingWindow._Atan2(relY, relX) : this.pointerAngleRad

        angleChanged := (Abs(newAngle - this.pointerAngleRad) > 0.03)
        if (newSel != this.selectedIndex || newActive != this.pointerActive || angleChanged || this._HasAnyActiveCooldown()) {
            this.selectedIndex := newSel
            this.pointerActive := newActive
            this.pointerAngleRad := newAngle
            this.Render()
        }
    }

    _OnWmLButtonDown(wParam, lParam, msg, hwnd) {
        if (!this.gui || hwnd != this.gui.Hwnd)
            return
        pt := Buffer(8, 0)
        DllCall("GetCursorPos", "Ptr", pt)
        relX := NumGet(pt, 0, "Int") - this._centerX
        relY := NumGet(pt, 4, "Int") - this._centerY
        hit := RadialRingWindow.HitTestSector(relX, relY, this._lastLayout)
        this.selectedIndex := hit
        if (hit >= 1)
            SetTimer(() => this.Close(true), -1)
        else
            SetTimer(() => this.Close(false), -1)
        return 0
    }

    _OnWmRButtonDown(wParam, lParam, msg, hwnd) {
        if (!this.gui || hwnd != this.gui.Hwnd)
            return
        SetTimer(() => this.Close(false), -1)
        return 0
    }

    _ExecuteWidgetMapping(mapping) {
        if !(mapping is Map) || !this.executor
            return
        this._FocusTargetWindowIfConfigured()
        act := mapping.Has("action") && (mapping["action"] is Map) ? mapping["action"] : ConfigManager.CreateDefaultAction()
        t := act.Get("type", "key")
        mode := act.Get("triggerMode", "tap")

        ; Para macro step_cycle ou ação única, executa imediatamente respeitando cooldown e overrides
        if (t = "macro" && mode = "step_cycle") {
            this.executor.HandleMapping(mapping, true)
        } else if (t = "macro") {
            this.executor.HandleMapping(mapping, true)
        } else {
            this.executor.TriggerStepAt(mapping, 1)
        }

        if (this.onExecutedCallback)
            try this.onExecutedCallback.Call(mapping.Get("id", ""))
    }

    _FocusTargetWindowIfConfigured() {
        target := Trim(this.config.currentProfile.Get("targetWindow", ""))
        if (target = "")
            return
        winSpec := InStr(StrLower(target), ".exe") ? ("ahk_exe " target) : target
        try {
            if !WinActive(winSpec) && WinExist(winSpec) {
                WinActivate(winSpec)
                WinWaitActive(winSpec, , 0.12)
            }
        }
    }

    _HasAnyActiveCooldown() {
        if (!this.executor)
            return false
        for item in this._items {
            if (this._GetItemCooldownInfo(item.mapping).remainingMs > 0)
                return true
        }
        return false
    }

    _GetItemCooldownInfo(mapping) {
        if (!this.executor || !(mapping is Map))
            return { remainingMs: 0, totalMs: 0 }
        mid := mapping.Get("id", "")
        cd := this.executor.GetMappingCooldownInfo(mid)
        if (cd.remainingMs > 0)
            return cd
        ; Se for macro step_cycle, verifica cooldown do primeiro passo também
        act := mapping.Has("action") && (mapping["action"] is Map) ? mapping["action"] : ""
        if (act is Map && act.Get("type", "") = "macro") {
            scd := this.executor.GetStepCooldownInfo(mid, 1)
            if (scd.remainingMs > 0)
                return scd
        }
        return { remainingMs: 0, totalMs: 0 }
    }

    ; =========================================================================
    ; RENDERIZAÇÃO GDI+ ESTILO OPIE (ANEL LUMINOSO + PONTEIRO + SLOTS COM FOTO/CD)
    ; =========================================================================
    Render() {
        if (!this.gui || !RotationWindow._gdipToken || !this._lastLayout)
            return

        layout := this._lastLayout
        w := Max(1, layout.width)
        h := Max(1, layout.height)
        rCfg := this.config.GetGroupRadialConfig(this.groupId)
        ringRgb := Integer("0x" rCfg["radialColor"])

        hMemDC := DllCall("CreateCompatibleDC", "Ptr", 0, "Ptr")
        if (!hMemDC)
            return

        bi := Buffer(40, 0)
        NumPut("UInt", 40, bi, 0)
        NumPut("Int", w, bi, 4)
        NumPut("Int", -h, bi, 8)
        NumPut("UShort", 1, bi, 12)
        NumPut("UShort", 32, bi, 14)
        NumPut("UInt", 0, bi, 16)

        pBits := 0
        hBitmap := DllCall("CreateDIBSection", "Ptr", hMemDC, "Ptr", bi, "UInt", 0, "Ptr*", &pBits, "Ptr", 0, "UInt", 0, "Ptr")
        if (!hBitmap) {
            DllCall("DeleteDC", "Ptr", hMemDC)
            return
        }
        hOldBmp := DllCall("SelectObject", "Ptr", hMemDC, "Ptr", hBitmap, "Ptr")

        pGraphics := 0
        if (DllCall("gdiplus\GdipCreateFromHDC", "Ptr", hMemDC, "Ptr*", &pGraphics) = 0 && pGraphics) {
            DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", pGraphics, "Int", 4)
            DllCall("gdiplus\GdipSetTextRenderingHint", "Ptr", pGraphics, "Int", 4)
            DllCall("gdiplus\GdipGraphicsClear", "Ptr", pGraphics, "UInt", 0x00000000)

            ; 1) Centro OPie: Halo suave + Anel luminoso + Ponteiro direcional giratório
            this._DrawCenterRingAndPointer(pGraphics, layout.cx, layout.cy, ringRgb)

            ; 2) Slots radiais com foto, forma geométrica, borda brilhante no hover e cooldown real
            pFontFamily := 0
            pFormat := 0
            DllCall("gdiplus\GdipCreateFontFamilyFromName", "WStr", "Segoe UI", "Ptr", 0, "Ptr*", &pFontFamily)
            if (DllCall("gdiplus\GdipCreateStringFormat", "Int", 0, "UShort", 0, "Ptr*", &pFormat) = 0 && pFormat) {
                DllCall("gdiplus\GdipSetStringFormatAlign", "Ptr", pFormat, "Int", 1)
                DllCall("gdiplus\GdipSetStringFormatLineAlign", "Ptr", pFormat, "Int", 1)
            }

            for s in layout.slots {
                if (s.index > this._items.Length)
                    continue
                isSel := (s.index = this.selectedIndex)
                this._DrawRadialSlot(pGraphics, s, this._items[s.index].mapping, isSel, ringRgb, pFontFamily, pFormat)
            }

            ; 3) Pílula com o nome do widget selecionado no centro
            if (this.selectedIndex >= 1 && this.selectedIndex <= this._items.Length && pFontFamily && pFormat) {
                selName := this._items[this.selectedIndex].mapping.Get("name", "Widget")
                this._DrawCenterLabel(pGraphics, layout.cx, layout.cy, selName, pFontFamily, pFormat)
            }

            if (pFormat)
                DllCall("gdiplus\GdipDeleteStringFormat", "Ptr", pFormat)
            if (pFontFamily)
                DllCall("gdiplus\GdipDeleteFontFamily", "Ptr", pFontFamily)
            DllCall("gdiplus\GdipDeleteGraphics", "Ptr", pGraphics)
        }

        ptSrc := Buffer(8, 0)
        ptDst := Buffer(8, 0)
        NumPut("Int", this._winX, ptDst, 0)
        NumPut("Int", this._winY, ptDst, 4)
        szBuf := Buffer(8, 0)
        NumPut("Int", w, szBuf, 0)
        NumPut("Int", h, szBuf, 4)
        blend := Buffer(4, 0)
        NumPut("UChar", 0, blend, 0)
        NumPut("UChar", 0, blend, 1)
        NumPut("UChar", 255, blend, 2)
        NumPut("UChar", 1, blend, 3)

        DllCall("UpdateLayeredWindow",
            "Ptr", this.gui.Hwnd,
            "Ptr", 0,
            "Ptr", ptDst,
            "Ptr", szBuf,
            "Ptr", hMemDC,
            "Ptr", ptSrc,
            "UInt", 0,
            "Ptr", blend,
            "UInt", 2)

        DllCall("SelectObject", "Ptr", hMemDC, "Ptr", hOldBmp)
        DllCall("DeleteObject", "Ptr", hBitmap)
        DllCall("DeleteDC", "Ptr", hMemDC)
    }

    _DrawCenterRingAndPointer(pGraphics, cx, cy, ringRgb) {
        r := 26.0
        ; Glow suave externo (camadas translúcidas)
        for gLayer in [{ dr: 10.0, alpha: 0x18 }, { dr: 5.5, alpha: 0x32 }] {
            pGlowPen := 0
            col := (gLayer.alpha << 24) | ringRgb
            if (DllCall("gdiplus\GdipCreatePen1", "UInt", col, "Float", gLayer.dr, "Int", 2, "Ptr*", &pGlowPen) = 0 && pGlowPen) {
                DllCall("gdiplus\GdipDrawEllipse", "Ptr", pGraphics, "Ptr", pGlowPen, "Float", cx - r, "Float", cy - r, "Float", r * 2.0, "Float", r * 2.0)
                DllCall("gdiplus\GdipDeletePen", "Ptr", pGlowPen)
            }
        }

        ; Fundo central escuro translúcido
        pBg := 0
        if (DllCall("gdiplus\GdipCreateSolidFill", "UInt", 0x660B0C0E, "Ptr*", &pBg) = 0 && pBg) {
            DllCall("gdiplus\GdipFillEllipse", "Ptr", pGraphics, "Ptr", pBg, "Float", cx - r + 2.0, "Float", cy - r + 2.0, "Float", (r - 2.0) * 2.0, "Float", (r - 2.0) * 2.0)
            DllCall("gdiplus\GdipDeleteBrush", "Ptr", pBg)
        }

        ; Anel principal estilizado com 2 arcos (visual fiel ao OPie)
        ringCol := (this.pointerActive ? 0xEE000000 : 0xAA000000) | ringRgb
        pRingPen := 0
        if (DllCall("gdiplus\GdipCreatePen1", "UInt", ringCol, "Float", 4.5, "Int", 2, "Ptr*", &pRingPen) = 0 && pRingPen) {
            deg := (this.pointerAngleRad * 180.0) / RadialRingWindow.PI
            DllCall("gdiplus\GdipDrawArc", "Ptr", pGraphics, "Ptr", pRingPen, "Float", cx - r, "Float", cy - r, "Float", r * 2.0, "Float", r * 2.0, "Float", deg + 12.0, "Float", 156.0)
            DllCall("gdiplus\GdipDrawArc", "Ptr", pGraphics, "Ptr", pRingPen, "Float", cx - r, "Float", cy - r, "Float", r * 2.0, "Float", r * 2.0, "Float", deg + 192.0, "Float", 156.0)
            DllCall("gdiplus\GdipDeletePen", "Ptr", pRingPen)
        }

        ; Ponteiro chevron direcional orbitando na direção do mouse/seleção
        if (this.pointerActive || this.selectedIndex > 0) {
            ang := this.pointerAngleRad
            perp := ang + (RadialRingWindow.PI / 2.0)
            tipDist := r + 17.0
            wingDist := r + 9.0
            wingSpread := 12.0

            tipX := cx + Cos(ang) * tipDist
            tipY := cy + Sin(ang) * tipDist
            leftX := cx + Cos(ang) * wingDist + Cos(perp) * wingSpread
            leftY := cy + Sin(ang) * wingDist + Sin(perp) * wingSpread
            rightX := cx + Cos(ang) * wingDist - Cos(perp) * wingSpread
            rightY := cy + Sin(ang) * wingDist - Sin(perp) * wingSpread

            pts := Buffer(24, 0)
            NumPut("Float", leftX, pts, 0), NumPut("Float", leftY, pts, 4)
            NumPut("Float", tipX, pts, 8), NumPut("Float", tipY, pts, 12)
            NumPut("Float", rightX, pts, 16), NumPut("Float", rightY, pts, 20)

            pChevPen := 0
            chevCol := 0xF5000000 | RotationWindow._LightenRgb(ringRgb, 0.25)
            if (DllCall("gdiplus\GdipCreatePen1", "UInt", chevCol, "Float", 4.0, "Int", 2, "Ptr*", &pChevPen) = 0 && pChevPen) {
                DllCall("gdiplus\GdipDrawLines", "Ptr", pGraphics, "Ptr", pChevPen, "Ptr", pts, "Int", 3)
                DllCall("gdiplus\GdipDeletePen", "Ptr", pChevPen)
            }
        }
    }

    _DrawRadialSlot(pGraphics, slot, mapping, isSel, ringRgb, pFontFamily, pFormat) {
        act := mapping.Has("action") && (mapping["action"] is Map) ? mapping["action"] : ConfigManager.CreateDefaultAction()
        sz := Float(slot.size + (isSel ? RadialRingWindow.HOVER_GROW : 0))
        left := slot.cx - (sz / 2.0)
        top := slot.cy - (sz / 2.0)

        shape := ConfigManager.NormalizeShape(act.Get("widgetShape", "rounded_square"))
        ; Se o widget usa círculo padrão ou qualquer forma, respeita sua forma configurada
        pPath := RotationWindow._BuildShapePath(shape, left, top, sz, sz)
        if (!pPath)
            return

        ; Resolve imagem (foto do widget ou do passo 1 ou ícone na sidebar)
        imgPath := Trim(act.Get("circleImage", ""))
        if (imgPath = "" && act.Get("type", "") = "macro" && act.Has("steps") && act["steps"] is Array && act["steps"].Length > 0) {
            if (act["steps"][1] is Map)
                imgPath := Trim(act["steps"][1].Get("circleImage", ""))
        }
        if (imgPath = "")
            imgPath := Trim(mapping.Get("widgetIcon", ""))
        if (imgPath != "" && !RegExMatch(imgPath, "^[A-Za-z]:\\|^\\\\"))
            imgPath := this.config.baseDir "\" LTrim(StrReplace(imgPath, "/", "\"), "\")
        imgCached := (imgPath != "") ? RotationWindow._GetCachedImage(imgPath) : ""
        hasImg := (imgCached is Object)

        ; Cor de fundo do slot
        customHex := Trim(act.Get("circleColor", ""))
        if (customHex = "" && act.Get("type", "") = "macro" && act.Has("steps") && act["steps"] is Array && act["steps"].Length > 0 && act["steps"][1] is Map)
            customHex := Trim(act["steps"][1].Get("circleColor", ""))
        fillRgb := RegExMatch(customHex, "i)^#?[0-9a-f]{6}$") ? Integer("0x" LTrim(customHex, "#")) : 0x161B26
        fillCol := (isSel ? 0xE6000000 : 0xCC000000) | fillRgb

        ; Halo externo no hover
        if (isSel) {
            pGlow := 0
            if (DllCall("gdiplus\GdipCreatePen1", "UInt", 0x66000000 | ringRgb, "Float", 6.0, "Int", 2, "Ptr*", &pGlow) = 0 && pGlow) {
                DllCall("gdiplus\GdipDrawPath", "Ptr", pGraphics, "Ptr", pGlow, "Ptr", pPath)
                DllCall("gdiplus\GdipDeletePen", "Ptr", pGlow)
            }
        }

        ; Preenchimento base
        pBrush := 0
        if (DllCall("gdiplus\GdipCreateSolidFill", "UInt", fillCol, "Ptr*", &pBrush) = 0 && pBrush) {
            DllCall("gdiplus\GdipFillPath", "Ptr", pGraphics, "Ptr", pBrush, "Ptr", pPath)
            DllCall("gdiplus\GdipDeleteBrush", "Ptr", pBrush)
        }

        ; Foto recortada na forma
        cdInfo := this._GetItemCooldownInfo(mapping)
        onCd := (cdInfo.remainingMs > 0)
        if (hasImg) {
            this._DrawClippedImage(pGraphics, pPath, imgCached, left, top, sz, sz, onCd ? 0.38 : 0.96, act.Get("circleImageFit", "cover"))
        }

        ; Máscara escura de cooldown (igual ao "25m" da imagem do OPie)
        if (onCd) {
            pCdBrush := 0
            if (DllCall("gdiplus\GdipCreateSolidFill", "UInt", 0xAA0A0C12, "Ptr*", &pCdBrush) = 0 && pCdBrush) {
                DllCall("gdiplus\GdipFillPath", "Ptr", pGraphics, "Ptr", pCdBrush, "Ptr", pPath)
                DllCall("gdiplus\GdipDeleteBrush", "Ptr", pCdBrush)
            }
        }

        ; Borda do slot
        borderCol := isSel ? (0xFF000000 | RotationWindow._LightenRgb(ringRgb, 0.2)) : (onCd ? 0xCCEF4444 : 0xCC475569)
        pPen := 0
        if (DllCall("gdiplus\GdipCreatePen1", "UInt", borderCol, "Float", isSel ? 2.6 : 1.6, "Int", 2, "Ptr*", &pPen) = 0 && pPen) {
            DllCall("gdiplus\GdipDrawPath", "Ptr", pGraphics, "Ptr", pPen, "Ptr", pPath)
            DllCall("gdiplus\GdipDeletePen", "Ptr", pPen)
        }

        ; Texto interno (contagem regressiva em vermelho/branco ou rótulo do widget)
        if (pFontFamily && pFormat) {
            lbl := ""
            txtCol := 0xF5F8FAFC
            if (onCd) {
                lbl := ConfigManager.FormatCooldownRemaining(cdInfo.remainingMs)
                txtCol := 0xFFFF5A5A
            } else if (!hasImg || Trim(act.Get("circleText", "")) != "") {
                lbl := Trim(act.Get("circleText", ""))
                if (lbl = "") {
                    lbl := Trim(mapping.Get("name", "W"))
                    if (StrLen(lbl) > 8)
                        lbl := SubStr(lbl, 1, 7) "…"
                }
                if (!hasImg && RotationWindow._IsLightRgb(fillRgb))
                    txtCol := 0xF00F172A
            }
            if (lbl != "") {
                fontPx := onCd ? Max(10.0, sz * 0.27) : Max(8.5, sz * 0.21)
                pFont := 0
                if (DllCall("gdiplus\GdipCreateFont", "Ptr", pFontFamily, "Float", fontPx, "Int", 1, "Int", 2, "Ptr*", &pFont) = 0 && pFont) {
                    rect := Buffer(16, 0)
                    NumPut("Float", left + 2.0, rect, 0)
                    NumPut("Float", top + 2.0, rect, 4)
                    NumPut("Float", sz - 4.0, rect, 8)
                    NumPut("Float", sz - 4.0, rect, 12)
                    pTxtBrush := 0
                    if (DllCall("gdiplus\GdipCreateSolidFill", "UInt", txtCol, "Ptr*", &pTxtBrush) = 0 && pTxtBrush) {
                        DllCall("gdiplus\GdipDrawString", "Ptr", pGraphics, "WStr", lbl, "Int", -1, "Ptr", pFont, "Ptr", rect, "Ptr", pFormat, "Ptr", pTxtBrush)
                        DllCall("gdiplus\GdipDeleteBrush", "Ptr", pTxtBrush)
                    }
                    DllCall("gdiplus\GdipDeleteFont", "Ptr", pFont)
                }
            }
        }

        DllCall("gdiplus\GdipDeletePath", "Ptr", pPath)
    }

    _DrawCenterLabel(pGraphics, cx, cy, text, pFontFamily, pFormat) {
        if (StrLen(text) > 18)
            text := SubStr(text, 1, 17) "…"
        pillW := Max(72.0, Min(150.0, (StrLen(text) * 7.2) + 18.0))
        pillH := 20.0
        px := cx - (pillW / 2.0)
        py := cy - (pillH / 2.0)
        pPath := RotationWindow._BuildShapePath("rounded_square", px, py, pillW, pillH)
        if (pPath) {
            pBg := 0
            if (DllCall("gdiplus\GdipCreateSolidFill", "UInt", 0xD80B0C0E, "Ptr*", &pBg) = 0 && pBg) {
                DllCall("gdiplus\GdipFillPath", "Ptr", pGraphics, "Ptr", pBg, "Ptr", pPath)
                DllCall("gdiplus\GdipDeleteBrush", "Ptr", pBg)
            }
            DllCall("gdiplus\GdipDeletePath", "Ptr", pPath)
        }
        pFont := 0
        if (DllCall("gdiplus\GdipCreateFont", "Ptr", pFontFamily, "Float", 9.5, "Int", 1, "Int", 2, "Ptr*", &pFont) = 0 && pFont) {
            rect := Buffer(16, 0)
            NumPut("Float", px, rect, 0), NumPut("Float", py, rect, 4), NumPut("Float", pillW, rect, 8), NumPut("Float", pillH, rect, 12)
            pTxt := 0
            if (DllCall("gdiplus\GdipCreateSolidFill", "UInt", 0xFFFACC15, "Ptr*", &pTxt) = 0 && pTxt) {
                DllCall("gdiplus\GdipDrawString", "Ptr", pGraphics, "WStr", text, "Int", -1, "Ptr", pFont, "Ptr", rect, "Ptr", pFormat, "Ptr", pTxt)
                DllCall("gdiplus\GdipDeleteBrush", "Ptr", pTxt)
            }
            DllCall("gdiplus\GdipDeleteFont", "Ptr", pFont)
        }
    }

    _DrawClippedImage(pGraphics, pPath, imgCached, left, top, w, h, opacity, fitMode := "cover") {
        state := 0
        DllCall("gdiplus\GdipSaveGraphics", "Ptr", pGraphics, "UInt*", &state)
        DllCall("gdiplus\GdipSetClipPath", "Ptr", pGraphics, "Ptr", pPath, "Int", 0)
        DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", pGraphics, "Int", 7)
        pAttr := 0
        if (DllCall("gdiplus\GdipCreateImageAttributes", "Ptr*", &pAttr) = 0 && pAttr) {
            cm := Buffer(100, 0)
            NumPut("Float", 1.0, cm, 0), NumPut("Float", 1.0, cm, 24), NumPut("Float", 1.0, cm, 48)
            NumPut("Float", Max(0.0, Min(1.0, Float(opacity))), cm, 72), NumPut("Float", 1.0, cm, 96)
            DllCall("gdiplus\GdipSetImageAttributesColorMatrix", "Ptr", pAttr, "Int", 1, "Int", 1, "Ptr", cm, "Ptr", 0, "Int", 0)
            r := RotationWindow.ComputeImageDrawRect(left, top, w, imgCached.w, imgCached.h, fitMode, h)
            DllCall("gdiplus\GdipDrawImageRectRect",
                "Ptr", pGraphics, "Ptr", imgCached.pBitmap,
                "Float", r.x, "Float", r.y, "Float", r.w, "Float", r.h,
                "Float", 0.0, "Float", 0.0, "Float", Float(imgCached.w), "Float", Float(imgCached.h),
                "Int", 2, "Ptr", pAttr, "Ptr", 0, "Ptr", 0)
            DllCall("gdiplus\GdipDisposeImageAttributes", "Ptr", pAttr)
        }
        DllCall("gdiplus\GdipRestoreGraphics", "Ptr", pGraphics, "UInt", state)
    }

    _EnsureGdiPlus() {
        if (this._ownsGdiRef)
            return true
        if (RotationWindow._gdipToken) {
            RotationWindow._gdipRefCount += 1
            this._ownsGdiRef := true
            return true
        }
        RotationWindow._hGdipMod := DllCall("LoadLibrary", "Str", "gdiplus", "Ptr")
        if (!RotationWindow._hGdipMod)
            return false
        si := Buffer(24, 0)
        NumPut("UInt", 1, si, 0)
        token := 0
        if (DllCall("gdiplus\GdiplusStartup", "Ptr*", &token, "Ptr", si, "Ptr", 0) != 0)
            return false
        RotationWindow._gdipToken := token
        RotationWindow._gdipRefCount := 1
        this._ownsGdiRef := true
        return true
    }

    _ReleaseGdiPlus() {
        if (!this._ownsGdiRef)
            return
        this._ownsGdiRef := false
        RotationWindow._gdipRefCount -= 1
        if (RotationWindow._gdipRefCount <= 0) {
            RotationWindow._gdipRefCount := 0
            RotationWindow.ClearImageCache()
            if (RotationWindow._gdipToken) {
                try DllCall("gdiplus\GdiplusShutdown", "Ptr", RotationWindow._gdipToken)
                RotationWindow._gdipToken := 0
            }
            if (RotationWindow._hGdipMod) {
                try DllCall("FreeLibrary", "Ptr", RotationWindow._hGdipMod)
                RotationWindow._hGdipMod := 0
            }
        }
    }
}
