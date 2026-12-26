#Requires AutoHotkey v2.0

/**
 * Janela Principal Moderna do JoystickPxg usando WebViewToo (Microsoft Edge WebView2).
 *
 * - Visual inspirado na interface pós-2022 do PokeXGames (#4280FB, #161717, #0B0C0E, #FACC15).
 * - Comunicação bidirecional em tempo real (JSON via PostWebMessageAsJson / WebMessageReceived).
 * - 100% integrada ao backend AutoHotkey v2 (ConfigManager, ActionExecutor, InputManager,
 *   RotationManager, UpdateManager e todos os diálogos e overlays GDI+).
 */
class WebMainWindow {
    config := ""
    executor := ""
    inputMgr := ""
    rotationMgr := ""
    updater := ""

    gui := ""
    _webReady := false
    _restoredOnce := false
    _startupUpdateChecked := false
    _detectDlg := ""
    _rebindTargetId := ""
    _monitorDlg := ""
    _packsDlg := ""
    _styleDlg := ""
    _overridesDlg := ""
    _activeHook := ""
    _fnAppCommand := ""
    _navToken := 0
    _captureMouseResult := ""

    __New(config, executor) {
        this.config := config
        this.executor := executor
        this.updater := UpdateManager(this.config.baseDir)
        this.rotationMgr := RotationManager(
            this.config,
            this.executor,
            ObjBindMethod(this, "_OnRotationManagerChanged"),
            ObjBindMethod(this, "_CreateNewWidget"),
            ObjBindMethod(this, "_OpenWidgetPacksDialog")
        )
        if (this.executor) {
            this.executor.stepCycleCallback := ObjBindMethod(this, "_OnMacroStepExecuted")
            this.executor.overridesChangedCallback := ObjBindMethod(this, "_OnOverridesChanged")
        }
        this._BuildGui()
        this._SetupTray()
    }

    AttachInputManager(inputMgr) {
        this.inputMgr := inputMgr
        this.inputMgr.uiHighlightCallback := ObjBindMethod(this, "_OnRowHighlight")
        this.inputMgr.mappingTriggerCallback := ObjBindMethod(this, "_OnMappingTriggered")
        this.inputMgr.groupRadialTriggerCallback := ObjBindMethod(this, "_OnGroupRadialTrigger")
        this.RefreshUI()
    }

    Show() {
        this.gui.Show("w1120 h680")
        ThemeHelper.SetWindowOpacity(this.gui, this.config.GetMainWindowOpacity())
        if (!this._restoredOnce && this.rotationMgr) {
            this._restoredOnce := true
            this.rotationMgr.RestoreVisibleWidgets()
        }
        if (this.rotationMgr)
            this.rotationMgr.StartTargetMonitor()
        if (!this._startupUpdateChecked && A_ScriptName = "JoystickPxg.ahk" && this.config.settings.Get("checkUpdatesOnStartup", 1)) {
            this._startupUpdateChecked := true
            SetTimer(ObjBindMethod(this, "_RunStartupUpdateCheck"), -2500)
        }
        this.RefreshUI()
    }

    HideToTray() {
        this.gui.Hide()
        TrayTip("JoystickPxg continua ativo na bandeja do sistema.", "JoystickPxg", "Mute")
    }

    ToggleActive() {
        if !this.inputMgr
            return
        this.inputMgr.SetActive(!this.inputMgr.isActive)
        this._PushState()
    }

    RefreshUI(selectType := "", selectId := "") {
        ThemeHelper.SetWindowOpacity(this.gui, this.config.GetMainWindowOpacity())
        if (this.rotationMgr)
            this.rotationMgr.SyncAllFromConfig()
        this._PushState(selectType, selectId)
    }

    _BuildGui() {
        appVer := this.updater ? this.updater.GetLocalVersion() : "1.1.1"
        dllArch := (A_PtrSize = 8) ? "64bit" : "32bit"
        dllPath := this.config.baseDir "\src\lib\WebViewToo\" dllArch "\WebView2Loader.dll"
        if !FileExist(dllPath)
            dllPath := A_ScriptDir "\src\lib\WebViewToo\" dllArch "\WebView2Loader.dll"

        dataDir := A_Temp "\JoystickPxg_WebView2"
        if !DirExist(dataDir)
            try DirCreate(dataDir)

        g := WebViewGui(
            "+Resize -Caption +MinSize920x580",
            "JoystickPxg v" appVer " — Central de Widgets, Grupos & Controle",
            ,
            {
                DllPath: dllPath,
                DataDir: dataDir,
                DefaultWidth: 1120,
                DefaultHeight: 680
            }
        )

        g.OnEvent("Close", (*) => this._OnExitApp())
        ThemeHelper.ApplyAppIcon(g)

        ; Aparência nativa sem menus/status do navegador e fundo imediato conforme tema
        initBg := (this.config.GetUiTheme() = "light") ? "F4F6F9" : "161717"
        try g.Control.DefaultBackgroundColor := initBg
        try g.Control.AreDefaultContextMenusEnabled := false
        try g.Control.AreBrowserAcceleratorKeysEnabled := false
        try g.Control.IsStatusBarEnabled := false
        try g.Control.IsZoomControlEnabled := false
        try g.Control.IsSwipeNavigationEnabled := false
        try g.Control.IsWebMessageEnabled := true

        ; Bloqueia comandos WM_APPCOMMAND de navegador (Voltar/Avançar via XButton1/XButton2)
        this._fnAppCommand := ObjBindMethod(this, "_OnWmAppCommand")
        OnMessage(0x0319, this._fnAppCommand)

        ; Garante que a pasta base do projeto seja mapeada mesmo se iniciado por atalho
        webRoot := DirExist(this.config.baseDir "\src\ui\web") ? this.config.baseDir : A_ScriptDir
        g.Control.BrowseFolder(webRoot)

        ; Registra receptor de mensagens JS -> AHK e guarda de navegação antes de carregar a página
        g.Control.WebMessageReceived(ObjBindMethod(this, "_OnWebMessage"))
        this._navToken := g.Control.NavigationStarting(ObjBindMethod(this, "_OnNavigationStarting"))
        g.Control.Navigate("src/ui/web/index.html")

        this.gui := g
    }

    _OnNavigationStarting(wv, args) {
        try {
            uri := StrLower(String(args.Uri))
            ; Permite somente a página da nossa UI — bloqueia voltar para about:blank via XButton1/XButton2
            if (!InStr(uri, "src/ui/web/index.html"))
                args.Cancel := true
        }
    }

    _OnWmAppCommand(wParam, lParam, msg, hwnd) {
        if (!this.gui)
            return
        cmd := (lParam >> 16) & 0x0FFF
        ; 1 = APPCOMMAND_BROWSER_BACKWARD, 2 = APPCOMMAND_BROWSER_FORWARD, 3 = REFRESH
        if (cmd = 1 || cmd = 2 || cmd = 3)
            return true
    }

    _SetupTray() {
        A_TrayMenu.Delete()
        A_TrayMenu.Add("Abrir JoystickPxg", (*) => this.Show())
        A_TrayMenu.Add("Pausar / Retomar (Ctrl+Alt+P)", (*) => this.ToggleActive())
        A_TrayMenu.Add("Resetar todos os Cooldowns", (*) => this._ResetAllCooldowns())
        A_TrayMenu.Add("Verificar atualizações...", (*) => this.CheckForUpdates(false))
        A_TrayMenu.Add()
        A_TrayMenu.Add("Sair", (*) => this._OnExitApp())
        A_TrayMenu.Default := "Abrir JoystickPxg"
        A_TrayMenu.ClickCount := 1
    }

    ; =========================================================================
    ; BRIDGE BIDIRECIONAL (AHK <-> WEBVIEW2)
    ; =========================================================================
    _OnWebMessage(wv, args) {
        try {
            raw := args.TryGetWebMessageAsString()
            if (raw = "")
                return
            data := Json.Parse(raw)
            if !(data is Map)
                return
            ; Deferir via SetTimer evita deadlock de reentrância COM em diálogos modais
            SetTimer(() => this._DispatchCmd(data), -1)
        }
    }

    _PushState(selectType := "", selectId := "") {
        if (!this._webReady || !this.gui)
            return
        payload := Map(
            "type", "state",
            "state", this._BuildStateObject()
        )
        if (selectType != "" && selectId != "") {
            payload["selectType"] := selectType
            payload["selectId"] := selectId
        }
        try this.gui.Control.PostWebMessageAsJson(Json.Stringify(payload))
    }

    _BuildStateObject() {
        appVer := this.updater ? this.updater.GetLocalVersion() : "1.1.1"
        isActive := this.inputMgr ? (this.inputMgr.isActive ? 1 : 0) : 1
        devCount := this.inputMgr ? this.inputMgr.GetAllDevices().Length : 0

        groupsOut := []
        for grp in this.config.ListWidgetGroups() {
            if !(grp is Map)
                continue
            wids := []
            if (grp.Has("widgetIds") && grp["widgetIds"] is Array) {
                for wid in grp["widgetIds"]
                    wids.Push(wid)
            }
            grpIcon := grp.Get("icon", "")
            rCfg := this.config.GetGroupRadialConfig(grp.Get("id", ""))
            groupsOut.Push(Map(
                "id", grp.Get("id", ""),
                "name", grp.Get("name", "Grupo"),
                "expanded", grp.Get("expanded", 1) ? 1 : 0,
                "visible", grp.Get("visible", 0) ? 1 : 0,
                "hotkeysEnabled", grp.Get("hotkeysEnabled", 1) ? 1 : 0,
                "scale", Max(40, Min(200, Integer(grp.Get("scale", 100)))),
                "dragTogether", grp.Get("dragTogether", 1) ? 1 : 0,
                "icon", grpIcon,
                "iconUrl", this._ResolveIconUrl(grpIcon),
                "radialEnabled", rCfg["radialEnabled"],
                "radialTrigger", ConfigManager.FormatGroupRadialTrigger(grp),
                "radialTriggerMode", rCfg["radialTriggerMode"],
                "radialRadius", rCfg["radialRadius"],
                "radialItemSize", rCfg["radialItemSize"],
                "radialAnchorSize", rCfg["radialAnchorSize"],
                "radialColor", rCfg["radialColor"],
                "widgetIds", wids
            ))
        }

        mappingsOut := []
        for m in this.config.GetMappings() {
            if !(m is Map)
                continue
            mid := m.Get("id", "")
            act := m.Has("action") && (m["action"] is Map) ? ConfigManager.DeepClone(m["action"]) : ConfigManager.CreateDefaultAction()
            gid := this.config.FindWidgetGroupId(mid)
            grp := (gid != "") ? this.config.GetWidgetGroup(gid) : ""
            grpName := (grp is Map) ? grp.Get("name", "Sem Grupo") : "Sem Grupo"
            isOpen := (this.rotationMgr && this.rotationMgr.IsWindowOpen(mid)) ? 1 : 0

            ; Coordenadas atuais na tela
            posX := 80
            posY := 80
            if (isOpen) {
                b := this.rotationMgr.GetWindow(mid).GetBounds()
                posX := b.x
                posY := b.y
            } else {
                pos := this.config.GetRotationWindowPos(mid)
                if (pos is Map) {
                    posX := pos["x"]
                    posY := pos["y"]
                }
            }

            ; Enriquecer passos da macro para a tabela da aba Macro / Passos
            if (act.Has("steps") && act["steps"] is Array) {
                for s in act["steps"] {
                    if !(s is Map)
                        continue
                    kind := s.Get("kind", "tap")
                    delayMs := s.Has("delayAfterMs") ? s["delayAfterMs"] : s.Get("ms", 0)
                    switch kind {
                        case "wait":
                            s["kindLabel"] := "Aguardar"
                            s["keyLabel"] := "—"
                            s["info"] := s.Get("ms", 100) " ms"
                        case "mouse":
                            s["kindLabel"] := "Clique Mouse"
                            s["keyLabel"] := ConfigManager.MouseFriendlyName(s.Get("mouseButton", "LButton"))
                            s["info"] := delayMs " ms" this._FormatStepMeta(s)
                        default:
                            s["kindLabel"] := (kind = "keydown") ? "Segurar" : ((kind = "keyup") ? "Soltar" : "Clicar Tecla")
                            s["keyLabel"] := ConfigManager._FormatStepCombo(s)
                            s["info"] := delayMs " ms" this._FormatStepMeta(s)
                    }
                }
            }

            ovAct := this.executor ? this.executor.GetActiveOverrideAction(mid) : ""
            shownAct := (ovAct is Map) ? ovAct : act
            summary := (ovAct is Map)
                ? ("⚡ [Troca] " ConfigManager.FormatActionSummary(shownAct))
                : ConfigManager.FormatActionSummary(shownAct)

            backend := m.Get("backend", "")
            originText := (backend = "Widget" || backend = "")
                ? "Widget Livre (Tela / Teclado)"
                : (m.Get("deviceName", "") " (" backend ": " m.Get("inputId", "") ")")

            wIcon := m.Get("widgetIcon", "")
            mappingsOut.Push(Map(
                "id", mid,
                "name", m.Get("name", "Widget"),
                "enabled", m.Get("enabled", 1) ? 1 : 0,
                "keyboardTrigger", ConfigManager.FormatKeyboardTrigger(m),
                "widgetIcon", wIcon,
                "iconUrl", this._ResolveIconUrl(wIcon),
                "groupId", gid,
                "groupName", grpName,
                "isOpen", isOpen,
                "posX", posX,
                "posY", posY,
                "originText", originText,
                "summary", summary,
                "action", act
            ))
        }

        return Map(
            "version", appVer,
            "isActive", isActive,
            "targetWindow", this.config.currentProfile.Get("targetWindow", ""),
            "sendMode", this.config.settings.Get("sendMode", "Event"),
            "deadzonePercent", Integer(this.config.settings.Get("deadzonePercent", 35)),
            "mainWindowOpacity", this.config.GetMainWindowOpacity(),
            "uiTheme", this.config.GetUiTheme(),
            "gridEnabled", (this.rotationMgr && this.rotationMgr.IsGridEnabled()) ? 1 : 0,
            "locked", (this.rotationMgr && this.rotationMgr.IsLocked()) ? 1 : 0,
            "onlyShowOnTargetWindow", this.config.IsOnlyShowWidgetsOnTargetWindow() ? 1 : 0,
            "checkUpdatesOnStartup", this.config.settings.Get("checkUpdatesOnStartup", 1) ? 1 : 0,
            "profiles", this.config.ListProfiles(),
            "currentProfile", this.config.currentProfileName,
            "deviceCount", devCount,
            "groups", groupsOut,
            "mappings", mappingsOut
        )
    }

    _ResolveIconUrl(rawPath) {
        p := Trim(String(rawPath))
        if (p = "")
            return ""
        fullPath := p
        if !RegExMatch(fullPath, "^[A-Za-z]:\\|^\\\\")
            fullPath := this.config.baseDir "\" LTrim(StrReplace(fullPath, "/", "\"), "\")
        if !FileExist(fullPath)
            return ""
        basePrefix := RTrim(this.config.baseDir, "\") "\"
        if (StrLower(SubStr(fullPath, 1, StrLen(basePrefix))) = StrLower(basePrefix)) {
            rel := StrReplace(SubStr(fullPath, StrLen(basePrefix) + 1), "\", "/")
            return "https://ahk.localhost/" rel
        }
        return this._FileToDataUri(fullPath)
    }

    _FileToDataUri(filePath) {
        try {
            f := FileOpen(filePath, "r")
            if !f
                return ""
            sz := f.Length
            if (sz <= 0 || sz > 524288) {
                f.Close()
                return ""
            }
            buf := Buffer(sz)
            f.RawRead(buf, sz)
            f.Close()

            ; CRYPT_STRING_BASE64 (0x1) | CRYPT_STRING_NOCRLF (0x40000000)
            flags := 0x40000001
            outLen := 0
            DllCall("crypt32\CryptBinaryToStringW", "Ptr", buf, "UInt", sz, "UInt", flags, "Ptr", 0, "UInt*", &outLen)
            if (outLen <= 0)
                return ""
            strBuf := Buffer(outLen * 2, 0)
            if !DllCall("crypt32\CryptBinaryToStringW", "Ptr", buf, "UInt", sz, "UInt", flags, "Ptr", strBuf, "UInt*", &outLen)
                return ""
            b64 := StrGet(strBuf, "UTF-16")
            SplitPath(filePath, , , &ext)
            ext := StrLower(ext)
            mime := (ext = "png") ? "image/png"
                : (ext = "jpg" || ext = "jpeg") ? "image/jpeg"
                : (ext = "ico") ? "image/x-icon"
                : (ext = "bmp") ? "image/bmp"
                : (ext = "svg") ? "image/svg+xml"
                : "application/octet-stream"
            return "data:" mime ";base64," b64
        } catch {
            return ""
        }
    }

    _FormatStepMeta(step) {
        out := ""
        if (Trim(step.Get("circleText", "")) != "")
            out .= " | Txt: " Trim(step["circleText"])
        if (Trim(step.Get("circleImage", "")) != "")
            out .= " | Foto"
        cd := ConfigManager.FormatCooldownShort(step.Get("cooldownSec", 0))
        if (cd != "")
            out .= " | CD " cd
        ovs := step.Get("overrides", [])
        if (ovs is Array && ovs.Length > 0)
            out .= " | Trocas: " ovs.Length
        return out
    }

    ; =========================================================================
    ; DESPACHANTE DE COMANDOS (JS -> AHK)
    ; =========================================================================
    _DispatchCmd(data) {
        cmd := data.Get("cmd", "")
        switch cmd {
            case "ready":
                this._webReady := true
                this._PushState()

            case "winMinimize":
                this.gui.Minimize()

            case "winMaximize":
                if (WinGetMinMax(this.gui.Hwnd) = 1)
                    this.gui.Restore()
                else
                    this.gui.Maximize()

            case "winClose":
                this._OnExitApp()

            case "hideToTray":
                this.HideToTray()

            case "toggleActive":
                this.ToggleActive()

            case "toggleGrid":
                if (this.rotationMgr)
                    this.rotationMgr.ToggleGrid()
                this._PushState()

            case "toggleLock":
                if (this.rotationMgr)
                    this.rotationMgr.ToggleLocked()
                this._PushState()

            case "toggleOnlyOnTarget":
                if (this.rotationMgr)
                    this.rotationMgr.ToggleOnlyShowOnTargetWindow()
                this._PushState()

            case "openMonitor":
                this._OpenDeviceMonitor()

            case "setWindowOpacity":
                rawOp := data.Has("opacity") ? data["opacity"] : data.Get("pct", 88)
                val := this.config.SetMainWindowOpacity(Integer(rawOp))
                ThemeHelper.SetWindowOpacity(this.gui, val)

            case "setUiTheme":
                t := this.config.SetUiTheme(data.Get("theme", "dark"))
                try this.gui.Control.DefaultBackgroundColor := (t = "light") ? "F4F6F9" : "161717"
                this._PushState()

            case "selectProfile":
                this._SwitchProfile(data.Get("name", ""))

            case "newProfile":
                this._OnNewProfile()

            case "deleteProfile":
                this._OnDeleteProfile()

            case "exportProfile":
                this._OnExportProfile()

            case "importProfile":
                this._OnImportProfile()

            case "exportWidgetGroup":
                this._OnExportWidgetGroup(data.Get("groupId", ""))

            case "importWidgetGroup":
                this._OnImportWidgetGroup()

            case "saveQuickSettings":
                this._SaveQuickSettings(data)

            case "checkUpdates":
                this.CheckForUpdates(false)

            case "toggleAutoUpdate":
                cur := this.config.settings.Get("checkUpdatesOnStartup", 1) ? 1 : 0
                this.config.settings["checkUpdatesOnStartup"] := cur ? 0 : 1
                this.config.SaveSettings()
                this._PushState()

            ; --- Menu Widgets ---
            case "createWidget":
                this._CreateNewWidget()

            case "openAllWidgets":
                if (this.rotationMgr)
                    this.rotationMgr.OpenAll()
                this._PushState()

            case "closeAllWidgets":
                if (this.rotationMgr)
                    this.rotationMgr.CloseAll()
                this._PushState()

            case "openPacks":
                this._OpenWidgetPacksDialog()

            case "alignAllGrid":
                if (this.rotationMgr)
                    this.rotationMgr.AlignAllWindows()
                this._PushState()

            case "saveLayout":
                if (this.rotationMgr)
                    this.rotationMgr.PromptSaveLayout()
                this._PushState()

            case "detectControl":
                this._OpenDetectDialog()

            ; --- Grupos ---
            case "newGroup":
                this._OnCreateNewGroup()

            case "renameGroup":
                gid := data.Get("groupId", "")
                nm := Trim(String(data.Get("name", "")))
                if (gid != "" && nm != "") {
                    this.config.RenameWidgetGroup(gid, nm)
                    this._PushState("group", gid)
                }

            case "promptRenameGroup":
                gid := data.Get("groupId", "")
                grp := this.config.GetWidgetGroup(gid)
                if (grp is Map) {
                    ib := InputBox("Novo nome do grupo:", "Renomear Grupo", "w320 h125", grp["name"])
                    if (ib.Result = "OK" && Trim(ib.Value) != "") {
                        this.config.RenameWidgetGroup(gid, Trim(ib.Value))
                        this._PushState("group", gid)
                    }
                }

            case "pickGroupIcon":
                gid := data.Get("groupId", "")
                if (gid != "") {
                    startDir := DirExist(this.config.baseDir "\assets\icons\groups") ? (this.config.baseDir "\assets\icons\groups") : (DirExist(this.config.baseDir "\assets") ? (this.config.baseDir "\assets") : "")
                    p := FileSelect(3, startDir, "Escolher ícone do Grupo", "Imagens (*.png; *.jpg; *.jpeg; *.ico; *.bmp)")
                    if (p != "") {
                        this.config.SetGroupIcon(gid, p)
                        this._PushState("group", gid)
                    }
                }

            case "clearGroupIcon":
                gid := data.Get("groupId", "")
                if (gid != "") {
                    this.config.SetGroupIcon(gid, "")
                    this._PushState("group", gid)
                }

            case "deleteGroup":
                this._DeleteGroupById(data.Get("groupId", ""))

            case "toggleGroupExpand":
                gid := data.Get("groupId", "")
                grp := this.config.GetWidgetGroup(gid)
                if (grp is Map) {
                    this.config.SetGroupExpanded(gid, !grp.Get("expanded", 1))
                    this._PushState()
                }

            case "toggleGroupVisible":
                gid := data.Get("groupId", "")
                if (gid != "" && this.rotationMgr)
                    this.rotationMgr.ToggleGroupVisible(gid)
                this._PushState()

            case "setGroupVisible":
                gid := data.Get("groupId", "")
                vis := !!data.Get("visible", 0)
                if (gid != "" && this.rotationMgr) {
                    if (vis)
                        this.rotationMgr.OpenGroup(gid, false)
                    else
                        this.rotationMgr.CloseGroup(gid)
                }
                this._PushState()

            case "soloGroup":
                gid := data.Get("groupId", "")
                if (gid != "" && this.rotationMgr)
                    this.rotationMgr.OpenGroup(gid, true)
                this._PushState()

            case "setGroupHotkeys":
                gid := data.Get("groupId", "")
                en := !!data.Get("enabled", 1)
                if (gid != "") {
                    this.config.SetGroupHotkeysEnabled(gid, en)
                    if (!en && this.executor)
                        this.executor.ReleaseAll()
                    if (this.inputMgr)
                        this.inputMgr.SyncWatchedMappings()
                    this._PushState()
                }

            case "setGroupDragTogether":
                gid := data.Get("groupId", "")
                if (gid != "") {
                    this.config.SetGroupDragTogether(gid, !!data.Get("dragTogether", 1))
                    this._PushState()
                }

            case "setGroupScale":
                gid := data.Get("groupId", "")
                sc := Max(40, Min(200, Integer(data.Get("scale", 100))))
                if (gid != "") {
                    if (this.rotationMgr)
                        this.rotationMgr.SetGroupScale(gid, sc)
                    else
                        this.config.SetGroupScale(gid, sc)
                    this._PushState()
                }

            case "newWidgetInGroup":
                this._CreateNewWidgetInGroup(data.Get("groupId", ""))

            case "nudgeGroup":
                gid := data.Get("groupId", "")
                dx := Integer(data.Get("dx", 0))
                dy := Integer(data.Get("dy", 0))
                if (gid != "" && this.rotationMgr) {
                    this.rotationMgr.MoveGroupByDelta(gid, dx, dy, true)
                    this._PushState()
                }

            case "alignGroupGrid":
                gid := data.Get("groupId", "")
                if (gid != "" && this.rotationMgr) {
                    this.rotationMgr.AlignGroupToGrid(gid)
                    this._PushState()
                }

            case "saveGroupRadial":
                gid := data.Get("groupId", "")
                if (gid != "") {
                    this.config.SetGroupRadialConfig(gid, data)
                    if (this.rotationMgr)
                        this.rotationMgr.SyncGroupAnchors()
                    this._PushState("group", gid)
                }

            case "setGroupRadialTrigger":
                gid := data.Get("groupId", "")
                raw := Trim(String(data.Get("trigger", "")))
                if (gid != "") {
                    if (raw = "" || StrLower(raw) = "(nenhum)") {
                        this.config.ClearGroupRadialTrigger(gid)
                    } else {
                        parsed := InspectorPanel.ParseKeyboardTriggerText(raw)
                        if (parsed.key != "")
                            this.config.SetGroupRadialTrigger(gid, parsed.key, parsed.modifiers)
                    }
                    if (this.inputMgr)
                        this.inputMgr.SyncWatchedMappings()
                    this._PushState("group", gid)
                }

            case "captureGroupRadialTrigger":
                this._CaptureGroupRadialTrigger(data.Get("groupId", ""))

            case "testGroupRadial":
                gid := data.Get("groupId", "")
                if (gid != "" && this.rotationMgr) {
                    cx := A_ScreenWidth // 2
                    cy := A_ScreenHeight // 2
                    if (!this.rotationMgr.OpenRadialForGroup(gid, "toggle_click", cx, cy))
                        MsgBox("Adicione pelo menos 1 widget ativado neste grupo para abrir a Roda OPie.", "Roda OPie — JoystickPxg", "Iconi")
                }

            case "moveWidgetToGroup":
                mid := data.Get("mappingId", "")
                gid := data.Get("groupId", "")
                if (mid != "" && this.config.MoveWidgetToGroup(mid, gid)) {
                    if (this.rotationMgr && this.rotationMgr.IsWindowOpen(mid))
                        this.rotationMgr.GetWindow(mid).Render()
                    if (this.inputMgr)
                        this.inputMgr.SyncWatchedMappings()
                    this._PushState()
                }

            ; --- Widgets ---
            case "toggleWidgetVisible":
                mid := data.Get("mappingId", "")
                if (mid != "" && this.rotationMgr) {
                    if (!this.rotationMgr.IsWindowOpen(mid))
                        this.rotationMgr.OpenWindow(mid, "", "", true)
                    else
                        this.rotationMgr.ToggleWindow(mid)
                }
                this._PushState()

            case "saveWidgetDisplay":
                this._SaveWidgetDisplay(data)

            case "openWidgetStyle":
                this._OpenWidgetStyleDialog(data.Get("mappingId", ""))

            case "pickWidgetIcon":
                mid := data.Get("mappingId", "")
                if (mid != "") {
                    startDir := DirExist(this.config.baseDir "\assets\icons\widgets") ? (this.config.baseDir "\assets\icons\widgets") : (DirExist(this.config.baseDir "\assets") ? (this.config.baseDir "\assets") : "")
                    p := FileSelect(3, startDir, "Escolher ícone do Widget", "Imagens (*.png; *.jpg; *.jpeg; *.ico; *.bmp)")
                    if (p != "") {
                        this.config.SetWidgetIcon(mid, p)
                        this._PushState("widget", mid)
                    }
                }

            case "clearWidgetIcon":
                mid := data.Get("mappingId", "")
                if (mid != "") {
                    this.config.SetWidgetIcon(mid, "")
                    this._PushState("widget", mid)
                }

            case "moveWidgetPos":
                mid := data.Get("mappingId", "")
                x := Integer(data.Get("x", 80))
                y := Integer(data.Get("y", 80))
                if (mid != "") {
                    this.config.SetRotationWindowPos(mid, x, y)
                    if (this.rotationMgr && this.rotationMgr.IsWindowOpen(mid))
                        this.rotationMgr.GetWindow(mid).MoveTo(x, y, true)
                    this._PushState()
                }

            case "alignWidgetGrid":
                mid := data.Get("mappingId", "")
                if (mid != "" && this.rotationMgr && this.rotationMgr.IsWindowOpen(mid)) {
                    w := this.rotationMgr.GetWindow(mid)
                    b := w.GetBounds()
                    gs := this.config.GetGridSize()
                    snapped := RotationManager.ComputeSnappedPos(b.x, b.y, b.w, b.h, [], gs, gs)
                    w.MoveTo(snapped.x, snapped.y, true)
                    this._PushState()
                }

            case "rebindControl":
                this._OpenRebindDetectDialog(data.Get("mappingId", ""))

            case "unbindControl":
                this._UnbindControl(data.Get("mappingId", ""))

            case "setKeyboardTrigger":
                this._SetKeyboardTrigger(data.Get("mappingId", ""), data.Get("trigger", ""))

            case "captureKeyboardTrigger":
                this._CaptureKeyboardTrigger(data.Get("mappingId", ""))

            case "captureActionKey":
                this._CaptureActionKey(data.Get("mappingId", ""))

            case "captureStepKey":
                this._CaptureStepKey()

            case "saveWidgetAction":
                this._SaveWidgetAction(data)

            case "setMacroMode":
                this._SetMacroMode(data.Get("mappingId", ""), data.Get("mode", "step_cycle"))

            case "addMacroStep":
                this._AddMacroStep(data)

            case "moveStep":
                this._MoveStep(data.Get("mappingId", ""), Integer(data.Get("index", 0)), Integer(data.Get("dir", 0)))

            case "removeStep":
                this._RemoveStep(data.Get("mappingId", ""), Integer(data.Get("index", 0)))

            case "clearSteps":
                this._ClearSteps(data.Get("mappingId", ""))

            case "openStepStyle":
                this._OpenStepStyleDialog(data.Get("mappingId", ""), Integer(data.Get("index", 0)))

            case "openStepOverrides":
                this._OpenStepOverridesDialog(data.Get("mappingId", ""), Integer(data.Get("index", 0)))

            case "bulkDelaySteps":
                this._BulkDelaySteps(data.Get("mappingId", ""))

            case "saveWidgetCooldown":
                this._SaveWidgetCooldown(data)

            case "testCooldownFade":
                this._TestCooldownFade(data.Get("mappingId", ""))

            case "resetWidgetCooldown":
                this._ResetWidgetCooldown(data.Get("mappingId", ""))

            case "resetGroupCooldowns":
                this._ResetGroupCooldowns(data.Get("groupId", ""))

            case "resetAllCooldowns":
                this._ResetAllCooldowns()

            case "renameWidget":
                mid := data.Get("mappingId", "")
                nm := Trim(String(data.Get("name", "")))
                m := this.config.FindMappingById(mid)
                if (m is Map && nm != "") {
                    m["name"] := nm
                    this._PersistAndSync()
                }

            case "setWidgetEnabled":
                mid := data.Get("mappingId", "")
                m := this.config.FindMappingById(mid)
                if (m is Map) {
                    m["enabled"] := data.Get("enabled", 1) ? 1 : 0
                    this._PersistAndSync()
                }

            case "duplicateWidget":
                this._DuplicateMappingById(data.Get("mappingId", ""))

            case "deleteWidget":
                this._RemoveMappingById(data.Get("mappingId", ""))
        }
    }

    ; =========================================================================
    ; IMPLEMENTAÇÃO DAS AÇÕES DE WIDGETS, MACROS E PERFIS
    ; =========================================================================
    _PersistAndSync(selectType := "", selectId := "") {
        this.config.SaveProfile()
        if (this.rotationMgr)
            this.rotationMgr.SyncAllFromConfig()
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        this._PushState(selectType, selectId)
    }

    _SaveQuickSettings(data) {
        this.config.currentProfile["targetWindow"] := Trim(String(data.Get("targetWindow", "")))
        this.config.SaveProfile()

        sendMode := (data.Get("sendMode", "Event") = "Input") ? "Input" : "Event"
        dz := Max(5, Min(90, Integer(data.Get("deadzonePercent", 35))))
        this.config.settings["sendMode"] := sendMode
        this.config.settings["deadzonePercent"] := dz
        this.config.SaveSettings()

        if (this.inputMgr)
            this.inputMgr.ApplySettings()
        if (this.rotationMgr)
            this.rotationMgr.CheckTargetVisibility()
        this._PushState()
    }

    _SaveWidgetDisplay(data) {
        m := this.config.FindMappingById(data.Get("mappingId", ""))
        if !(m is Map)
            return
        act := m["action"]
        if (data.Has("syncRotation"))
            act["syncRotation"] := data["syncRotation"] ? 1 : 0
        if (data.Has("widgetShape") && data["widgetShape"] != "")
            act["widgetShape"] := ConfigManager.NormalizeShape(data["widgetShape"])
        if (data.Has("rotationOrientation") && data["rotationOrientation"] != "")
            act["rotationOrientation"] := (StrLower(data["rotationOrientation"]) = "horizontal") ? "horizontal" : "vertical"

        w := Max(22, Min(240, Integer(data.Get("widgetWidth", act.Get("widgetWidth", 50)))))
        h := Max(22, Min(240, Integer(data.Get("widgetHeight", act.Get("widgetHeight", 50)))))
        act["widgetWidth"] := w
        act["widgetHeight"] := h
        act["rotationCircleSize"] := Max(22, Min(100, Integer(Round((w + h) / 2.0))))
        act["_dimExplicit"] := 1
        if (data.Has("widgetLockRatio"))
            act["widgetLockRatio"] := data["widgetLockRatio"] ? 1 : 0
        if (data.Has("widgetOpacity"))
            act["widgetOpacity"] := Max(10, Min(100, Integer(data["widgetOpacity"])))
        if (data.Has("circleText"))
            act["circleText"] := Trim(String(data["circleText"]))

        this._PersistAndSync()
    }

    _SaveWidgetAction(data) {
        m := this.config.FindMappingById(data.Get("mappingId", ""))
        if !(m is Map)
            return
        act := m["action"]
        t := data.Get("type", "key")
        act["type"] := t
        if (t = "key") {
            act["key"] := Trim(String(data.Get("key", "")))
            act["modifiers"] := []
        } else if (t = "combo") {
            act["key"] := Trim(String(data.Get("key", "")))
            act["modifiers"] := (data.Has("modifiers") && data["modifiers"] is Array) ? data["modifiers"] : []
        } else if (t = "mouse") {
            act["mouseButton"] := data.Get("mouseButton", "LButton")
        }
        if (t != "macro") {
            act["triggerMode"] := data.Get("triggerMode", "hold")
            act["turboMs"] := Max(20, Integer(data.Get("turboMs", 120)))
        } else if (!act.Has("triggerMode") || act["triggerMode"] = "hold" || act["triggerMode"] = "tap") {
            act["triggerMode"] := "step_cycle"
        }
        this._PersistAndSync()
    }

    _UnbindControl(mappingId) {
        m := this.config.FindMappingById(mappingId)
        if !(m is Map)
            return
        m["backend"] := "Widget"
        m["deviceId"] := "WIDGET"
        m["deviceName"] := "Widget (Tela / Teclado)"
        m["inputId"] := "HUD_" A_TickCount "_" Random(100, 999)
        m["inputLabel"] := "Somente Tela/Teclado"
        this._PersistAndSync()
    }

    _SetKeyboardTrigger(mappingId, rawText) {
        if (mappingId = "")
            return
        clean := Trim(String(rawText))
        if (clean = "" || StrLower(clean) = "(nenhum)") {
            this.config.ClearWidgetKeyboardTrigger(mappingId)
        } else {
            parsed := InspectorPanel.ParseKeyboardTriggerText(clean)
            if (parsed.key != "")
                this.config.SetWidgetKeyboardTrigger(mappingId, parsed.key, parsed.modifiers)
        }
        this._PersistAndSync()
    }

    _SetMacroMode(mappingId, mode) {
        m := this.config.FindMappingById(mappingId)
        if !(m is Map)
            return
        m["action"]["type"] := "macro"
        m["action"]["triggerMode"] := mode
        this._PersistAndSync()
    }

    _AddMacroStep(data) {
        m := this.config.FindMappingById(data.Get("mappingId", ""))
        if !(m is Map)
            return
        act := m["action"]
        if !act.Has("steps") || !(act["steps"] is Array)
            act["steps"] := []
        kind := StrLower(Trim(String(data.Get("kind", "tap"))))
        ms := Max(0, Integer(data.Get("delayAfterMs", 100)))

        if (kind = "wait") {
            act["steps"].Push(Map("kind", "wait", "ms", Max(10, ms)))
        } else if (kind = "mouse") {
            mBtn := Trim(String(data.Get("mouseButton", "LButton")))
            if (mBtn = "")
                mBtn := "LButton"
            act["steps"].Push(Map("kind", "mouse", "mouseButton", mBtn, "holdMs", 30, "delayAfterMs", ms))
        } else {
            k := Trim(String(data.Get("key", "")))
            if (k = "")
                return
            mods := (data.Has("modifiers") && data["modifiers"] is Array) ? data["modifiers"] : []
            kCode := (kind = "keydown") ? "keydown" : ((kind = "keyup") ? "keyup" : "tap")
            act["steps"].Push(Map("kind", kCode, "key", k, "modifiers", mods, "holdMs", 35, "delayAfterMs", ms))
        }
        act["type"] := "macro"
        if (!act.Has("triggerMode") || (act["triggerMode"] != "once" && act["triggerMode"] != "repeat_hold" && act["triggerMode"] != "toggle_loop" && act["triggerMode"] != "step_cycle"))
            act["triggerMode"] := "step_cycle"
        this._PersistAndSync()
    }

    _ClearSteps(mappingId) {
        m := this.config.FindMappingById(mappingId)
        if !(m is Map)
            return
        m["action"]["steps"] := []
        this._PersistAndSync()
    }

    _StopActiveHook() {
        if (this._activeHook) {
            try this._activeHook.Stop()
            this._activeHook := ""
        }
    }

    _CaptureKeyOrSideMouse(timeoutSec := 6) {
        this._StopActiveHook()
        this._captureMouseResult := ""

        ih := InputHook("T" timeoutSec)
        ih.VisibleNonText := false
        ih.KeyOpt("{All}", "E")
        ih.KeyOpt("{LCtrl}{RCtrl}{LShift}{RShift}{LAlt}{RAlt}{LWin}{RWin}", "-E")
        this._activeHook := ih

        ; Registra captura temporária dos botões laterais e botão do meio do mouse (XButton1, XButton2, MButton)
        mouseBtns := ["*XButton1", "*XButton2", "*MButton"]
        HotIf()
        for mb in mouseBtns {
            btnName := SubStr(mb, 2)
            try Hotkey(mb, ObjBindMethod(this, "_OnCapturedSideMouse", btnName), "On")
        }

        ih.Start()
        ih.Wait()

        ; Limpa imediatamente as hotkeys temporárias e restaura KeyboardSync do perfil
        HotIf()
        for mb in mouseBtns {
            try Hotkey(mb, "Off")
        }
        this._activeHook := ""
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()

        if (this._captureMouseResult is Object) {
            res := this._captureMouseResult
            this._captureMouseResult := ""
            return res
        }

        if (ih.EndReason = "EndKey" && ih.EndKey != "" && ih.EndKey != "Escape") {
            endMods := ih.EndMods
            mods := []
            if InStr(endMods, "^")
                mods.Push("Ctrl")
            if InStr(endMods, "+")
                mods.Push("Shift")
            if InStr(endMods, "!")
                mods.Push("Alt")
            if InStr(endMods, "#")
                mods.Push("Win")
            return { key: ih.EndKey, modifiers: mods, isMouse: false }
        }
        return ""
    }

    _OnCapturedSideMouse(btnName, *) {
        mods := []
        if GetKeyState("Ctrl", "P")
            mods.Push("Ctrl")
        if GetKeyState("Shift", "P")
            mods.Push("Shift")
        if GetKeyState("Alt", "P")
            mods.Push("Alt")
        if GetKeyState("LWin", "P") || GetKeyState("RWin", "P")
            mods.Push("Win")
        this._captureMouseResult := { key: btnName, modifiers: mods, isMouse: true }
        if (this._activeHook)
            try this._activeHook.Stop()
    }

    _CaptureGroupRadialTrigger(groupId) {
        if (groupId = "")
            return
        cap := this._CaptureKeyOrSideMouse(6)
        if (cap is Object && cap.key != "") {
            this.config.SetGroupRadialTrigger(groupId, cap.key, cap.modifiers)
            if (this.inputMgr)
                this.inputMgr.SyncWatchedMappings()
            this._PushState("group", groupId)
        } else {
            try this.gui.Control.PostWebMessageAsJson(Json.Stringify(Map("type", "captureDone")))
        }
    }

    _CaptureKeyboardTrigger(mappingId) {
        if (mappingId = "")
            return
        cap := this._CaptureKeyOrSideMouse(6)
        if (cap is Object && cap.key != "") {
            this.config.SetWidgetKeyboardTrigger(mappingId, cap.key, cap.modifiers)
            this._PersistAndSync("widget", mappingId)
        } else {
            try this.gui.Control.PostWebMessageAsJson(Json.Stringify(Map("type", "captureDone")))
        }
    }

    _CaptureActionKey(mappingId) {
        m := this.config.FindMappingById(mappingId)
        if !(m is Map)
            return
        cap := this._CaptureKeyOrSideMouse(5)
        if (cap is Object && cap.key != "") {
            if (cap.isMouse) {
                m["action"]["type"] := "mouse"
                m["action"]["mouseButton"] := cap.key
            } else {
                m["action"]["key"] := cap.key
            }
            this._PersistAndSync("widget", mappingId)
        } else {
            try this.gui.Control.PostWebMessageAsJson(Json.Stringify(Map("type", "captureDone")))
        }
    }

    _CaptureStepKey() {
        cap := this._CaptureKeyOrSideMouse(5)
        if (cap is Object && cap.key != "") {
            try this.gui.Control.PostWebMessageAsJson(Json.Stringify(Map(
                "type", "capturedStepKey",
                "key", cap.key,
                "isMouse", cap.isMouse ? 1 : 0
            )))
        } else {
            try this.gui.Control.PostWebMessageAsJson(Json.Stringify(Map("type", "captureDone")))
        }
    }

    _MoveStep(mappingId, idx, dir) {
        m := this.config.FindMappingById(mappingId)
        if !(m is Map)
            return
        steps := m["action"].Get("steps", [])
        target := idx + dir
        if (idx < 1 || target < 1 || target > steps.Length)
            return
        tmp := steps[idx]
        steps[idx] := steps[target]
        steps[target] := tmp
        this._PersistAndSync()
    }

    _RemoveStep(mappingId, idx) {
        m := this.config.FindMappingById(mappingId)
        if !(m is Map)
            return
        steps := m["action"].Get("steps", [])
        if (idx >= 1 && idx <= steps.Length) {
            steps.RemoveAt(idx)
            this._PersistAndSync()
        }
    }

    _BulkDelaySteps(mappingId) {
        m := this.config.FindMappingById(mappingId)
        if !(m is Map)
            return
        steps := m["action"].Get("steps", [])
        if !(steps is Array) || steps.Length = 0 {
            MsgBox("Adicione pelo menos um passo na macro antes de alterar os atrasos.", "Trocar Todos os Atrasos", "Iconi")
            return
        }
        ib := InputBox(
            "Digite o novo valor de atraso (em ms) para aplicar em todos os " steps.Length " passos desta macro:",
            "Trocar Todos os Atrasos (ms)",
            "w360 h135",
            "100"
        )
        if (ib.Result != "OK")
            return
        raw := Trim(ib.Value)
        if !RegExMatch(raw, "^\d+$") {
            MsgBox("Informe um número inteiro válido em milissegundos (ex: 50, 100, 250).", "Valor inválido", "Icon!")
            return
        }
        ms := Max(0, Integer(raw))
        for s in steps {
            if !(s is Map)
                continue
            if (s.Get("kind", "tap") = "wait")
                s["ms"] := Max(10, ms)
            else {
                s["delayAfterMs"] := ms
                if (s.Has("ms"))
                    s.Delete("ms")
            }
        }
        this._PersistAndSync()
    }

    _OpenWidgetStyleDialog(mappingId) {
        m := this.config.FindMappingById(mappingId)
        if !(m is Map)
            return
        if (this._styleDlg)
            this._styleDlg.Close()
        capturedId := mappingId
        this._styleDlg := StepStyleDialog(
            this.gui.Hwnd,
            1,
            m["action"],
            (styleMap) => this._OnWidgetStyleSaved(capturedId, styleMap)
        )
        this._styleDlg.Show()
    }

    _OnWidgetStyleSaved(mappingId, styleMap) {
        this._styleDlg := ""
        m := this.config.FindMappingById(mappingId)
        if !(m is Map)
            return
        act := m["action"]
        act["circleText"] := styleMap.Get("circleText", "")
        act["circleColor"] := styleMap.Get("circleColor", "")
        act["circleActiveColor"] := styleMap.Get("circleActiveColor", "")
        act["circleTextColor"] := styleMap.Get("circleTextColor", "")
        act["circleImage"] := styleMap.Get("circleImage", "")
        act["circleImageFit"] := styleMap.Get("circleImageFit", "cover")
        if (styleMap.Get("circleShape", "") != "")
            act["widgetShape"] := styleMap["circleShape"]
        this._PersistAndSync()
    }

    _OpenStepStyleDialog(mappingId, row) {
        m := this.config.FindMappingById(mappingId)
        if !(m is Map)
            return
        steps := m["action"].Get("steps", [])
        if (row < 1 || row > steps.Length)
            return
        if (this._styleDlg)
            this._styleDlg.Close()
        capturedId := mappingId
        capturedRow := row
        this._styleDlg := StepStyleDialog(
            this.gui.Hwnd,
            row,
            steps[row],
            (styleMap) => this._OnStepStyleSaved(capturedId, capturedRow, styleMap)
        )
        this._styleDlg.Show()
    }

    _OnStepStyleSaved(mappingId, row, styleMap) {
        this._styleDlg := ""
        m := this.config.FindMappingById(mappingId)
        if !(m is Map)
            return
        steps := m["action"].Get("steps", [])
        if (row < 1 || row > steps.Length)
            return
        s := steps[row]
        for k, v in styleMap
            s[k] := v
        this._PersistAndSync()
    }

    _OpenStepOverridesDialog(mappingId, row) {
        m := this.config.FindMappingById(mappingId)
        if !(m is Map)
            return
        steps := m["action"].Get("steps", [])
        if (row < 1 || row > steps.Length)
            return
        if (this._overridesDlg)
            this._overridesDlg.Close()
        capturedId := mappingId
        capturedRow := row
        this._overridesDlg := StepOverridesDialog(
            this.gui.Hwnd,
            this.config,
            mappingId,
            row,
            steps[row].Get("overrides", []),
            (newOvs) => this._OnStepOverridesSaved(capturedId, capturedRow, newOvs)
        )
        this._overridesDlg.Show()
    }

    _OnStepOverridesSaved(mappingId, row, newOvs) {
        this._overridesDlg := ""
        m := this.config.FindMappingById(mappingId)
        if !(m is Map)
            return
        steps := m["action"].Get("steps", [])
        if (row < 1 || row > steps.Length)
            return
        steps[row]["overrides"] := newOvs
        this._PersistAndSync()
    }

    _SaveWidgetCooldown(data) {
        m := this.config.FindMappingById(data.Get("mappingId", ""))
        if !(m is Map)
            return
        act := m["action"]
        act["cooldownSec"] := Max(0, Integer(data.Get("cooldownSec", 0)))
        act["cooldownDisplayMode"] := ConfigManager.NormalizeCooldownDisplayMode(data.Get("cooldownDisplayMode", "always"))
        act["fadeDurationMs"] := Max(0, Min(3000, Integer(data.Get("fadeDurationMs", 300))))
        this._PersistAndSync()
    }

    _TestCooldownFade(mappingId) {
        m := this.config.FindMappingById(mappingId)
        if !(m is Map) || !this.rotationMgr
            return
        if (!this.rotationMgr.IsWindowOpen(mappingId))
            this.rotationMgr.OpenWindow(mappingId, "", "", true)
        w := this.rotationMgr.GetWindow(mappingId)
        if (w) {
            cdSec := Max(3, Min(15, Integer(m["action"].Get("cooldownSec", 0))))
            w.StartVisualCooldownPreview(cdSec)
        }
        this._PushState()
    }

    _ResetWidgetCooldown(mappingId) {
        if (mappingId = "")
            return
        if (this.rotationMgr)
            this.rotationMgr.ResetWidgetCooldown(mappingId)
        else if (this.executor)
            this.executor.ClearMappingCooldowns(mappingId)
    }

    _ResetGroupCooldowns(groupId) {
        if (groupId = "")
            return
        if (this.rotationMgr)
            this.rotationMgr.ResetGroupCooldowns(groupId)
    }

    _ResetAllCooldowns() {
        if (this.rotationMgr)
            this.rotationMgr.ResetAllCooldowns()
        else if (this.executor)
            this.executor.ClearCooldowns()
    }

    ; =========================================================================
    ; PERFIS, GRUPOS, DIÁLOGOS E ATUALIZAÇÕES
    ; =========================================================================
    _SwitchProfile(newName) {
        if (newName = "" || newName = this.config.currentProfileName)
            return
        if (this.rotationMgr)
            this.rotationMgr.CloseAll()
        this.executor.ReleaseAll()
        this.config.LoadProfile(newName)
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        if (this.rotationMgr) {
            this.rotationMgr.RestoreVisibleWidgets()
            this.rotationMgr.CheckTargetVisibility()
        }
        this.RefreshUI()
    }

    _OnNewProfile() {
        ib := InputBox("Digite o nome do novo perfil (ex: PXG, DualShock3, Jogo):", "Novo Perfil", "w340 h130")
        if (ib.Result != "OK")
            return
        name := ConfigManager.SanitizeName(ib.Value)
        if (name = "") {
            MsgBox("Nome de perfil inválido.", "Perfil", "Icon!")
            return
        }
        if (this.rotationMgr)
            this.rotationMgr.CloseAll()
        this.executor.ReleaseAll()
        this.config.CreateProfile(name)
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        if (this.rotationMgr)
            this.rotationMgr.CheckTargetVisibility()
        this.RefreshUI()
    }

    _OnDeleteProfile() {
        cur := this.config.currentProfileName
        if (cur = "default") {
            MsgBox("O perfil 'default' não pode ser excluído.", "Perfil", "Iconi")
            return
        }
        res := MsgBox("Deseja excluir o perfil '" cur "' permanentemente?", "Excluir Perfil", "YesNo Icon?")
        if (res != "Yes")
            return
        if (this.rotationMgr)
            this.rotationMgr.CloseAll()
        this.executor.ReleaseAll()
        this.config.DeleteProfile(cur)
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        if (this.rotationMgr) {
            this.rotationMgr.RestoreVisibleWidgets()
            this.rotationMgr.CheckTargetVisibility()
        }
        this.RefreshUI()
    }

    _OnExportProfile() {
        if (this.rotationMgr)
            this.rotationMgr.PersistAllOpenPositions()
        defaultFile := this.config.currentProfileName "_export.json"
        destPath := FileSelect("S16", defaultFile, "Exportar Perfil Completo — JoystickPxg", "Perfil JoystickPxg (*.json)")
        if (destPath = "")
            return
        if !RegExMatch(destPath, "i)\.json$")
            destPath .= ".json"
        res := this.config.ExportProfile(destPath)
        if (res["ok"]) {
            MsgBox(
                "Perfil '" res["profileName"] "' exportado com sucesso!`n`n"
                . "• Widgets / mapeamentos: " res["widgets"] "`n"
                . "• Grupos: " res["groups"] "`n"
                . "• Posições na tela salvas: " res["positions"] "`n"
                . "• Imagens e ícones embutidos: " res.Get("assets", 0),
                "Exportar Perfil — JoystickPxg",
                "Iconi"
            )
        } else {
            MsgBox("Não foi possível exportar o perfil:`n" res["error"], "Exportar Perfil — JoystickPxg", "Icon!")
        }
    }

    _OnImportProfile() {
        srcPath := FileSelect(3, "", "Importar Perfil — JoystickPxg", "Perfil JoystickPxg (*.json)")
        if (srcPath = "")
            return
        suggested := this.config.ReadExportedProfileName(srcPath)
        if (suggested = "")
            suggested := "importado"
        ib := InputBox("Digite o nome para salvar o perfil importado:", "Importar Perfil — JoystickPxg", "w360 h130", suggested)
        if (ib.Result != "OK")
            return
        targetName := ConfigManager.SanitizeName(ib.Value)
        if (targetName = "") {
            MsgBox("Nome de perfil inválido.", "Importar Perfil — JoystickPxg", "Icon!")
            return
        }
        existingPath := this.config.profilesDir "\" targetName ".json"
        if FileExist(existingPath) {
            ans := MsgBox("Já existe um perfil chamado '" targetName "'.`nDeseja substituí-lo pelo perfil importado?", "Confirmar Substituição", "YesNo Icon?")
            if (ans != "Yes")
                return
        }
        if (this.rotationMgr)
            this.rotationMgr.CloseAll()
        this.executor.ReleaseAll()
        res := this.config.ImportProfile(srcPath, targetName, true)
        if (!res["ok"]) {
            MsgBox("Não foi possível importar o perfil:`n" res["error"], "Importar Perfil — JoystickPxg", "Icon!")
            return
        }
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        if (this.rotationMgr) {
            this.rotationMgr.RestoreVisibleWidgets()
            this.rotationMgr.CheckTargetVisibility()
        }
        this.RefreshUI()
        MsgBox(
            "Perfil '" res["profileName"] "' importado e ativado com sucesso!`n`n"
            . "• Widgets / mapeamentos: " res["widgets"] "`n"
            . "• Grupos: " res["groups"] "`n"
            . "• Posições na tela restauradas: " res["positions"] "`n"
            . "• Imagens e ícones restaurados em assets/: " res.Get("assets", 0),
            "Importar Perfil — JoystickPxg",
            "Iconi"
        )
    }

    _OnExportWidgetGroup(groupId) {
        grp := this.config.GetWidgetGroup(groupId)
        if !(grp is Map)
            return
        if (this.rotationMgr)
            this.rotationMgr.PersistAllOpenPositions()
        safeName := ConfigManager.SanitizeName(grp.Get("name", "pacote"))
        if (safeName = "")
            safeName := "pacote"
        defaultFile := safeName "_pacote.json"
        destPath := FileSelect("S16", defaultFile, "Exportar Pacote de Widgets — JoystickPxg", "Pacote de Widgets (*.json)")
        if (destPath = "")
            return
        if !RegExMatch(destPath, "i)\.json$")
            destPath .= ".json"
        res := this.config.ExportWidgetGroup(groupId, destPath)
        if (res["ok"]) {
            MsgBox(
                "Pacote de widgets '" res["packageName"] "' exportado com sucesso!`n`n"
                . "• Widgets incluídos: " res["widgets"] "`n"
                . "• Posições na tela salvas: " res["positions"] "`n"
                . "• Imagens e ícones embutidos (assets/): " res.Get("assets", 0) "`n`n"
                . "Você pode enviar este arquivo .json para outra pessoa importar direto no perfil dela (com todas as imagens incluídas).",
                "Exportar Pacote de Widgets — JoystickPxg",
                "Iconi"
            )
        } else {
            MsgBox("Não foi possível exportar o pacote:`n" res["error"], "Exportar Pacote de Widgets — JoystickPxg", "Icon!")
        }
    }

    _OnImportWidgetGroup() {
        srcPath := FileSelect(3, "", "Importar Pacote de Widgets — JoystickPxg", "Pacote de Widgets (*.json)")
        if (srcPath = "")
            return
        suggested := this.config.ReadExportedWidgetPackageName(srcPath)
        if (suggested = "")
            suggested := "Pacote Importado"
        ib := InputBox("Nome da pasta para o pacote de widgets importado:", "Importar Pacote de Widgets — JoystickPxg", "w360 h130", suggested)
        if (ib.Result != "OK")
            return
        targetName := Trim(ib.Value)
        if (targetName = "")
            targetName := suggested

        res := this.config.ImportWidgetGroup(srcPath, targetName)
        if (!res["ok"]) {
            MsgBox("Não foi possível importar o pacote:`n" res["error"], "Importar Pacote de Widgets — JoystickPxg", "Icon!")
            return
        }
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        if (this.rotationMgr) {
            this.rotationMgr.RestoreVisibleWidgets()
            this.rotationMgr.SyncGroupAnchors()
        }
        this.RefreshUI("group", res["groupId"])
        MsgBox(
            "Pacote '" res["groupName"] "' importado com sucesso para o perfil '" this.config.currentProfileName "'!`n`n"
            . "• Widgets adicionados: " res["widgets"] "`n"
            . "• Posições restauradas: " res["positions"] "`n"
            . "• Imagens e ícones restaurados em assets/: " res.Get("assets", 0),
            "Importar Pacote de Widgets — JoystickPxg",
            "Iconi"
        )
    }

    _OnCreateNewGroup() {
        nextNum := this.config.ListWidgetGroups().Length + 1
        ib := InputBox("Nome do novo Grupo de Widgets:", "Novo Grupo", "w320 h125", "Grupo " nextNum)
        if (ib.Result != "OK")
            return
        grp := this.config.CreateWidgetGroup(Trim(ib.Value))
        if (grp is Map)
            this._PushState("group", grp["id"])
        else
            this._PushState()
    }

    _DeleteGroupById(groupId) {
        grp := this.config.GetWidgetGroup(groupId)
        if !(grp is Map)
            return
        res := MsgBox("Excluir o grupo '" grp["name"] "'?`n(Os widgets dentro dele não serão excluídos — ficarão em Sem Grupo.)", "Excluir Grupo", "YesNo Icon?")
        if (res != "Yes")
            return
        this.config.DeleteWidgetGroup(groupId)
        this._PushState()
    }

    _CreateNewWidget() {
        this._CreateNewWidgetInGroup("")
    }

    _CreateNewWidgetInGroup(groupId := "") {
        nextNum := this.config.GetMappings().Length + 1
        newWidget := ConfigManager.CreateStandaloneWidgetMapping("Widget #" nextNum)
        added := this.config.AddMapping(newWidget)
        if (groupId != "")
            this.config.MoveWidgetToGroup(added["id"], groupId)
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        if (this.rotationMgr)
            this.rotationMgr.OpenWindow(added["id"])
        if (groupId = "")
            this.config.SetWidgetVisible(added["id"], true)
        this._PushState("widget", added["id"])
    }

    _DuplicateMappingById(mappingId) {
        m := this.config.FindMappingById(mappingId)
        if !(m is Map)
            return
        copy := ConfigManager.DeepClone(m)
        copy["id"] := ""
        copy["name"] := copy.Get("name", "Widget") " (cópia)"
        added := this.config.AddMapping(copy)
        gid := this.config.FindWidgetGroupId(mappingId)
        if (gid != "")
            this.config.MoveWidgetToGroup(added["id"], gid)
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        this._PushState("widget", added["id"])
    }

    _RemoveMappingById(mappingId) {
        mappings := this.config.GetMappings()
        foundIdx := 0
        for idx, m in mappings {
            if (m.Get("id", "") = mappingId) {
                foundIdx := idx
                break
            }
        }
        if (foundIdx = 0)
            return
        name := mappings[foundIdx].Get("name", "Widget")
        res := MsgBox("Remover o widget / mapeamento '" name "'?", "Confirmar Exclusão", "YesNo Icon?")
        if (res != "Yes")
            return
        if (this.rotationMgr)
            this.rotationMgr.CloseWindow(mappingId)
        this.executor.ReleaseAll()
        this.config.RemoveMapping(foundIdx)
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        this._PushState()
    }

    _OpenDetectDialog() {
        if (!this.inputMgr)
            return
        this._rebindTargetId := ""
        if (this._detectDlg)
            this._detectDlg.Close()
        this._detectDlg := DetectDialog(
            this.gui.Hwnd,
            this.inputMgr,
            this.config,
            ObjBindMethod(this, "_OnNewButtonDetected")
        )
        this._detectDlg.Show()
    }

    _OpenRebindDetectDialog(mappingId) {
        if (!this.inputMgr || mappingId = "")
            return
        this._rebindTargetId := mappingId
        if (this._detectDlg)
            this._detectDlg.Close()
        this._detectDlg := DetectDialog(
            this.gui.Hwnd,
            this.inputMgr,
            this.config,
            ObjBindMethod(this, "_OnNewButtonDetected")
        )
        this._detectDlg.Show()
    }

    _OnNewButtonDetected(newMapping, openEditor) {
        this._detectDlg := ""
        if (this._rebindTargetId != "") {
            target := this.config.FindMappingById(this._rebindTargetId)
            rebindId := this._rebindTargetId
            this._rebindTargetId := ""
            if (target is Map) {
                target["backend"] := newMapping.Get("backend", target["backend"])
                target["deviceId"] := newMapping.Get("deviceId", target["deviceId"])
                target["deviceName"] := newMapping.Get("deviceName", target["deviceName"])
                target["inputId"] := newMapping.Get("inputId", target["inputId"])
                target["inputLabel"] := newMapping.Get("inputLabel", target.Get("inputLabel", ""))
                this._PersistAndSync("widget", rebindId)
                return
            }
        }
        added := this.config.AddMapping(newMapping)
        if (this.inputMgr)
            this.inputMgr.SyncWatchedMappings()
        this._PushState("widget", added["id"])
    }

    _OpenDeviceMonitor() {
        if (!this.inputMgr)
            return
        if (this._monitorDlg)
            this._monitorDlg.Close()
        this._monitorDlg := DeviceMonitor(
            this.gui.Hwnd,
            this.inputMgr,
            this.config,
            ObjBindMethod(this, "_OnNewButtonDetected")
        )
        this._monitorDlg.Show()
    }

    _OpenWidgetPacksDialog() {
        if (this._packsDlg)
            this._packsDlg.Close()
        this._packsDlg := WidgetPacksDialog(
            this.gui.Hwnd,
            this.config,
            this.rotationMgr,
            ObjBindMethod(this, "_PushState")
        )
        this._packsDlg.Show()
    }

    _RunStartupUpdateCheck() {
        try this.CheckForUpdates(true)
    }

    CheckForUpdates(silent := false) {
        if !this.updater
            return Map("ok", false, "error", "UpdateManager não inicializado.")
        res := this.updater.CheckForUpdate()
        if (!res["ok"]) {
            if (!silent)
                MsgBox("Não foi possível verificar atualizações agora.`n`nDetalhes: " res["error"], "Atualizações — JoystickPxg", "Icon!")
            return res
        }
        if (!res["updateAvailable"]) {
            if (!silent)
                MsgBox("Você já está na versão mais recente do JoystickPxg (v" res["localVersion"] ").", "Atualizações — JoystickPxg", "Iconi")
            return res
        }
        notes := Trim(res.Get("notes", ""))
        notesBlock := (notes != "") ? ("`n`nNovidades:`n" notes) : ""
        prompt := "Uma nova versão do JoystickPxg está disponível!`n`n"
            . "Versão instalada: v" res["localVersion"] "`n"
            . "Nova versão: v" res["remoteVersion"]
            . notesBlock
            . "`n`nSeus perfis (profiles/), imagens (assets/) e configurações (settings.json) serão mantidos intactos."
            . "`n`nDeseja baixar e atualizar agora?"
        ans := MsgBox(prompt, "Nova Atualização Disponível — JoystickPxg", "YesNo Iconi")
        if (ans != "Yes")
            return res
        inst := this.updater.DownloadAndInstallUpdate(res["downloadUrl"])
        if (inst["ok"]) {
            MsgBox(
                "Atualização para v" res["remoteVersion"] " concluída com sucesso! (" inst["updatedFiles"] " arquivos atualizados)`n`n"
                . "O JoystickPxg será reiniciado agora.",
                "Atualização Concluída — JoystickPxg",
                "Iconi"
            )
            Reload()
        } else {
            openPage := MsgBox(
                "Não foi possível aplicar a atualização automaticamente.`n`nMotivo: " inst["error"]
                . "`n`nDeseja abrir a página de releases no GitHub?",
                "Erro na Atualização — JoystickPxg",
                "YesNo Icon!"
            )
            if (openPage = "Yes" && res.Get("releaseUrl", "") != "")
                try Run(res["releaseUrl"])
        }
        return res
    }

    ; =========================================================================
    ; CALLBACKS DO BACKEND (INPUT, ROTATION, OVERRIDES)
    ; =========================================================================
    _OnRotationManagerChanged() {
        this._PushState()
    }

    _OnRowHighlight(rowIdx, isDown) {
        if (!this._webReady || !this.gui)
            return
        mappings := this.config.GetMappings()
        if (rowIdx >= 1 && rowIdx <= mappings.Length) {
            mid := mappings[rowIdx].Get("id", "")
            if (mid != "") {
                try this.gui.Control.PostWebMessageAsJson(Json.Stringify(Map(
                    "type", "highlight",
                    "mappingId", mid,
                    "isDown", isDown ? 1 : 0
                )))
            }
        }
    }

    _OnGroupRadialTrigger(groupId, isDown) {
        if (this.rotationMgr)
            this.rotationMgr.HandleRadialTrigger(groupId, isDown)
    }

    _OnMappingTriggered(mapping) {
    }

    _OnMacroStepExecuted(mappingId, executedStepIdx, totalSteps) {
        if (this.rotationMgr)
            this.rotationMgr.OnMacroStepExecuted(mappingId, executedStepIdx)
    }

    _OnOverridesChanged() {
        this._PushState()
    }

    _OnExitApp() {
        this._StopActiveHook()
        if (this._fnAppCommand)
            try OnMessage(0x0319, this._fnAppCommand, 0)
        if (this._styleDlg)
            try this._styleDlg.Close()
        if (this._overridesDlg)
            try this._overridesDlg.Close()
        if (this._detectDlg)
            try this._detectDlg.Close()
        if (this._monitorDlg)
            try this._monitorDlg.Close()
        if (this._packsDlg)
            try this._packsDlg.Close()
        if (this.rotationMgr) {
            this.rotationMgr.StopTargetMonitor()
            this.rotationMgr.CloseAll()
        }
        if (this.inputMgr)
            this.inputMgr.Stop()
        else if (this.executor)
            this.executor.ReleaseAll()
        ExitApp()
    }
}
