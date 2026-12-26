#Requires AutoHotkey v2.0

/**
 * Botão Flutuante da Pasta (Grupo) na tela — abre o Menu Radial (estilo OPie) ao clicar.
 *
 * - Exibe o ícone customizado da pasta (ou ícone estilizado + nome curto) com anel radial ciano.
 * - Arrastável com encaixe magnético no Grid quando destravado; apenas clicável quando travado.
 * - Nunca rouba foco do jogo (WS_EX_LAYERED | WS_EX_TOPMOST | WS_EX_NOACTIVATE).
 */
class GroupAnchorWindow {
    config := ""
    groupId := ""
    onToggleRadialCallback := ""
    onResetGroupCdCallback := ""
    onCloseCallback := ""
    onLockCallback := ""
    snapPosCallback := ""
    onToggleGridCallback := ""
    isGridEnabledCallback := ""

    gui := ""
    _posX := 120
    _posY := 120
    _size := 52
    _ownsGdiRef := false
    _fnLButtonDown := ""
    _fnRButtonDown := ""
    _targetHidden := false

    __New(config, groupId, onToggleRadialCb, onResetGroupCdCb := "", onCloseCb := "", onLockCb := "") {
        this.config := config
        this.groupId := groupId
        this.onToggleRadialCallback := onToggleRadialCb
        this.onResetGroupCdCallback := onResetGroupCdCb
        this.onCloseCallback := onCloseCb
        this.onLockCallback := onLockCb
    }

    SetGridHooks(snapPosCb, toggleGridCb, isGridEnabledCb) {
        this.snapPosCallback := snapPosCb
        this.onToggleGridCallback := toggleGridCb
        this.isGridEnabledCallback := isGridEnabledCb
    }

    IsOpen() {
        return (this.gui != "")
    }

    IsTargetHidden() {
        return this._targetHidden
    }

    SetTargetHidden(hidden) {
        hidden := !!hidden
        if (this._targetHidden = hidden)
            return
        this._targetHidden := hidden
        if (!this.gui)
            return
        if (hidden) {
            try this.gui.Hide()
        } else {
            try {
                this.gui.Show("NA")
                WinSetAlwaysOnTop(1, this.gui.Hwnd)
            }
            this.Render()
        }
    }

    _PosKey() {
        return "grp_anchor_" this.groupId
    }

    GetBounds() {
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
        dim := this._size + 12
        return { x: Integer(x), y: Integer(y), w: dim, h: dim }
    }

    Show(defaultX := "", defaultY := "") {
        rCfg := this.config.GetGroupRadialConfig(this.groupId)
        this._size := rCfg["radialAnchorSize"]

        if (this.gui) {
            this.Render()
            return
        }

        if (!this._EnsureGdiPlus())
            return

        savedPos := this.config.GetRotationWindowPos(this._PosKey())
        if (savedPos is Map) {
            this._posX := savedPos["x"]
            this._posY := savedPos["y"]
        } else {
            this._posX := (defaultX != "") ? Integer(defaultX) : 120
            this._posY := (defaultY != "") ? Integer(defaultY) : 120
        }

        dim := this._size + 12
        g := Gui("-Caption +AlwaysOnTop +ToolWindow +E0x80000 +E0x08000000")
        if (this._targetHidden)
            g.Show("x" this._posX " y" this._posY " w" dim " h" dim " Hide")
        else
            g.Show("x" this._posX " y" this._posY " w" dim " h" dim " NA")
        this.gui := g

        this._fnLButtonDown := ObjBindMethod(this, "_OnWmLButtonDown")
        this._fnRButtonDown := ObjBindMethod(this, "_OnWmRButtonDown")
        OnMessage(0x0201, this._fnLButtonDown)
        OnMessage(0x0204, this._fnRButtonDown)

        if (!this._targetHidden)
            this.Render()
    }

    Close() {
        this._targetHidden := false
        if (!this.gui)
            return
        try {
            this.gui.GetPos(&wx, &wy)
            this.config.SetRotationWindowPos(this._PosKey(), wx, wy)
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
        this._ReleaseGdiPlus()
    }

    SyncFromConfig() {
        if (!this.gui)
            return
        rCfg := this.config.GetGroupRadialConfig(this.groupId)
        this._size := rCfg["radialAnchorSize"]
        this.Render()
    }

    Render() {
        if (!this.gui || !RotationWindow._gdipToken || this._targetHidden)
            return
        grp := this.config.GetWidgetGroup(this.groupId)
        if !(grp is Map)
            return

        rCfg := this.config.GetGroupRadialConfig(this.groupId)
        this._size := rCfg["radialAnchorSize"]
        ringRgb := Integer("0x" rCfg["radialColor"])
        dim := this._size + 12
        sz := Float(this._size)
        pad := 6.0

        try {
            this.gui.GetPos(&wx, &wy)
            this._posX := wx
            this._posY := wy
        }

        hMemDC := DllCall("CreateCompatibleDC", "Ptr", 0, "Ptr")
        if (!hMemDC)
            return

        bi := Buffer(40, 0)
        NumPut("UInt", 40, bi, 0), NumPut("Int", dim, bi, 4), NumPut("Int", -dim, bi, 8)
        NumPut("UShort", 1, bi, 12), NumPut("UShort", 32, bi, 14)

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

            pPath := RotationWindow._BuildShapePath("circle", pad, pad, sz, sz)
            if (pPath) {
                ; Halo externo sutil na cor da roda OPie
                pGlow := 0
                if (DllCall("gdiplus\GdipCreatePen1", "UInt", 0x44000000 | ringRgb, "Float", 4.5, "Int", 2, "Ptr*", &pGlow) = 0 && pGlow) {
                    DllCall("gdiplus\GdipDrawPath", "Ptr", pGraphics, "Ptr", pGlow, "Ptr", pPath)
                    DllCall("gdiplus\GdipDeletePen", "Ptr", pGlow)
                }

                ; Fundo escuro semitransparente
                pBg := 0
                if (DllCall("gdiplus\GdipCreateSolidFill", "UInt", 0xBF0E131D, "Ptr*", &pBg) = 0 && pBg) {
                    DllCall("gdiplus\GdipFillPath", "Ptr", pGraphics, "Ptr", pBg, "Ptr", pPath)
                    DllCall("gdiplus\GdipDeleteBrush", "Ptr", pBg)
                }

                ; Ícone customizado da pasta se houver
                iconPath := Trim(grp.Get("icon", ""))
                if (iconPath != "" && !RegExMatch(iconPath, "^[A-Za-z]:\\|^\\\\"))
                    iconPath := this.config.baseDir "\" LTrim(StrReplace(iconPath, "/", "\"), "\")
                imgCached := (iconPath != "") ? RotationWindow._GetCachedImage(iconPath) : ""

                if (imgCached is Object) {
                    state := 0
                    DllCall("gdiplus\GdipSaveGraphics", "Ptr", pGraphics, "UInt*", &state)
                    DllCall("gdiplus\GdipSetClipPath", "Ptr", pGraphics, "Ptr", pPath, "Int", 0)
                    DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", pGraphics, "Int", 7)
                    r := RotationWindow.ComputeImageDrawRect(pad, pad, sz, imgCached.w, imgCached.h, "cover", sz)
                    DllCall("gdiplus\GdipDrawImageRect", "Ptr", pGraphics, "Ptr", imgCached.pBitmap, "Float", r.x, "Float", r.y, "Float", r.w, "Float", r.h)
                    DllCall("gdiplus\GdipRestoreGraphics", "Ptr", pGraphics, "UInt", state)
                } else {
                    ; Rótulo curto da pasta
                    lbl := Trim(grp.Get("name", "Pasta"))
                    if (StrLen(lbl) > 7)
                        lbl := SubStr(lbl, 1, 6) "…"
                    pFF := 0, pFmt := 0, pFont := 0, pTxt := 0
                    DllCall("gdiplus\GdipCreateFontFamilyFromName", "WStr", "Segoe UI", "Ptr", 0, "Ptr*", &pFF)
                    if (DllCall("gdiplus\GdipCreateStringFormat", "Int", 0, "UShort", 0, "Ptr*", &pFmt) = 0 && pFmt) {
                        DllCall("gdiplus\GdipSetStringFormatAlign", "Ptr", pFmt, "Int", 1)
                        DllCall("gdiplus\GdipSetStringFormatLineAlign", "Ptr", pFmt, "Int", 1)
                    }
                    if (pFF && pFmt && DllCall("gdiplus\GdipCreateFont", "Ptr", pFF, "Float", Max(8.5, sz * 0.21), "Int", 1, "Int", 2, "Ptr*", &pFont) = 0 && pFont) {
                        rect := Buffer(16, 0)
                        NumPut("Float", pad + 3.0, rect, 0), NumPut("Float", pad + 3.0, rect, 4), NumPut("Float", sz - 6.0, rect, 8), NumPut("Float", sz - 6.0, rect, 12)
                        if (DllCall("gdiplus\GdipCreateSolidFill", "UInt", 0xF5F8FAFC, "Ptr*", &pTxt) = 0 && pTxt) {
                            DllCall("gdiplus\GdipDrawString", "Ptr", pGraphics, "WStr", lbl, "Int", -1, "Ptr", pFont, "Ptr", rect, "Ptr", pFmt, "Ptr", pTxt)
                            DllCall("gdiplus\GdipDeleteBrush", "Ptr", pTxt)
                        }
                        DllCall("gdiplus\GdipDeleteFont", "Ptr", pFont)
                    }
                    if (pFmt)
                        DllCall("gdiplus\GdipDeleteStringFormat", "Ptr", pFmt)
                    if (pFF)
                        DllCall("gdiplus\GdipDeleteFontFamily", "Ptr", pFF)
                }

                ; Anel luminoso de borda OPie
                pPen := 0
                if (DllCall("gdiplus\GdipCreatePen1", "UInt", 0xEB000000 | ringRgb, "Float", 2.4, "Int", 2, "Ptr*", &pPen) = 0 && pPen) {
                    DllCall("gdiplus\GdipDrawPath", "Ptr", pGraphics, "Ptr", pPen, "Ptr", pPath)
                    DllCall("gdiplus\GdipDeletePen", "Ptr", pPen)
                }
                DllCall("gdiplus\GdipDeletePath", "Ptr", pPath)
            }
            DllCall("gdiplus\GdipDeleteGraphics", "Ptr", pGraphics)
        }

        ptSrc := Buffer(8, 0)
        ptDst := Buffer(8, 0)
        NumPut("Int", this._posX, ptDst, 0), NumPut("Int", this._posY, ptDst, 4)
        szBuf := Buffer(8, 0)
        NumPut("Int", dim, szBuf, 0), NumPut("Int", dim, szBuf, 4)
        blend := Buffer(4, 0)
        NumPut("UChar", 0, blend, 0), NumPut("UChar", 0, blend, 1), NumPut("UChar", 255, blend, 2), NumPut("UChar", 1, blend, 3)

        DllCall("UpdateLayeredWindow", "Ptr", this.gui.Hwnd, "Ptr", 0, "Ptr", ptDst, "Ptr", szBuf, "Ptr", hMemDC, "Ptr", ptSrc, "UInt", 0, "Ptr", blend, "UInt", 2)

        DllCall("SelectObject", "Ptr", hMemDC, "Ptr", hOldBmp)
        DllCall("DeleteObject", "Ptr", hBitmap)
        DllCall("DeleteDC", "Ptr", hMemDC)
    }

    _OnWmLButtonDown(wParam, lParam, msg, hwnd) {
        if (!this.gui || hwnd != this.gui.Hwnd)
            return

        if (this.config.IsRotationLocked()) {
            this._TriggerRadialAtSelf()
            return 0
        }

        pt0 := Buffer(8, 0)
        DllCall("GetCursorPos", "Ptr", pt0)
        startX := NumGet(pt0, 0, "Int")
        startY := NumGet(pt0, 4, "Int")
        this.gui.GetPos(&origX, &origY)
        dragged := false
        dim := this._size + 12

        while GetKeyState("LButton", "P") {
            Sleep(12)
            pt := Buffer(8, 0)
            DllCall("GetCursorPos", "Ptr", pt)
            dx := NumGet(pt, 0, "Int") - startX
            dy := NumGet(pt, 4, "Int") - startY
            if (!dragged && (Abs(dx) > 4 || Abs(dy) > 4))
                dragged := true
            if (dragged) {
                nx := origX + dx
                ny := origY + dy
                if (this.snapPosCallback) {
                    snapped := this.snapPosCallback.Call(this._PosKey(), nx, ny, dim, dim)
                    if (snapped is Object) {
                        nx := snapped.x
                        ny := snapped.y
                    }
                }
                this._posX := nx
                this._posY := ny
                try this.gui.Move(nx, ny)
            }
        }

        if (dragged) {
            this.config.SetRotationWindowPos(this._PosKey(), this._posX, this._posY)
        } else {
            this._TriggerRadialAtSelf()
        }
        return 0
    }

    _TriggerRadialAtSelf() {
        b := this.GetBounds()
        cx := b.x + (b.w // 2)
        cy := b.y + (b.h // 2)
        if (this.onToggleRadialCallback)
            SetTimer(() => this.onToggleRadialCallback.Call(this.groupId, cx, cy), -1)
    }

    _OnWmRButtonDown(wParam, lParam, msg, hwnd) {
        if (!this.gui || hwnd != this.gui.Hwnd)
            return
        if (this.config.IsRotationLocked())
            return 0
        SetTimer(() => this._ShowContextMenu(), -1)
        return 0
    }

    _ShowContextMenu() {
        if (!this.gui)
            return
        grp := this.config.GetWidgetGroup(this.groupId)
        nm := (grp is Map) ? grp.Get("name", "Pasta") : "Pasta"
        ctx := Menu()
        hdr := "Pasta OPie: " nm
        ctx.Add(hdr, (*) => "")
        ctx.Disable(hdr)
        ctx.Add()
        ctx.Add("Abrir Roda OPie Agora", (*) => this._TriggerRadialAtSelf())
        if (this.onResetGroupCdCallback)
            ctx.Add("Resetar Contadores (CD) do Grupo", (*) => this.onResetGroupCdCallback.Call(this.groupId))
        ctx.Add()
        if (this.onToggleGridCallback) {
            ctx.Add("Grid de alinhamento", (*) => this.onToggleGridCallback.Call())
            if (this.isGridEnabledCallback && this.isGridEnabledCallback.Call())
                ctx.Check("Grid de alinhamento")
        }
        ctx.Add("Bloquear widgets", (*) => (this.onLockCallback ? this.onLockCallback.Call() : this.config.SetRotationLocked(true)))
        ctx.Add("Ocultar botão da pasta", (*) => this._HideAnchor())
        ctx.Show()
    }

    _HideAnchor() {
        this.config.SetGroupRadialConfig(this.groupId, Map("radialEnabled", 0))
        this.Close()
        if (this.onCloseCallback)
            try this.onCloseCallback.Call(this.groupId)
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
