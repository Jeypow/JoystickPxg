#Requires AutoHotkey v2.0

/**
 * Overlay visual de grade (Grid) em tela inteira, 100% click-through.
 *
 * - Usa WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_NOACTIVATE | WS_EX_TOPMOST:
 *   nunca captura cliques nem rouba foco, permitindo arrastar livremente as janelas
 *   de rotação por cima da grade.
 * - Renderizado uma única vez ao ativar (zero uso de CPU durante o arraste).
 */
class GridOverlay {
    static COLOR_MINOR := 0x26FFFFFF  ; Linhas finas da grade (branco sutil ~15%)
    static COLOR_MAJOR := 0x4D38BDF8  ; Linhas principais a cada 5 células (ciano ~30%)
    static COLOR_CENTER := 0x66FBBF24 ; Eixos centrais do monitor principal (âmbar ~40%)

    gridSize := 20
    gui := ""
    _gdipToken := 0
    _hGdipMod := 0
    _lastRenderOk := false
    _targetHidden := false

    __New(gridSize := 20) {
        this.gridSize := Max(5, Min(100, Integer(gridSize)))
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

    Show(gridSize := "") {
        if (gridSize != "")
            this.gridSize := Max(5, Min(100, Integer(gridSize)))

        if (this.gui) {
            if (!this._targetHidden)
                this.Render()
            return
        }

        this._InitGdiPlus()

        vx := SysGet(76) ; SM_XVIRTUALSCREEN
        vy := SysGet(77) ; SM_YVIRTUALSCREEN
        vw := SysGet(78) ; SM_CXVIRTUALSCREEN
        vh := SysGet(79) ; SM_CYVIRTUALSCREEN

        ; +E0x80000 = WS_EX_LAYERED, +E0x08000000 = WS_EX_NOACTIVATE, +E0x20 = WS_EX_TRANSPARENT (click-through)
        g := Gui("+AlwaysOnTop -Caption -Border +ToolWindow -DPIScale +E0x80000 +E0x08000000 +E0x20", "Grid de Alinhamento")
        this.gui := g
        if (this._targetHidden) {
            g.Show("x" vx " y" vy " w" vw " h" vh " Hide")
        } else {
            g.Show("x" vx " y" vy " w" vw " h" vh " NA")
            try WinSetAlwaysOnTop(1, g.Hwnd)
            this.Render()
        }
    }

    Close() {
        this._targetHidden := false
        if (this.gui) {
            try this.gui.Destroy()
            this.gui := ""
        }
        this._ShutdownGdiPlus()
    }

    Render() {
        if (!this.gui || !this._gdipToken || this._targetHidden)
            return

        vx := SysGet(76)
        vy := SysGet(77)
        vw := Max(1, SysGet(78))
        vh := Max(1, SysGet(79))

        hMemDC := DllCall("CreateCompatibleDC", "Ptr", 0, "Ptr")
        if (!hMemDC)
            return

        bi := Buffer(40, 0)
        NumPut("UInt", 40, bi, 0)
        NumPut("Int", vw, bi, 4)
        NumPut("Int", -vh, bi, 8)
        NumPut("UShort", 1, bi, 12)
        NumPut("UShort", 32, bi, 14)
        NumPut("UInt", 0, bi, 16)

        pBits := 0
        hDib := DllCall("CreateDIBSection", "Ptr", hMemDC, "Ptr", bi, "UInt", 0, "Ptr*", &pBits, "Ptr", 0, "UInt", 0, "Ptr")
        if (!hDib || !pBits) {
            DllCall("DeleteDC", "Ptr", hMemDC)
            return
        }

        hOldBmp := DllCall("SelectObject", "Ptr", hMemDC, "Ptr", hDib, "Ptr")

        pBitmap := 0
        pGraphics := 0
        if (DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", vw, "Int", vh, "Int", vw * 4, "Int", 0x000E200B, "Ptr", pBits, "Ptr*", &pBitmap) = 0 && pBitmap) {
            if (DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", pBitmap, "Ptr*", &pGraphics) = 0 && pGraphics) {
                DllCall("gdiplus\GdipGraphicsClear", "Ptr", pGraphics, "UInt", 0x00000000)

                pPenMinor := 0
                pPenMajor := 0
                pPenCenter := 0
                DllCall("gdiplus\GdipCreatePen1", "UInt", GridOverlay.COLOR_MINOR, "Float", 1.0, "Int", 2, "Ptr*", &pPenMinor)
                DllCall("gdiplus\GdipCreatePen1", "UInt", GridOverlay.COLOR_MAJOR, "Float", 1.0, "Int", 2, "Ptr*", &pPenMajor)
                DllCall("gdiplus\GdipCreatePen1", "UInt", GridOverlay.COLOR_CENTER, "Float", 1.5, "Int", 2, "Ptr*", &pPenCenter)

                step := this.gridSize
                majorStep := step * 5

                ; Linhas verticais alinhadas às coordenadas globais (múltiplos de gridSize)
                firstX := Ceil(vx / step) * step
                x := firstX
                while (x < vx + vw) {
                    lx := Float(x - vx)
                    pen := (Mod(Abs(x), majorStep) = 0) ? pPenMajor : pPenMinor
                    if (pen)
                        DllCall("gdiplus\GdipDrawLine", "Ptr", pGraphics, "Ptr", pen, "Float", lx, "Float", 0.0, "Float", lx, "Float", Float(vh))
                    x += step
                }

                ; Linhas horizontais alinhadas às coordenadas globais
                firstY := Ceil(vy / step) * step
                y := firstY
                while (y < vy + vh) {
                    ly := Float(y - vy)
                    pen := (Mod(Abs(y), majorStep) = 0) ? pPenMajor : pPenMinor
                    if (pen)
                        DllCall("gdiplus\GdipDrawLine", "Ptr", pGraphics, "Ptr", pen, "Float", 0.0, "Float", ly, "Float", Float(vw), "Float", ly)
                    y += step
                }

                ; Eixos centrais do monitor principal (0..A_ScreenWidth, 0..A_ScreenHeight)
                if (pPenCenter) {
                    cx := Float((A_ScreenWidth // 2) - vx)
                    cy := Float((A_ScreenHeight // 2) - vy)
                    DllCall("gdiplus\GdipDrawLine", "Ptr", pGraphics, "Ptr", pPenCenter, "Float", cx, "Float", 0.0, "Float", cx, "Float", Float(vh))
                    DllCall("gdiplus\GdipDrawLine", "Ptr", pGraphics, "Ptr", pPenCenter, "Float", 0.0, "Float", cy, "Float", Float(vw), "Float", cy)
                }

                if (pPenMinor)
                    DllCall("gdiplus\GdipDeletePen", "Ptr", pPenMinor)
                if (pPenMajor)
                    DllCall("gdiplus\GdipDeletePen", "Ptr", pPenMajor)
                if (pPenCenter)
                    DllCall("gdiplus\GdipDeletePen", "Ptr", pPenCenter)

                DllCall("gdiplus\GdipDeleteGraphics", "Ptr", pGraphics)
            }
            DllCall("gdiplus\GdipDisposeImage", "Ptr", pBitmap)
        }

        ptDst := Buffer(8, 0)
        NumPut("Int", vx, "Int", vy, ptDst)
        sz := Buffer(8, 0)
        NumPut("Int", vw, "Int", vh, sz)
        ptSrc := Buffer(8, 0)
        blend := Buffer(4, 0)
        NumPut("UChar", 0, "UChar", 0, "UChar", 255, "UChar", 1, blend)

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

    _InitGdiPlus() {
        if (this._gdipToken)
            return
        this._hGdipMod := DllCall("LoadLibrary", "Str", "gdiplus", "Ptr")
        si := Buffer(A_PtrSize = 8 ? 24 : 16, 0)
        NumPut("UInt", 1, si, 0)
        token := 0
        if (DllCall("gdiplus\GdiplusStartup", "Ptr*", &token, "Ptr", si, "Ptr", 0) = 0)
            this._gdipToken := token
    }

    _ShutdownGdiPlus() {
        if (this._gdipToken) {
            DllCall("gdiplus\GdiplusShutdown", "Ptr", this._gdipToken)
            this._gdipToken := 0
        }
        if (this._hGdipMod) {
            DllCall("FreeLibrary", "Ptr", this._hGdipMod)
            this._hGdipMod := 0
        }
    }
}
