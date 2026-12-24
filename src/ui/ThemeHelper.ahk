#Requires AutoHotkey v2.0

/**
 * Helper centralizado de tema (paleta estrita de 3 cores: Fundo Branco + Fonte Escura + Verde Destaque,
 * com transparência leve) e geração de ícones GDI+ em memória (pasta simples, círculo simples e imagens).
 *
 * Paleta de 3 cores:
 *  1) Branco        : #FFFFFF (fundo) / #F1F5F9 (superfície)
 *  2) Escuro (Slate): #1E293B (fonte principal) / #475569 (rótulos secundários / bordas)
 *  3) Verde ativo   : #16A34A (destaque, ativo, visível)
 */
class ThemeHelper {
    static COLOR_BG := "FFFFFF"
    static COLOR_SURFACE := "F1F5F9"
    static COLOR_ACCENT := "16A34A"
    static COLOR_TEXT := "1E293B"
    static COLOR_MUTED := "475569"

    static _gdipToken := 0
    static _hGdipMod := 0
    static _hAppIconSmall := 0
    static _hAppIconBig := 0
    static _exitRegistered := false

    static GetAppIconPath() {
        SplitPath(A_LineFile, , &uiDir)
        p0 := uiDir "\..\assets\app_icon.ico"
        if FileExist(p0)
            return p0
        p1 := A_ScriptDir "\src\assets\app_icon.ico"
        if FileExist(p1)
            return p1
        p2 := A_ScriptDir "\..\src\assets\app_icon.ico"
        if FileExist(p2)
            return p2
        return ""
    }

    static ApplyAppIcon(guiObj) {
        if !(guiObj is Gui)
            return false
        if (!ThemeHelper._hAppIconSmall || !ThemeHelper._hAppIconBig) {
            iconPath := ThemeHelper.GetAppIconPath()
            if (iconPath = "")
                return false
            ; IMAGE_ICON = 1, LR_LOADFROMFILE = 0x0010
            if (!ThemeHelper._hAppIconSmall)
                ThemeHelper._hAppIconSmall := DllCall("user32\LoadImageW", "Ptr", 0, "WStr", iconPath, "UInt", 1, "Int", 16, "Int", 16, "UInt", 0x0010, "Ptr")
            if (!ThemeHelper._hAppIconBig)
                ThemeHelper._hAppIconBig := DllCall("user32\LoadImageW", "Ptr", 0, "WStr", iconPath, "UInt", 1, "Int", 32, "Int", 32, "UInt", 0x0010, "Ptr")
            if (!ThemeHelper._exitRegistered) {
                ThemeHelper._exitRegistered := true
                OnExit((*) => ThemeHelper._ShutdownGdip())
            }
        }
        ; WM_SETICON = 0x0080 (0 = ICON_SMALL, 1 = ICON_BIG)
        try {
            if (ThemeHelper._hAppIconSmall)
                SendMessage(0x0080, 0, ThemeHelper._hAppIconSmall, guiObj.Hwnd)
            if (ThemeHelper._hAppIconBig)
                SendMessage(0x0080, 1, ThemeHelper._hAppIconBig, guiObj.Hwnd)
        }
        return !!(ThemeHelper._hAppIconSmall || ThemeHelper._hAppIconBig)
    }

    static ApplyDarkWindow(guiObj, opacityPct := 100) {
        if !(guiObj is Gui)
            return
        guiObj.BackColor := ThemeHelper.COLOR_BG
        guiObj.SetFont("s9 c" ThemeHelper.COLOR_TEXT, "Segoe UI")
        ThemeHelper.ApplyAppIcon(guiObj)

        if (opacityPct < 100)
            ThemeHelper.SetWindowOpacity(guiObj, opacityPct)
    }

    static SetWindowOpacity(guiObj, opacityPct) {
        if !(guiObj is Gui)
            return
        clamped := Max(65, Min(100, Integer(opacityPct)))
        try {
            if (clamped >= 100) {
                WinSetTransparent("Off", guiObj.Hwnd)
            } else {
                alpha := Max(140, Min(255, Integer(Round((clamped / 100.0) * 255))))
                WinSetTransparent(alpha, guiObj.Hwnd)
            }
        }
    }

    static ApplyDarkControl(ctrlObj) {
        if !ctrlObj
            return
        try DllCall("uxtheme\SetWindowTheme", "Ptr", ctrlObj.Hwnd, "WStr", "Explorer", "Ptr", 0)
    }

    static ApplyDarkButton(ctrlObj) {
        if !ctrlObj
            return
        try DllCall("uxtheme\SetWindowTheme", "Ptr", ctrlObj.Hwnd, "WStr", "Explorer", "Ptr", 0)
    }

    static CreateIconImageList(size := 20) {
        ; ILC_COLOR32 (0x20) | ILC_MASK (0x01)
        return DllCall("comctl32\ImageList_Create", "Int", size, "Int", size, "UInt", 0x21, "Int", 16, "Int", 16, "Ptr")
    }

    static AddIconToImageList(himl, hIcon) {
        if (!himl || !hIcon)
            return 0
        idx0 := DllCall("comctl32\ImageList_ReplaceIcon", "Ptr", himl, "Int", -1, "Ptr", hIcon, "Int")
        DllCall("DestroyIcon", "Ptr", hIcon)
        return (idx0 >= 0) ? (idx0 + 1) : 0
    }

    /**
     * Ícone padrão simples de PASTA para grupos sem ícone personalizado.
     */
    static CreateSimpleFolderIcon(size := 20, isVisible := false) {
        if !ThemeHelper._EnsureGdip()
            return 0
        s := Max(12, Integer(size))
        pBmp := 0
        if (DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", s, "Int", s, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &pBmp) != 0 || !pBmp)
            return 0

        pG := 0
        hIcon := 0
        if (DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", pBmp, "Ptr*", &pG) = 0 && pG) {
            DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", pG, "Int", 4)
            DllCall("gdiplus\GdipGraphicsClear", "Ptr", pG, "UInt", 0x00000000)

            fillCol := isVisible ? 0xFF22C55E : 0xFFE2E8F0
            borderCol := isVisible ? 0xFF15803D : 0xFF334155

            ; Aba superior da pasta
            tabW := s * 0.42
            tabH := s * 0.18
            bodyX := s * 0.10
            bodyY := s * 0.28
            bodyW := s * 0.80
            bodyH := s * 0.58

            pBrush := 0
            DllCall("gdiplus\GdipCreateSolidFill", "UInt", fillCol, "Ptr*", &pBrush)
            if (pBrush) {
                DllCall("gdiplus\GdipFillRectangle", "Ptr", pG, "Ptr", pBrush, "Float", bodyX, "Float", bodyY - tabH + 1.0, "Float", tabW, "Float", tabH + 1.0)
                DllCall("gdiplus\GdipFillRectangle", "Ptr", pG, "Ptr", pBrush, "Float", bodyX, "Float", bodyY, "Float", bodyW, "Float", bodyH)
                DllCall("gdiplus\GdipDeleteBrush", "Ptr", pBrush)
            }

            pPen := 0
            DllCall("gdiplus\GdipCreatePen1", "UInt", borderCol, "Float", 1.3, "Int", 2, "Ptr*", &pPen)
            if (pPen) {
                DllCall("gdiplus\GdipDrawRectangle", "Ptr", pG, "Ptr", pPen, "Float", bodyX, "Float", bodyY, "Float", bodyW, "Float", bodyH)
                DllCall("gdiplus\GdipDrawLine", "Ptr", pG, "Ptr", pPen, "Float", bodyX, "Float", bodyY - tabH + 1.0, "Float", bodyX + tabW, "Float", bodyY - tabH + 1.0)
                DllCall("gdiplus\GdipDeletePen", "Ptr", pPen)
            }

            DllCall("gdiplus\GdipDeleteGraphics", "Ptr", pG)
            DllCall("gdiplus\GdipCreateHICONFromBitmap", "Ptr", pBmp, "Ptr*", &hIcon)
        }
        DllCall("gdiplus\GdipDisposeImage", "Ptr", pBmp)
        return hIcon
    }

    /**
     * Ícone padrão simples de CÍRCULO para widgets sem ícone personalizado.
     */
    static CreateSimpleCircleIcon(size := 20, fillHex := "", isVisible := false) {
        if !ThemeHelper._EnsureGdip()
            return 0
        s := Max(12, Integer(size))
        pBmp := 0
        if (DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", s, "Int", s, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &pBmp) != 0 || !pBmp)
            return 0

        pG := 0
        hIcon := 0
        if (DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", pBmp, "Ptr*", &pG) = 0 && pG) {
            DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", pG, "Int", 4)
            DllCall("gdiplus\GdipGraphicsClear", "Ptr", pG, "UInt", 0x00000000)

            normHex := StepStyleDialog.NormalizeHex(fillHex)
            if (normHex != "")
                fillCol := 0xFF000000 | Integer("0x" normHex)
            else
                fillCol := isVisible ? 0xFF22C55E : 0xFFCBD5E1
            borderCol := isVisible ? 0xFF15803D : 0xFF334155

            pad := s * 0.16
            dia := s - (pad * 2.0)

            pBrush := 0
            DllCall("gdiplus\GdipCreateSolidFill", "UInt", fillCol, "Ptr*", &pBrush)
            if (pBrush) {
                DllCall("gdiplus\GdipFillEllipse", "Ptr", pG, "Ptr", pBrush, "Float", pad, "Float", pad, "Float", dia, "Float", dia)
                DllCall("gdiplus\GdipDeleteBrush", "Ptr", pBrush)
            }

            pPen := 0
            DllCall("gdiplus\GdipCreatePen1", "UInt", borderCol, "Float", 1.4, "Int", 2, "Ptr*", &pPen)
            if (pPen) {
                DllCall("gdiplus\GdipDrawEllipse", "Ptr", pG, "Ptr", pPen, "Float", pad, "Float", pad, "Float", dia, "Float", dia)
                DllCall("gdiplus\GdipDeletePen", "Ptr", pPen)
            }

            DllCall("gdiplus\GdipDeleteGraphics", "Ptr", pG)
            DllCall("gdiplus\GdipCreateHICONFromBitmap", "Ptr", pBmp, "Ptr*", &hIcon)
        }
        DllCall("gdiplus\GdipDisposeImage", "Ptr", pBmp)
        return hIcon
    }

    /**
     * Carrega imagem personalizada de disco para HICON em memória RAM (liberando imediatamente o arquivo).
     */
    static CreateImageIcon(imagePath, size := 20) {
        clean := Trim(String(imagePath))
        if (clean = "" || !FileExist(clean) || !ThemeHelper._EnsureGdip())
            return 0
        s := Max(12, Integer(size))

        pFileImg := 0
        if (DllCall("gdiplus\GdipCreateBitmapFromFile", "WStr", clean, "Ptr*", &pFileImg) != 0 || !pFileImg)
            return 0

        pOutBmp := 0
        hIcon := 0
        if (DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", s, "Int", s, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &pOutBmp) = 0 && pOutBmp) {
            pG := 0
            if (DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", pOutBmp, "Ptr*", &pG) = 0 && pG) {
                DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", pG, "Int", 4)
                DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", pG, "Int", 7)
                DllCall("gdiplus\GdipGraphicsClear", "Ptr", pG, "UInt", 0x00000000)
                DllCall("gdiplus\GdipDrawImageRectI", "Ptr", pG, "Ptr", pFileImg, "Int", 1, "Int", 1, "Int", s - 2, "Int", s - 2)
                DllCall("gdiplus\GdipDeleteGraphics", "Ptr", pG)
                DllCall("gdiplus\GdipCreateHICONFromBitmap", "Ptr", pOutBmp, "Ptr*", &hIcon)
            }
            DllCall("gdiplus\GdipDisposeImage", "Ptr", pOutBmp)
        }
        DllCall("gdiplus\GdipDisposeImage", "Ptr", pFileImg)
        return hIcon
    }

    static _EnsureGdip() {
        if (ThemeHelper._gdipToken)
            return true
        if (!ThemeHelper._hGdipMod)
            ThemeHelper._hGdipMod := DllCall("LoadLibrary", "Str", "gdiplus", "Ptr")
        si := Buffer(A_PtrSize = 8 ? 24 : 16, 0)
        NumPut("UInt", 1, si, 0)
        token := 0
        if (DllCall("gdiplus\GdiplusStartup", "Ptr*", &token, "Ptr", si, "Ptr", 0) = 0 && token) {
            ThemeHelper._gdipToken := token
            if (!ThemeHelper._exitRegistered) {
                ThemeHelper._exitRegistered := true
                OnExit((*) => ThemeHelper._ShutdownGdip())
            }
            return true
        }
        return false
    }

    static _ShutdownGdip() {
        if (ThemeHelper._hAppIconSmall) {
            try DllCall("user32\DestroyIcon", "Ptr", ThemeHelper._hAppIconSmall)
            ThemeHelper._hAppIconSmall := 0
        }
        if (ThemeHelper._hAppIconBig) {
            try DllCall("user32\DestroyIcon", "Ptr", ThemeHelper._hAppIconBig)
            ThemeHelper._hAppIconBig := 0
        }
        if (ThemeHelper._gdipToken) {
            try DllCall("gdiplus\GdiplusShutdown", "Ptr", ThemeHelper._gdipToken)
            ThemeHelper._gdipToken := 0
        }
        if (ThemeHelper._hGdipMod) {
            try DllCall("FreeLibrary", "Ptr", ThemeHelper._hGdipMod)
            ThemeHelper._hGdipMod := 0
        }
    }
}
