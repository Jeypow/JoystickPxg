#Requires AutoHotkey v2.0

/**
 * Gerenciador de perfis e configurações em JSON.
 */
class ConfigManager {
    static ROTATION_SLOT_COUNT := 6
    static SHAPE_CODES := ["circle", "square", "rounded_square", "triangle", "diamond", "hexagon"]
    static SHAPE_LABELS := ["Círculo", "Quadrado", "Quadrado Arredondado", "Triângulo", "Losango", "Hexágono"]
    static COOLDOWN_DISPLAY_MODES := ["always", "only_when_ready", "fade_in_during_cd"]
    static COOLDOWN_DISPLAY_LABELS := [
        "Sempre visível (mostra contagem)",
        "Exibir somente quando pronto (zerado)",
        "Sumir ao acionar e voltar em fade carregando"
    ]

    baseDir := ""
    profilesDir := ""
    settingsPath := ""
    settings := Map()
    currentProfileName := "default"
    currentProfile := Map()

    __New(baseDir) {
        this.baseDir := baseDir
        this.profilesDir := baseDir "\profiles"
        this.settingsPath := baseDir "\settings.json"
        if !DirExist(this.profilesDir)
            DirCreate(this.profilesDir)
        this.LoadSettings()
        this.LoadProfile(this.settings.Get("lastProfile", "default"))
    }

    LoadSettings() {
        this.settings := Map(
            "lastProfile", "default",
            "sendMode", "Event",
            "keyPressDuration", 35,
            "deadzonePercent", 35,
            "enableWinMM", 0,
            "ignoreXInputHid", 1,
            "rotationLocked", 0,
            "onlyShowWidgetsOnTargetWindow", 1,
            "gridSize", 20,
            "mainWindowOpacity", 88,
            "uiTheme", "dark",
            "checkUpdatesOnStartup", 1
        )
        if FileExist(this.settingsPath) {
            try {
                parsed := Json.Parse(FileRead(this.settingsPath, "UTF-8"))
                if (parsed is Map) {
                    for k, v in parsed
                        this.settings[k] := v
                }
            }
        }
    }

    SaveSettings() {
        this.settings["lastProfile"] := this.currentProfileName
        this._WriteUtf8(this.settingsPath, Json.Stringify(this.settings, 2))
    }

    IsOnlyShowWidgetsOnTargetWindow() {
        return !!this.settings.Get("onlyShowWidgetsOnTargetWindow", 1)
    }

    SetOnlyShowWidgetsOnTargetWindow(enabled) {
        this.settings["onlyShowWidgetsOnTargetWindow"] := enabled ? 1 : 0
        this.SaveSettings()
    }

    ListProfiles() {
        names := []
        loop files this.profilesDir "\*.json" {
            SplitPath(A_LoopFileName, , , , &nameNoExt)
            names.Push(nameNoExt)
        }
        if (names.Length = 0)
            names.Push("default")
        return names
    }

    LoadProfile(profileName) {
        cleanName := ConfigManager.SanitizeName(profileName)
        if (cleanName = "")
            cleanName := "default"

        path := this.profilesDir "\" cleanName ".json"
        this.currentProfileName := cleanName

        if FileExist(path) {
            try {
                parsed := Json.Parse(FileRead(path, "UTF-8"))
                if (parsed is Map) {
                    this.currentProfile := parsed
                    if !this.currentProfile.Has("name")
                        this.currentProfile["name"] := cleanName
                    if !this.currentProfile.Has("targetWindow")
                        this.currentProfile["targetWindow"] := ""
                    if !this.currentProfile.Has("mappings") || !(this.currentProfile["mappings"] is Array)
                        this.currentProfile["mappings"] := []
                    this._EnsureRotationConfig()
                    if (this._MigrateLegacyPositionsToProfile() || this._TransformProfileAssetPaths(this.currentProfile, false))
                        this.SaveProfile()
                    this.SaveSettings()
                    return this.currentProfile
                }
            }
        }

        ; Cria perfil novo padrão
        this.currentProfile := Map(
            "name", cleanName,
            "targetWindow", "",
            "mappings", []
        )
        this._EnsureRotationConfig()
        this.SaveProfile()
        this.SaveSettings()
        return this.currentProfile
    }

    SaveProfile() {
        path := this.profilesDir "\" this.currentProfileName ".json"
        this.currentProfile["name"] := this.currentProfileName
        this._WriteUtf8(path, Json.Stringify(this.currentProfile, 2))
    }

    CreateProfile(profileName) {
        cleanName := ConfigManager.SanitizeName(profileName)
        if (cleanName = "")
            return false
        this.currentProfileName := cleanName
        this.currentProfile := Map(
            "name", cleanName,
            "targetWindow", "",
            "mappings", []
        )
        this._EnsureRotationConfig()
        this.SaveProfile()
        this.SaveSettings()
        return true
    }

    DeleteProfile(profileName) {
        cleanName := ConfigManager.SanitizeName(profileName)
        if (cleanName = "" || cleanName = "default")
            return false
        path := this.profilesDir "\" cleanName ".json"
        if FileExist(path)
            FileDelete(path)
        if (this.currentProfileName = cleanName)
            this.LoadProfile("default")
        return true
    }

    GetMappings() {
        return this.currentProfile["mappings"]
    }

    AddMapping(mapping) {
        if !mapping.Has("id") || mapping["id"] = ""
            mapping["id"] := "m_" A_TickCount "_" Random(1000, 9999)
        this.currentProfile["mappings"].Push(mapping)
        this.SaveProfile()
        return mapping
    }

    UpdateMapping(index, mapping) {
        arr := this.currentProfile["mappings"]
        if (index >= 1 && index <= arr.Length) {
            arr[index] := mapping
            this.SaveProfile()
            return true
        }
        return false
    }

    RemoveMapping(index) {
        arr := this.currentProfile["mappings"]
        if (index >= 1 && index <= arr.Length) {
            removedId := arr[index].Get("id", "")
            arr.RemoveAt(index)
            if (removedId != "") {
                slots := this.GetRotationSlots()
                for i, sid in slots {
                    if (sid = removedId)
                        slots[i] := ""
                }
                this._RemoveOverrideReferences(removedId)
                this.RemoveRotationWindowPos(removedId)
                this._RemoveLayoutReferences(removedId)
                this._RemoveWidgetPackReferences(removedId)
                this._RemoveWidgetGroupReferences(removedId)
            }
            this.SaveProfile()
            return true
        }
        return false
    }

    _RemoveOverrideReferences(removedId) {
        for m in this.currentProfile["mappings"] {
            if !(m is Map) || !m.Has("action") || !(m["action"] is Map)
                continue
            steps := m["action"].Get("steps", [])
            if !(steps is Array)
                continue
            for step in steps {
                if !(step is Map) || !step.Has("overrides") || !(step["overrides"] is Array)
                    continue
                ovs := step["overrides"]
                idx := ovs.Length
                while (idx >= 1) {
                    ov := ovs[idx]
                    if (ov is Map && ov.Get("targetMappingId", "") = removedId)
                        ovs.RemoveAt(idx)
                    idx -= 1
                }
            }
        }
    }

    FindMappingById(mappingId) {
        if (mappingId = "")
            return ""
        for m in this.currentProfile["mappings"] {
            if (m.Get("id", "") = mappingId)
                return m
        }
        return ""
    }

    FindRotationSyncedMacros() {
        out := []
        for m in this.currentProfile["mappings"] {
            if (ConfigManager.IsRotationSyncedMacro(m))
                out.Push(m)
        }
        return out
    }

    FindRotationSyncedMacro() {
        arr := this.FindRotationSyncedMacros()
        return (arr.Length > 0) ? arr[1] : ""
    }

    static IsRotationSyncedMacro(mapping) {
        if !(mapping is Map) || !mapping.Has("action") || !(mapping["action"] is Map)
            return false
        act := mapping["action"]
        if !act.Get("syncRotation", 0)
            return false
        t := act.Get("type", "key")
        if (t = "macro")
            return (act.Get("triggerMode", "") = "step_cycle")
        return (t = "key" || t = "combo" || t = "mouse")
    }

    static IsSingleActionWidget(mapping) {
        return (ConfigManager.IsRotationSyncedMacro(mapping) && mapping["action"].Get("type", "key") != "macro")
    }

    /**
     * Retorna os itens (símbolos) que compõem um Widget:
     * - Macro step_cycle: lista de passos acionáveis (1..N)
     * - Ação única (key/combo/mouse): array de 1 elemento contendo a própria action
     */
    static GetWidgetItems(mapping) {
        if !(mapping is Map) || !mapping.Has("action") || !(mapping["action"] is Map)
            return []
        act := mapping["action"]
        if (act.Get("type", "key") = "macro")
            return ConfigManager.GetActionableSteps(act.Get("steps", []))
        return [act]
    }

    static NormalizeShape(shape, allowEmpty := false) {
        s := StrLower(Trim(String(shape)))
        for code in ConfigManager.SHAPE_CODES {
            if (code = s)
                return code
        }
        return allowEmpty ? "" : "circle"
    }

    static NormalizeCooldownDisplayMode(mode) {
        m := StrLower(Trim(String(mode)))
        for code in ConfigManager.COOLDOWN_DISPLAY_MODES {
            if (code = m)
                return code
        }
        return "always"
    }

    static CreateStandaloneWidgetMapping(name := "Novo Widget") {
        act := ConfigManager.CreateDefaultAction()
        act["triggerMode"] := "tap"
        act["syncRotation"] := 1
        return Map(
            "id", "",
            "name", name,
            "backend", "Widget",
            "deviceId", "WIDGET",
            "deviceName", "Widget (Tela / Teclado)",
            "inputId", "HUD_" A_TickCount "_" Random(100, 999),
            "inputLabel", "Somente Tela/Teclado",
            "enabled", 1,
            "widgetIcon", "",
            "widgetVisible", 0,
            "triggerKey", "",
            "triggerModifiers", [],
            "action", act
        )
    }

    static GetActionableSteps(steps) {
        out := []
        if !(steps is Array)
            return out
        for s in steps {
            if (s is Map && s.Get("kind", "tap") != "wait")
                out.Push(s)
        }
        return out
    }

    GetRotationSlots() {
        this._EnsureRotationConfig()
        return this.currentProfile["rotation"]["slots"]
    }

    SetRotationSlot(slotIndex, mappingId) {
        if (slotIndex < 1 || slotIndex > ConfigManager.ROTATION_SLOT_COUNT)
            return false
        slots := this.GetRotationSlots()
        slots[slotIndex] := String(mappingId)
        this.SaveProfile()
        return true
    }

    ClearRotationSlot(slotIndex) {
        return this.SetRotationSlot(slotIndex, "")
    }

    GetRotationWindowRect() {
        if !this.settings.Has("rotationWindow")
            return ""
        r := this.settings["rotationWindow"]
        if !(r is Map)
            return ""
        if (!r.Has("x") || !r.Has("y") || !r.Has("w") || !r.Has("h"))
            return ""
        return Map(
            "x", Integer(r["x"]),
            "y", Integer(r["y"]),
            "w", Integer(r["w"]),
            "h", Integer(r["h"])
        )
    }

    SetRotationWindowRect(x, y, w, h) {
        this.settings["rotationWindow"] := Map(
            "x", Integer(x),
            "y", Integer(y),
            "w", Integer(w),
            "h", Integer(h)
        )
        this.SaveSettings()
    }

    GetRotationWindowPos(mappingId) {
        if (mappingId = "")
            return ""
        this._EnsureRotationConfig()
        pWins := this.currentProfile["widgetPositions"]
        if (pWins is Map && pWins.Has(mappingId)) {
            p := pWins[mappingId]
            if (p is Map && p.Has("x") && p.Has("y"))
                return Map("x", Integer(p["x"]), "y", Integer(p["y"]))
        }
        if !this.settings.Has("rotationWindows")
            return ""
        wins := this.settings["rotationWindows"]
        if !(wins is Map) || !wins.Has(mappingId)
            return ""
        p := wins[mappingId]
        if !(p is Map) || !p.Has("x") || !p.Has("y")
            return ""
        return Map("x", Integer(p["x"]), "y", Integer(p["y"]))
    }

    SetRotationWindowPos(mappingId, x, y) {
        if (mappingId = "")
            return
        ix := Integer(x)
        iy := Integer(y)
        this._EnsureRotationConfig()
        this.currentProfile["widgetPositions"][mappingId] := Map("x", ix, "y", iy)
        this.SaveProfile()
        if !this.settings.Has("rotationWindows") || !(this.settings["rotationWindows"] is Map)
            this.settings["rotationWindows"] := Map()
        this.settings["rotationWindows"][mappingId] := Map("x", ix, "y", iy)
        this.SaveSettings()
    }

    RemoveRotationWindowPos(mappingId) {
        if (mappingId = "")
            return
        this._EnsureRotationConfig()
        pWins := this.currentProfile["widgetPositions"]
        if (pWins is Map && pWins.Has(mappingId)) {
            pWins.Delete(mappingId)
            this.SaveProfile()
        }
        if this.settings.Has("rotationWindows") {
            wins := this.settings["rotationWindows"]
            if (wins is Map && wins.Has(mappingId)) {
                wins.Delete(mappingId)
                this.SaveSettings()
            }
        }
    }

    ToPortableAssetPath(filePath) {
        p := Trim(String(filePath))
        if (p = "")
            return ""
        normBase := RTrim(StrReplace(this.baseDir, "/", "\"), "\")
        normPath := StrReplace(p, "/", "\")
        prefix := normBase "\assets\"
        if (StrLen(normPath) > StrLen(prefix) && StrLower(SubStr(normPath, 1, StrLen(prefix))) = StrLower(prefix))
            return "assets\" SubStr(normPath, StrLen(prefix) + 1)
        return p
    }

    ResolveAssetPath(filePath) {
        p := Trim(String(filePath))
        if (p = "")
            return ""
        normPath := StrReplace(p, "/", "\")
        if (StrLower(SubStr(normPath, 1, 7)) = "assets\") {
            normBase := RTrim(StrReplace(this.baseDir, "/", "\"), "\")
            return normBase "\" normPath
        }
        return p
    }

    static _EncodeFileBase64(filePath) {
        if (filePath = "" || !FileExist(filePath))
            return ""
        try {
            f := FileOpen(filePath, "r")
            if !f
                return ""
            sz := f.Length
            if (sz <= 0 || sz > 8388608) {
                f.Close()
                return ""
            }
            buf := Buffer(sz)
            f.RawRead(buf, sz)
            f.Close()

            ; CRYPT_STRING_BASE64 (0x1) | CRYPT_STRING_NOCRLF (0x40000000)
            flags := 0x40000001
            outChars := 0
            DllCall("crypt32\CryptBinaryToStringW", "Ptr", buf, "UInt", sz, "UInt", flags, "Ptr", 0, "UInt*", &outChars)
            if (outChars <= 0)
                return ""
            strBuf := Buffer(outChars * 2, 0)
            if !DllCall("crypt32\CryptBinaryToStringW", "Ptr", buf, "UInt", sz, "UInt", flags, "Ptr", strBuf, "UInt*", &outChars)
                return ""
            return StrGet(strBuf, "UTF-16")
        } catch {
            return ""
        }
    }

    static _DecodeBase64ToFile(b64Str, destPath) {
        s := Trim(String(b64Str))
        if (s = "" || destPath = "")
            return false
        try {
            outSize := 0
            if !DllCall("crypt32\CryptStringToBinaryW", "WStr", s, "UInt", 0, "UInt", 0x1, "Ptr", 0, "UInt*", &outSize, "Ptr", 0, "Ptr", 0)
                return false
            if (outSize <= 0 || outSize > 8388608)
                return false
            buf := Buffer(outSize)
            if !DllCall("crypt32\CryptStringToBinaryW", "WStr", s, "UInt", 0, "UInt", 0x1, "Ptr", buf, "UInt*", &outSize, "Ptr", 0, "Ptr", 0)
                return false
            SplitPath(destPath, , &parentDir)
            if (parentDir != "" && !DirExist(parentDir))
                DirCreate(parentDir)
            f := FileOpen(destPath, "w")
            if !f
                return false
            f.RawWrite(buf, outSize)
            f.Close()
            return true
        } catch {
            return false
        }
    }

    _TryEmbedAssetField(targetMap, fieldName, fallbackSubdir, embeddedMap) {
        if !(targetMap is Map) || !targetMap.Has(fieldName)
            return
        rawVal := Trim(String(targetMap[fieldName]))
        if (rawVal = "")
            return

        fullPath := this.ResolveAssetPath(rawVal)
        if !FileExist(fullPath)
            return

        portable := this.ToPortableAssetPath(fullPath)
        normPort := StrReplace(portable, "/", "\")
        if (StrLower(SubStr(normPort, 1, 7)) != "assets\") {
            ; Imagem estava fora de assets/: normaliza para assets\<fallbackSubdir>\<arquivo>
            SplitPath(fullPath, &fileName)
            if (fileName = "")
                return
            normPort := "assets\" fallbackSubdir "\" fileName
        }

        targetMap[fieldName] := normPort
        if (!embeddedMap.Has(normPort)) {
            b64 := ConfigManager._EncodeFileBase64(fullPath)
            if (b64 != "")
                embeddedMap[normPort] := b64
        }
    }

    _CollectEmbeddedAssets(holderMap) {
        embedded := Map()
        if !(holderMap is Map)
            return embedded
        if (holderMap.Has("mappings") && holderMap["mappings"] is Array) {
            for m in holderMap["mappings"] {
                if !(m is Map)
                    continue
                this._TryEmbedAssetField(m, "icon", "icons\widgets", embedded)
                this._TryEmbedAssetField(m, "widgetIcon", "icons\widgets", embedded)
                if (m.Has("action") && m["action"] is Map) {
                    act := m["action"]
                    this._TryEmbedAssetField(act, "circleImage", "buttons\custom", embedded)
                    if (act.Has("steps") && act["steps"] is Array) {
                        for st in act["steps"] {
                            if (st is Map)
                                this._TryEmbedAssetField(st, "circleImage", "buttons\custom", embedded)
                        }
                    }
                }
            }
        }
        if (holderMap.Has("widgetGroups") && holderMap["widgetGroups"] is Array) {
            for grp in holderMap["widgetGroups"] {
                if (grp is Map)
                    this._TryEmbedAssetField(grp, "icon", "icons\groups", embedded)
            }
        }
        return embedded
    }

    _RestoreEmbeddedAssets(embeddedMap) {
        if !(embeddedMap is Map)
            return 0
        normBase := RTrim(StrReplace(this.baseDir, "/", "\"), "\")
        restored := 0
        for relKey, b64 in embeddedMap {
            rel := LTrim(StrReplace(Trim(String(relKey)), "/", "\"), "\")
            if (StrLower(SubStr(rel, 1, 7)) != "assets\")
                continue
            ; Bloqueia qualquer tentativa de path traversal
            if (InStr(rel, "..") || InStr(rel, ":"))
                continue
            destPath := normBase "\" rel
            if (ConfigManager._DecodeBase64ToFile(b64, destPath))
                restored += 1
        }
        return restored
    }

    _TransformProfileAssetPaths(profileMap, toPortable := true) {
        if !(profileMap is Map)
            return false
        changed := false
        if (profileMap.Has("mappings") && profileMap["mappings"] is Array) {
            for m in profileMap["mappings"] {
                if !(m is Map)
                    continue
                if (m.Has("icon") && Trim(String(m["icon"])) != "") {
                    oldV := String(m["icon"])
                    newV := toPortable ? this.ToPortableAssetPath(oldV) : this.ResolveAssetPath(oldV)
                    if (newV != oldV) {
                        m["icon"] := newV
                        changed := true
                    }
                }
                if (m.Has("widgetIcon") && Trim(String(m["widgetIcon"])) != "") {
                    oldV := String(m["widgetIcon"])
                    newV := toPortable ? this.ToPortableAssetPath(oldV) : this.ResolveAssetPath(oldV)
                    if (newV != oldV) {
                        m["widgetIcon"] := newV
                        changed := true
                    }
                }
                if (m.Has("action") && m["action"] is Map) {
                    act := m["action"]
                    if (act.Has("circleImage") && Trim(String(act["circleImage"])) != "") {
                        oldV := String(act["circleImage"])
                        newV := toPortable ? this.ToPortableAssetPath(oldV) : this.ResolveAssetPath(oldV)
                        if (newV != oldV) {
                            act["circleImage"] := newV
                            changed := true
                        }
                    }
                    if (act.Has("steps") && act["steps"] is Array) {
                        for st in act["steps"] {
                            if (st is Map && st.Has("circleImage") && Trim(String(st["circleImage"])) != "") {
                                oldV := String(st["circleImage"])
                                newV := toPortable ? this.ToPortableAssetPath(oldV) : this.ResolveAssetPath(oldV)
                                if (newV != oldV) {
                                    st["circleImage"] := newV
                                    changed := true
                                }
                            }
                        }
                    }
                }
            }
        }
        if (profileMap.Has("widgetGroups") && profileMap["widgetGroups"] is Array) {
            for grp in profileMap["widgetGroups"] {
                if (grp is Map && grp.Has("icon") && Trim(String(grp["icon"])) != "") {
                    oldV := String(grp["icon"])
                    newV := toPortable ? this.ToPortableAssetPath(oldV) : this.ResolveAssetPath(oldV)
                    if (newV != oldV) {
                        grp["icon"] := newV
                        changed := true
                    }
                }
            }
        }
        return changed
    }

    _MigrateLegacyPositionsToProfile() {
        this._EnsureRotationConfig()
        if !this.settings.Has("rotationWindows") || !(this.settings["rotationWindows"] is Map)
            return false
        legacy := this.settings["rotationWindows"]
        pWins := this.currentProfile["widgetPositions"]
        migrated := false
        if (this.currentProfile.Has("mappings") && this.currentProfile["mappings"] is Array) {
            for m in this.currentProfile["mappings"] {
                if !(m is Map)
                    continue
                mid := m.Get("id", "")
                if (mid != "" && !pWins.Has(mid) && legacy.Has(mid)) {
                    p := legacy[mid]
                    if (p is Map && p.Has("x") && p.Has("y")) {
                        pWins[mid] := Map("x", Integer(p["x"]), "y", Integer(p["y"]))
                        migrated := true
                    }
                }
            }
        }
        return migrated
    }

    ExportProfile(destPath) {
        path := Trim(String(destPath))
        if (path = "")
            return Map("ok", false, "error", "Caminho de destino não informado.")
        this._EnsureRotationConfig()
        this._MigrateLegacyPositionsToProfile()

        exportData := ConfigManager.DeepClone(this.currentProfile)
        exportData["name"] := this.currentProfileName
        exportData["_exportFormat"] := "joystickpxg-profile-v1"
        exportData["_exportedAt"] := FormatTime(, "yyyy-MM-dd HH:mm:ss")
        this._TransformProfileAssetPaths(exportData, true)
        embeddedAssets := this._CollectEmbeddedAssets(exportData)
        assetCount := 0
        for _, _ in embeddedAssets
            assetCount += 1
        if (assetCount > 0)
            exportData["embeddedAssets"] := embeddedAssets

        try {
            SplitPath(path, , &parentDir)
            if (parentDir != "" && !DirExist(parentDir))
                DirCreate(parentDir)
            this._WriteUtf8(path, Json.Stringify(exportData, 2))
        } catch as err {
            return Map("ok", false, "error", "Erro ao gravar arquivo: " err.Message)
        }

        posCount := 0
        if (exportData.Has("widgetPositions") && exportData["widgetPositions"] is Map) {
            for _, _ in exportData["widgetPositions"]
                posCount += 1
        }
        return Map(
            "ok", true,
            "error", "",
            "path", path,
            "profileName", this.currentProfileName,
            "widgets", (exportData.Has("mappings") && exportData["mappings"] is Array) ? exportData["mappings"].Length : 0,
            "groups", (exportData.Has("widgetGroups") && exportData["widgetGroups"] is Array) ? exportData["widgetGroups"].Length : 0,
            "positions", posCount,
            "assets", assetCount
        )
    }

    /**
     * Exporta um único Grupo (Pasta) de Widgets como um pacote portátil autocontido (.json),
     * incluindo todos os widgets do grupo, estilos, macros, overrides, configurações da Roda OPie,
     * posições exatas na tela (inclusive o botão da pasta) e caminhos portáteis de assets/.
     */
    ExportWidgetGroup(groupId, destPath) {
        path := Trim(String(destPath))
        if (path = "")
            return Map("ok", false, "error", "Caminho de destino não informado.")
        grp := this.GetWidgetGroup(groupId)
        if !(grp is Map)
            return Map("ok", false, "error", "Grupo de widgets não encontrado.")

        this._EnsureRotationConfig()
        this._MigrateLegacyPositionsToProfile()

        grpClone := ConfigManager.DeepClone(grp)
        widgetsOut := []
        posOut := Map()
        pWins := this.currentProfile["widgetPositions"]

        wids := (grpClone.Has("widgetIds") && grpClone["widgetIds"] is Array) ? grpClone["widgetIds"] : []
        for wid in wids {
            m := this.FindMappingById(wid)
            if !(m is Map)
                continue
            widgetsOut.Push(ConfigManager.DeepClone(m))
            if (pWins.Has(wid) && pWins[wid] is Map)
                posOut[wid] := ConfigManager.DeepClone(pWins[wid])
        }

        anchorKey := "grp_anchor_" groupId
        if (pWins.Has(anchorKey) && pWins[anchorKey] is Map)
            posOut[anchorKey] := ConfigManager.DeepClone(pWins[anchorKey])

        ; Converte caminhos de assets/ para formato relativo portátil e embute os arquivos de imagem
        tempHolder := Map("mappings", widgetsOut, "widgetGroups", [grpClone])
        this._TransformProfileAssetPaths(tempHolder, true)
        embeddedAssets := this._CollectEmbeddedAssets(tempHolder)
        assetCount := 0
        for _, _ in embeddedAssets
            assetCount += 1

        pkgName := Trim(String(grpClone.Get("name", "Pacote")))
        pkg := Map(
            "_exportFormat", "joystickpxg-widget-package-v1",
            "_exportedAt", FormatTime(, "yyyy-MM-dd HH:mm:ss"),
            "packageName", pkgName,
            "group", grpClone,
            "widgets", widgetsOut,
            "widgetPositions", posOut,
            "embeddedAssets", embeddedAssets
        )

        try {
            SplitPath(path, , &parentDir)
            if (parentDir != "" && !DirExist(parentDir))
                DirCreate(parentDir)
            this._WriteUtf8(path, Json.Stringify(pkg, 2))
        } catch as err {
            return Map("ok", false, "error", "Erro ao gravar pacote: " err.Message)
        }

        posCount := 0
        for _, _ in posOut
            posCount += 1

        return Map(
            "ok", true,
            "error", "",
            "path", path,
            "packageName", pkgName,
            "widgets", widgetsOut.Length,
            "positions", posCount,
            "assets", assetCount
        )
    }

    ReadExportedWidgetPackageName(srcPath) {
        if !FileExist(srcPath)
            return ""
        try {
            parsed := Json.Parse(FileRead(srcPath, "UTF-8"))
            if (parsed is Map) {
                if (parsed.Has("packageName") && Trim(String(parsed["packageName"])) != "")
                    return Trim(String(parsed["packageName"]))
                if (parsed.Has("group") && parsed["group"] is Map && parsed["group"].Has("name"))
                    return Trim(String(parsed["group"]["name"]))
            }
        }
        SplitPath(srcPath, , , , &baseName)
        return RegExReplace(baseName, "i)[_-]?(pacote|package|pack)$", "")
    }

    /**
     * Importa um pacote de widgets (.json) para dentro do perfil atual sem apagar grupos ou
     * widgets existentes. Gera novos IDs únicos para evitar colisões e remapeia posições na tela,
     * botão âncora OPie e trocas de botão (overrides) internas ao pacote.
     */
    ImportWidgetGroup(srcPath, customGroupName := "") {
        path := Trim(String(srcPath))
        if (path = "" || !FileExist(path))
            return Map("ok", false, "error", "Arquivo de pacote não encontrado.")

        try {
            parsed := Json.Parse(FileRead(path, "UTF-8"))
        } catch as err {
            return Map("ok", false, "error", "Arquivo JSON inválido: " err.Message)
        }

        if !(parsed is Map) || !parsed.Has("group") || !(parsed["group"] is Map) || !parsed.Has("widgets") || !(parsed["widgets"] is Array)
            return Map("ok", false, "error", "Este arquivo não é um pacote de widgets válido do JoystickPxg.")

        this._EnsureRotationConfig()

        grpSrc := ConfigManager.DeepClone(parsed["group"])
        widgetsSrc := ConfigManager.DeepClone(parsed["widgets"])
        posSrc := (parsed.Has("widgetPositions") && parsed["widgetPositions"] is Map) ? parsed["widgetPositions"] : Map()

        ; Restaura arquivos reais de imagem (assets/) embutidos no pacote
        assetsRestored := 0
        if (parsed.Has("embeddedAssets") && parsed["embeddedAssets"] is Map)
            assetsRestored := this._RestoreEmbeddedAssets(parsed["embeddedAssets"])

        ; Resolve caminhos portáteis de assets/ para esta instalação
        tempHolder := Map("mappings", widgetsSrc, "widgetGroups", [grpSrc])
        this._TransformProfileAssetPaths(tempHolder, false)

        oldGid := grpSrc.Get("id", "")
        newGid := "grp_" A_TickCount "_" Random(10000, 99999)
        while (this.GetWidgetGroup(newGid) is Map)
            newGid := "grp_" A_TickCount "_" Random(10000, 99999)

        finalName := Trim(String(customGroupName))
        if (finalName = "")
            finalName := Trim(String(parsed.Get("packageName", grpSrc.Get("name", "Pacote Importado"))))
        if (finalName = "")
            finalName := "Pacote Importado"

        ; Mapeia IDs antigos -> novos IDs únicos
        idMap := Map()
        newWidgetIds := []
        for idx, m in widgetsSrc {
            if !(m is Map)
                continue
            oldWid := m.Get("id", "")
            newWid := "m_" A_TickCount "_" Random(10000, 99999) "_" idx
            while (this.FindMappingById(newWid) is Map)
                newWid := "m_" A_TickCount "_" Random(10000, 99999) "_" idx
            if (oldWid != "")
                idMap[oldWid] := newWid
            m["id"] := newWid
            newWidgetIds.Push(newWid)
        }

        ; Remapeia referências internas de overrides entre widgets do próprio pacote
        for m in widgetsSrc {
            if !(m is Map) || !m.Has("action") || !(m["action"] is Map)
                continue
            steps := m["action"].Get("steps", [])
            if !(steps is Array)
                continue
            for st in steps {
                if !(st is Map) || !st.Has("overrides") || !(st["overrides"] is Array)
                    continue
                for ov in st["overrides"] {
                    if (ov is Map && ov.Has("targetMappingId")) {
                        oldTid := ov["targetMappingId"]
                        if (idMap.Has(oldTid))
                            ov["targetMappingId"] := idMap[oldTid]
                    }
                }
            }
        }

        ; Restaura posições na tela dos widgets importados e do botão da pasta (OPie)
        pWins := this.currentProfile["widgetPositions"]
        posCount := 0
        for oldWid, newWid in idMap {
            if (posSrc.Has(oldWid) && posSrc[oldWid] is Map && posSrc[oldWid].Has("x") && posSrc[oldWid].Has("y")) {
                pWins[newWid] := Map("x", Integer(posSrc[oldWid]["x"]), "y", Integer(posSrc[oldWid]["y"]))
                posCount += 1
            }
        }
        oldAnchorKey := "grp_anchor_" oldGid
        if (oldGid != "" && posSrc.Has(oldAnchorKey) && posSrc[oldAnchorKey] is Map && posSrc[oldAnchorKey].Has("x") && posSrc[oldAnchorKey].Has("y")) {
            pWins["grp_anchor_" newGid] := Map("x", Integer(posSrc[oldAnchorKey]["x"]), "y", Integer(posSrc[oldAnchorKey]["y"]))
            posCount += 1
        }

        ; Monta novo grupo preservando todas as configurações (escala, hotkeys, dragTogether, ícone, Roda OPie)
        grpSrc["id"] := newGid
        grpSrc["name"] := finalName
        grpSrc["expanded"] := 1
        grpSrc["widgetIds"] := newWidgetIds

        for m in widgetsSrc {
            if (m is Map)
                this.currentProfile["mappings"].Push(m)
        }
        this.currentProfile["widgetGroups"].Push(grpSrc)
        this._EnsureRotationConfig()
        this.SaveProfile()

        return Map(
            "ok", true,
            "error", "",
            "groupId", newGid,
            "groupName", finalName,
            "widgets", newWidgetIds.Length,
            "positions", posCount,
            "assets", assetsRestored
        )
    }

    ReadExportedProfileName(srcPath) {
        if !FileExist(srcPath)
            return ""
        try {
            parsed := Json.Parse(FileRead(srcPath, "UTF-8"))
            if (parsed is Map && parsed.Has("name")) {
                clean := ConfigManager.SanitizeName(parsed["name"])
                if (clean != "")
                    return clean
            }
        }
        SplitPath(srcPath, , , , &nameNoExt)
        return ConfigManager.SanitizeName(nameNoExt)
    }

    ImportProfile(srcPath, targetName := "", overwrite := true) {
        if !FileExist(srcPath)
            return Map("ok", false, "error", "Arquivo de perfil não encontrado.", "exists", false)
        try {
            parsed := Json.Parse(FileRead(srcPath, "UTF-8"))
        } catch as err {
            return Map("ok", false, "error", "JSON inválido: " err.Message, "exists", false)
        }
        if !(parsed is Map) || !parsed.Has("mappings") || !(parsed["mappings"] is Array)
            return Map("ok", false, "error", "Arquivo não é um perfil válido do JoystickPxg (campo 'mappings' ausente).", "exists", false)

        cleanName := ConfigManager.SanitizeName(targetName)
        if (cleanName = "")
            cleanName := this.ReadExportedProfileName(srcPath)
        if (cleanName = "")
            cleanName := "importado"

        destFile := this.profilesDir "\" cleanName ".json"
        if (!overwrite && FileExist(destFile))
            return Map("ok", false, "error", "Já existe um perfil chamado '" cleanName "'.", "exists", true, "profileName", cleanName)

        imported := ConfigManager.DeepClone(parsed)
        assetsRestored := 0
        if imported.Has("embeddedAssets") {
            if (imported["embeddedAssets"] is Map)
                assetsRestored := this._RestoreEmbeddedAssets(imported["embeddedAssets"])
            imported.Delete("embeddedAssets")
        }
        if imported.Has("_exportFormat")
            imported.Delete("_exportFormat")
        if imported.Has("_exportedAt")
            imported.Delete("_exportedAt")
        imported["name"] := cleanName
        if !imported.Has("targetWindow")
            imported["targetWindow"] := ""
        if !imported.Has("widgetPositions") || !(imported["widgetPositions"] is Map)
            imported["widgetPositions"] := Map()

        this._TransformProfileAssetPaths(imported, false)

        ; Sincroniza posições importadas também em settings["rotationWindows"] para compatibilidade total
        if !this.settings.Has("rotationWindows") || !(this.settings["rotationWindows"] is Map)
            this.settings["rotationWindows"] := Map()
        posCount := 0
        for mid, pos in imported["widgetPositions"] {
            if (pos is Map && pos.Has("x") && pos.Has("y")) {
                this.settings["rotationWindows"][mid] := Map("x", Integer(pos["x"]), "y", Integer(pos["y"]))
                posCount += 1
            }
        }

        try {
            this._WriteUtf8(destFile, Json.Stringify(imported, 2))
        } catch as err {
            return Map("ok", false, "error", "Erro ao salvar perfil importado: " err.Message, "exists", false)
        }

        this.LoadProfile(cleanName)
        return Map(
            "ok", true,
            "error", "",
            "exists", false,
            "profileName", cleanName,
            "widgets", this.GetMappings().Length,
            "groups", this.ListWidgetGroups().Length,
            "positions", posCount,
            "assets", assetsRestored
        )
    }

    IsRotationLocked() {
        return !!this.settings.Get("rotationLocked", 0)
    }

    SetRotationLocked(locked) {
        this.settings["rotationLocked"] := locked ? 1 : 0
        this.SaveSettings()
    }

    GetGridSize() {
        return Max(5, Min(100, Integer(this.settings.Get("gridSize", 20))))
    }

    GetMainWindowOpacity() {
        return Max(65, Min(100, Integer(this.settings.Get("mainWindowOpacity", 88))))
    }

    SetMainWindowOpacity(pct) {
        this.settings["mainWindowOpacity"] := Max(65, Min(100, Integer(pct)))
        this.SaveSettings()
        return this.settings["mainWindowOpacity"]
    }

    GetUiTheme() {
        t := StrLower(Trim(String(this.settings.Get("uiTheme", "dark"))))
        return (t = "light") ? "light" : "dark"
    }

    SetUiTheme(theme) {
        t := (StrLower(Trim(String(theme))) = "light") ? "light" : "dark"
        this.settings["uiTheme"] := t
        this.SaveSettings()
        return t
    }

    ListRotationLayouts() {
        this._EnsureRotationConfig()
        names := []
        for k, _ in this.currentProfile["rotationLayouts"]
            names.Push(k)
        return names
    }

    GetRotationLayout(name) {
        this._EnsureRotationConfig()
        clean := Trim(String(name))
        if (clean = "" || !this.currentProfile["rotationLayouts"].Has(clean))
            return ""
        return this.currentProfile["rotationLayouts"][clean]
    }

    SaveRotationLayout(name, layoutData) {
        this._EnsureRotationConfig()
        clean := Trim(String(name))
        if (clean = "" || !(layoutData is Map))
            return false
        this.currentProfile["rotationLayouts"][clean] := ConfigManager.DeepClone(layoutData)
        this.currentProfile["activeRotationLayout"] := clean
        this.SaveProfile()
        return true
    }

    DeleteRotationLayout(name) {
        this._EnsureRotationConfig()
        clean := Trim(String(name))
        if (clean = "" || !this.currentProfile["rotationLayouts"].Has(clean))
            return false
        this.currentProfile["rotationLayouts"].Delete(clean)
        if (this.currentProfile.Get("activeRotationLayout", "") = clean)
            this.currentProfile["activeRotationLayout"] := ""
        this.SaveProfile()
        return true
    }

    GetActiveRotationLayoutName() {
        this._EnsureRotationConfig()
        return this.currentProfile.Get("activeRotationLayout", "")
    }

    SetActiveRotationLayoutName(name) {
        this._EnsureRotationConfig()
        this.currentProfile["activeRotationLayout"] := Trim(String(name))
        this.SaveProfile()
    }

    _RemoveLayoutReferences(removedId) {
        this._EnsureRotationConfig()
        for _, lay in this.currentProfile["rotationLayouts"] {
            if (lay is Map && lay.Has("windows") && lay["windows"] is Map && lay["windows"].Has(removedId))
                lay["windows"].Delete(removedId)
        }
    }

    ListWidgetPacks() {
        this._EnsureRotationConfig()
        names := []
        for k, _ in this.currentProfile["widgetPacks"]
            names.Push(k)
        return names
    }

    GetWidgetPack(name) {
        this._EnsureRotationConfig()
        clean := Trim(String(name))
        if (clean = "" || !this.currentProfile["widgetPacks"].Has(clean))
            return ""
        return this.currentProfile["widgetPacks"][clean]
    }

    SaveWidgetPack(name, widgetIds) {
        this._EnsureRotationConfig()
        clean := Trim(String(name))
        if (clean = "" || !(widgetIds is Array))
            return false
        dedup := []
        seen := Map()
        for id in widgetIds {
            sid := Trim(String(id))
            if (sid != "" && !seen.Has(sid)) {
                seen[sid] := true
                dedup.Push(sid)
            }
        }
        this.currentProfile["widgetPacks"][clean] := dedup
        this.SaveProfile()
        return true
    }

    RenameWidgetPack(oldName, newName) {
        this._EnsureRotationConfig()
        oldClean := Trim(String(oldName))
        newClean := Trim(String(newName))
        if (oldClean = "" || newClean = "" || oldClean = newClean)
            return false
        packs := this.currentProfile["widgetPacks"]
        if (!packs.Has(oldClean) || packs.Has(newClean))
            return false
        packs[newClean] := packs[oldClean]
        packs.Delete(oldClean)
        if (this.currentProfile.Get("activeWidgetPack", "") = oldClean)
            this.currentProfile["activeWidgetPack"] := newClean
        this.SaveProfile()
        return true
    }

    DeleteWidgetPack(name) {
        this._EnsureRotationConfig()
        clean := Trim(String(name))
        if (clean = "" || !this.currentProfile["widgetPacks"].Has(clean))
            return false
        this.currentProfile["widgetPacks"].Delete(clean)
        if (this.currentProfile.Get("activeWidgetPack", "") = clean)
            this.currentProfile["activeWidgetPack"] := ""
        this.SaveProfile()
        return true
    }

    GetActiveWidgetPackName() {
        this._EnsureRotationConfig()
        return this.currentProfile.Get("activeWidgetPack", "")
    }

    SetActiveWidgetPackName(name) {
        this._EnsureRotationConfig()
        this.currentProfile["activeWidgetPack"] := Trim(String(name))
        this.SaveProfile()
    }

    _RemoveWidgetPackReferences(removedId) {
        this._EnsureRotationConfig()
        for _, ids in this.currentProfile["widgetPacks"] {
            if !(ids is Array)
                continue
            idx := ids.Length
            while (idx >= 1) {
                if (ids[idx] = removedId)
                    ids.RemoveAt(idx)
                idx -= 1
            }
        }
    }

    ; =========================================================================
    ; GRUPOS HIERÁRQUICOS DE WIDGETS (ESTILO WEAKAURAS)
    ; =========================================================================
    ListWidgetGroups() {
        this._EnsureRotationConfig()
        return this.currentProfile["widgetGroups"]
    }

    GetWidgetGroup(groupId) {
        this._EnsureRotationConfig()
        gid := Trim(String(groupId))
        if (gid = "")
            return ""
        for grp in this.currentProfile["widgetGroups"] {
            if (grp is Map && grp.Get("id", "") = gid)
                return grp
        }
        return ""
    }

    FindWidgetGroupId(mappingId) {
        this._EnsureRotationConfig()
        mid := Trim(String(mappingId))
        if (mid = "")
            return ""
        for grp in this.currentProfile["widgetGroups"] {
            if !(grp is Map) || !grp.Has("widgetIds") || !(grp["widgetIds"] is Array)
                continue
            for id in grp["widgetIds"] {
                if (id = mid)
                    return grp.Get("id", "")
            }
        }
        return ""
    }

    CreateWidgetGroup(name) {
        this._EnsureRotationConfig()
        clean := Trim(String(name))
        if (clean = "")
            clean := "Grupo " (this.currentProfile["widgetGroups"].Length + 1)
        grp := Map(
            "id", "grp_" A_TickCount "_" Random(1000, 9999),
            "name", clean,
            "expanded", 1,
            "visible", 0,
            "hotkeysEnabled", 1,
            "scale", 100,
            "dragTogether", 1,
            "icon", "",
            "widgetIds", []
        )
        this.currentProfile["widgetGroups"].Push(grp)
        this.SaveProfile()
        return grp
    }

    RenameWidgetGroup(groupId, newName) {
        clean := Trim(String(newName))
        if (clean = "")
            return false
        grp := this.GetWidgetGroup(groupId)
        if !(grp is Map)
            return false
        grp["name"] := clean
        this.SaveProfile()
        return true
    }

    DeleteWidgetGroup(groupId) {
        this._EnsureRotationConfig()
        gid := Trim(String(groupId))
        groups := this.currentProfile["widgetGroups"]
        for idx, grp in groups {
            if (grp is Map && grp.Get("id", "") = gid) {
                groups.RemoveAt(idx)
                this.SaveProfile()
                return true
            }
        }
        return false
    }

    MoveWidgetToGroup(mappingId, targetGroupId := "") {
        this._EnsureRotationConfig()
        mid := Trim(String(mappingId))
        if (mid = "" || !(this.FindMappingById(mid) is Map))
            return false

        tgid := Trim(String(targetGroupId))
        targetGrp := ""
        if (tgid != "") {
            targetGrp := this.GetWidgetGroup(tgid)
            if !(targetGrp is Map)
                return false
        }

        ; Remove de qualquer grupo atual (pertencimento exclusivo)
        this._RemoveWidgetGroupReferences(mid)

        if (targetGrp is Map) {
            targetGrp["widgetIds"].Push(mid)
            targetGrp["expanded"] := 1
        }
        this.SaveProfile()
        return true
    }

    SetGroupScale(groupId, scalePct) {
        grp := this.GetWidgetGroup(groupId)
        if !(grp is Map)
            return false
        grp["scale"] := Max(40, Min(200, Integer(scalePct)))
        this.SaveProfile()
        return true
    }

    SetGroupExpanded(groupId, expanded) {
        grp := this.GetWidgetGroup(groupId)
        if !(grp is Map)
            return false
        grp["expanded"] := expanded ? 1 : 0
        this.SaveProfile()
        return true
    }

    SetGroupVisible(groupId, visible) {
        grp := this.GetWidgetGroup(groupId)
        if !(grp is Map)
            return false
        grp["visible"] := visible ? 1 : 0
        this.SaveProfile()
        return true
    }

    SetGroupHotkeysEnabled(groupId, enabled) {
        grp := this.GetWidgetGroup(groupId)
        if !(grp is Map)
            return false
        grp["hotkeysEnabled"] := enabled ? 1 : 0
        this.SaveProfile()
        return true
    }

    IsGroupHotkeysEnabled(groupId) {
        grp := this.GetWidgetGroup(groupId)
        if !(grp is Map)
            return true
        return !!grp.Get("hotkeysEnabled", 1)
    }

    IsMappingHotkeysEnabled(mappingId) {
        m := this.FindMappingById(mappingId)
        if !(m is Map) || !m.Get("enabled", 1)
            return false
        gid := this.FindWidgetGroupId(mappingId)
        if (gid != "" && !this.IsGroupHotkeysEnabled(gid))
            return false
        return true
    }

    SetGroupDragTogether(groupId, enabled) {
        grp := this.GetWidgetGroup(groupId)
        if !(grp is Map)
            return false
        grp["dragTogether"] := enabled ? 1 : 0
        this.SaveProfile()
        return true
    }

    SetGroupIcon(groupId, iconPath) {
        grp := this.GetWidgetGroup(groupId)
        if !(grp is Map)
            return false
        grp["icon"] := Trim(String(iconPath))
        this.SaveProfile()
        return true
    }

    static NormalizeRadialMode(mode) {
        m := StrLower(Trim(String(mode)))
        return (m = "toggle_click") ? "toggle_click" : "hold_release"
    }

    static NormalizeHexColor(hexVal, fallback := "38BDF8") {
        c := RegExReplace(Trim(String(hexVal)), "^#", "")
        if RegExMatch(c, "i)^[0-9a-f]{6}$")
            return StrUpper(c)
        return fallback
    }

    GetGroupRadialConfig(groupId) {
        grp := this.GetWidgetGroup(groupId)
        if !(grp is Map)
            return Map(
                "radialEnabled", 0,
                "radialTriggerKey", "",
                "radialTriggerModifiers", [],
                "radialTriggerMode", "hold_release",
                "radialRadius", 115,
                "radialItemSize", 52,
                "radialAnchorSize", 52,
                "radialColor", "38BDF8"
            )
        mods := (grp.Has("radialTriggerModifiers") && grp["radialTriggerModifiers"] is Array) ? grp["radialTriggerModifiers"] : []
        return Map(
            "radialEnabled", grp.Get("radialEnabled", 0) ? 1 : 0,
            "radialTriggerKey", Trim(String(grp.Get("radialTriggerKey", ""))),
            "radialTriggerModifiers", mods,
            "radialTriggerMode", ConfigManager.NormalizeRadialMode(grp.Get("radialTriggerMode", "hold_release")),
            "radialRadius", Max(65, Min(240, Integer(grp.Get("radialRadius", 115)))),
            "radialItemSize", Max(32, Min(96, Integer(grp.Get("radialItemSize", 52)))),
            "radialAnchorSize", Max(32, Min(100, Integer(grp.Get("radialAnchorSize", 52)))),
            "radialColor", ConfigManager.NormalizeHexColor(grp.Get("radialColor", "38BDF8"), "38BDF8")
        )
    }

    SetGroupRadialConfig(groupId, cfgMap) {
        grp := this.GetWidgetGroup(groupId)
        if !(grp is Map) || !(cfgMap is Map)
            return false
        if (cfgMap.Has("radialEnabled"))
            grp["radialEnabled"] := cfgMap["radialEnabled"] ? 1 : 0
        if (cfgMap.Has("radialTriggerMode"))
            grp["radialTriggerMode"] := ConfigManager.NormalizeRadialMode(cfgMap["radialTriggerMode"])
        if (cfgMap.Has("radialRadius"))
            grp["radialRadius"] := Max(65, Min(240, Integer(cfgMap["radialRadius"])))
        if (cfgMap.Has("radialItemSize"))
            grp["radialItemSize"] := Max(32, Min(96, Integer(cfgMap["radialItemSize"])))
        if (cfgMap.Has("radialAnchorSize"))
            grp["radialAnchorSize"] := Max(32, Min(100, Integer(cfgMap["radialAnchorSize"])))
        if (cfgMap.Has("radialColor"))
            grp["radialColor"] := ConfigManager.NormalizeHexColor(cfgMap["radialColor"], "38BDF8")
        this.SaveProfile()
        return true
    }

    SetGroupRadialTrigger(groupId, keyName, modifiers := "") {
        grp := this.GetWidgetGroup(groupId)
        if !(grp is Map)
            return false
        cleanKey := Trim(String(keyName))
        mods := []
        if (modifiers is Array) {
            for mod in modifiers {
                cm := Trim(String(mod))
                if (cm != "")
                    mods.Push(cm)
            }
        }
        grp["radialTriggerKey"] := cleanKey
        grp["radialTriggerModifiers"] := (cleanKey != "") ? mods : []
        this.SaveProfile()
        return true
    }

    ClearGroupRadialTrigger(groupId) {
        return this.SetGroupRadialTrigger(groupId, "", [])
    }

    static FormatGroupRadialTrigger(grp) {
        if !(grp is Map)
            return ""
        k := Trim(String(grp.Get("radialTriggerKey", "")))
        if (k = "")
            return ""
        mods := grp.Get("radialTriggerModifiers", [])
        out := ""
        if (mods is Array) {
            for mod in mods {
                cm := Trim(String(mod))
                if (cm != "")
                    out .= cm "+"
            }
        }
        return out k
    }

    SetWidgetVisible(mappingId, visible) {
        m := this.FindMappingById(mappingId)
        if !(m is Map)
            return false
        m["widgetVisible"] := visible ? 1 : 0
        this.SaveProfile()
        return true
    }

    SetWidgetIcon(mappingId, iconPath) {
        m := this.FindMappingById(mappingId)
        if !(m is Map)
            return false
        m["widgetIcon"] := Trim(String(iconPath))
        this.SaveProfile()
        return true
    }

    SetWidgetKeyboardTrigger(mappingId, keyName, modifiers := "") {
        m := this.FindMappingById(mappingId)
        if !(m is Map)
            return false
        cleanKey := Trim(String(keyName))
        mods := []
        if (modifiers is Array) {
            for mod in modifiers {
                cm := Trim(String(mod))
                if (cm != "")
                    mods.Push(cm)
            }
        }
        m["triggerKey"] := cleanKey
        m["triggerModifiers"] := (cleanKey != "") ? mods : []
        this.SaveProfile()
        return true
    }

    ClearWidgetKeyboardTrigger(mappingId) {
        return this.SetWidgetKeyboardTrigger(mappingId, "", [])
    }

    static FormatKeyboardTrigger(mapping) {
        if !(mapping is Map)
            return ""
        k := Trim(String(mapping.Get("triggerKey", "")))
        if (k = "")
            return ""
        mods := mapping.Get("triggerModifiers", [])
        s := ""
        if (mods is Array) {
            for mod in mods
                s .= mod "+"
        }
        return s k
    }

    _RemoveWidgetGroupReferences(removedId) {
        this._EnsureRotationConfig()
        for grp in this.currentProfile["widgetGroups"] {
            if !(grp is Map) || !grp.Has("widgetIds") || !(grp["widgetIds"] is Array)
                continue
            ids := grp["widgetIds"]
            idx := ids.Length
            while (idx >= 1) {
                if (ids[idx] = removedId)
                    ids.RemoveAt(idx)
                idx -= 1
            }
        }
    }

    _EnsureRotationConfig() {
        if !this.currentProfile.Has("rotation") || !(this.currentProfile["rotation"] is Map)
            this.currentProfile["rotation"] := Map()
        rot := this.currentProfile["rotation"]
        if !rot.Has("slots") || !(rot["slots"] is Array)
            rot["slots"] := []
        slots := rot["slots"]
        while (slots.Length < ConfigManager.ROTATION_SLOT_COUNT)
            slots.Push("")
        while (slots.Length > ConfigManager.ROTATION_SLOT_COUNT)
            slots.Pop()
        if !this.currentProfile.Has("rotationLayouts") || !(this.currentProfile["rotationLayouts"] is Map)
            this.currentProfile["rotationLayouts"] := Map()
        if !this.currentProfile.Has("widgetPositions") || !(this.currentProfile["widgetPositions"] is Map)
            this.currentProfile["widgetPositions"] := Map()
        if !this.currentProfile.Has("activeRotationLayout")
            this.currentProfile["activeRotationLayout"] := ""
        if !this.currentProfile.Has("widgetPacks") || !(this.currentProfile["widgetPacks"] is Map)
            this.currentProfile["widgetPacks"] := Map()
        if !this.currentProfile.Has("activeWidgetPack")
            this.currentProfile["activeWidgetPack"] := ""
        if !this.currentProfile.Has("widgetGroups") || !(this.currentProfile["widgetGroups"] is Array) {
            this.currentProfile["widgetGroups"] := []
            ; Migração única de widgetPacks legados para widgetGroups (respeitando pertencimento exclusivo)
            assigned := Map()
            for packName, ids in this.currentProfile["widgetPacks"] {
                if !(ids is Array)
                    continue
                migratedIds := []
                for wid in ids {
                    sid := Trim(String(wid))
                    if (sid != "" && !assigned.Has(sid)) {
                        assigned[sid] := true
                        migratedIds.Push(sid)
                    }
                }
                this.currentProfile["widgetGroups"].Push(Map(
                    "id", "grp_" A_TickCount "_" Random(1000, 9999) "_" this.currentProfile["widgetGroups"].Length,
                    "name", String(packName),
                    "expanded", 1,
                    "visible", 0,
                    "hotkeysEnabled", 1,
                    "scale", 100,
                    "dragTogether", 1,
                    "icon", "",
                    "widgetIds", migratedIds
                ))
            }
        } else {
            for grp in this.currentProfile["widgetGroups"] {
                if !(grp is Map)
                    continue
                if !grp.Has("id") || grp["id"] = ""
                    grp["id"] := "grp_" A_TickCount "_" Random(1000, 9999)
                if !grp.Has("name")
                    grp["name"] := "Grupo"
                if !grp.Has("expanded")
                    grp["expanded"] := 1
                if !grp.Has("visible")
                    grp["visible"] := 0
                if !grp.Has("hotkeysEnabled")
                    grp["hotkeysEnabled"] := 1
                if !grp.Has("scale")
                    grp["scale"] := 100
                grp["scale"] := Max(40, Min(200, Integer(grp["scale"])))
                if !grp.Has("dragTogether")
                    grp["dragTogether"] := 1
                if !grp.Has("icon")
                    grp["icon"] := ""
                if !grp.Has("widgetIds") || !(grp["widgetIds"] is Array)
                    grp["widgetIds"] := []
            }
        }
    }

    FindMappingIndexBySignal(backend, deviceId, inputId) {
        for idx, m in this.currentProfile["mappings"] {
            if (m.Get("backend", "") = backend
                && m.Get("deviceId", "") = deviceId
                && m.Get("inputId", "") = inputId)
                return idx
        }
        return 0
    }

    static CreateDefaultAction() {
        return Map(
            "type", "key",
            "key", "",
            "modifiers", [],
            "triggerMode", "hold",
            "turboMs", 120,
            "mouseButton", "LButton",
            "steps", [],
            "syncRotation", 0,
            "rotationCircleSize", 50,
            "widgetWidth", 50,
            "widgetHeight", 50,
            "widgetLockRatio", 1,
            "widgetOpacity", 50,
            "rotationOrientation", "vertical",
            "widgetShape", "circle",
            "cooldownSec", 0,
            "cooldownDisplayMode", "always",
            "fadeDurationMs", 300,
            "circleText", "",
            "circleColor", "",
            "circleActiveColor", "",
            "circleTextColor", "",
            "circleImage", "",
            "circleImageFit", "cover"
        )
    }

    static DeepClone(val) {
        if (val is Map) {
            out := Map()
            for k, v in val
                out[k] := ConfigManager.DeepClone(v)
            return out
        }
        if (val is Array) {
            out := []
            for item in val
                out.Push(ConfigManager.DeepClone(item))
            return out
        }
        return val
    }

    static FormatActionType(action) {
        t := action.Get("type", "key")
        switch t {
            case "key":   return "Tecla"
            case "combo": return "Combinação"
            case "mouse": return "Mouse"
            case "macro": return "Macro"
            default:      return t
        }
    }

    static FormatActionSummary(action) {
        t := action.Get("type", "key")
        mode := action.Get("triggerMode", "hold")
        modeLabel := ConfigManager.FormatTriggerMode(mode, action.Get("turboMs", 120))
        isWidget := !!action.Get("syncRotation", 0)
        widgetTag := isWidget ? " • Widget" : ""
        cdTxt := ConfigManager.FormatCooldownShort(action.Get("cooldownSec", 0))
        cdSuffix := (cdTxt != "") ? (" | CD " cdTxt) : ""

        switch t {
            case "key":
                k := action.Get("key", "")
                return (k = "" ? "(Sem tecla)" : k) "  [" modeLabel widgetTag "]" cdSuffix

            case "combo":
                mods := action.Get("modifiers", [])
                k := action.Get("key", "")
                comboStr := ""
                for mod in mods
                    comboStr .= mod "+"
                comboStr .= (k = "" ? "?" : k)
                return comboStr "  [" modeLabel widgetTag "]" cdSuffix

            case "mouse":
                mb := action.Get("mouseButton", "LButton")
                return ConfigManager.MouseFriendlyName(mb) "  [" modeLabel widgetTag "]" cdSuffix

            case "macro":
                steps := action.Get("steps", [])
                if (steps.Length = 0)
                    return "(Macro vazia)"
                preview := ""
                maxPrev := Min(steps.Length, 4)
                loop maxPrev {
                    if (A_Index > 1)
                        preview .= " -> "
                    preview .= ConfigManager.FormatStepShort(steps[A_Index])
                }
                if (steps.Length > 4)
                    preview .= " -> (+" (steps.Length - 4) ")"
                if (mode = "step_cycle" && isWidget)
                    return preview "  [" modeLabel " • Widget]" cdSuffix
                return preview "  [" modeLabel "]" cdSuffix
        }
        return "(Não configurado)"
    }

    static FormatCooldownShort(sec) {
        s := Max(0, Integer(sec != "" ? sec : 0))
        if (s = 0)
            return ""
        if (s >= 60) {
            mins := s // 60
            rem := Mod(s, 60)
            return (rem = 0) ? (mins "m") : (mins "m" rem "s")
        }
        return s "s"
    }

    static FormatCooldownRemaining(ms) {
        if (ms <= 0)
            return ""
        sec := Ceil(ms / 1000.0)
        if (sec >= 60)
            return Format("{}:{:02}", sec // 60, Mod(sec, 60))
        return sec "s"
    }

    static FormatStepShort(step) {
        st := step.Get("kind", "tap")
        switch st {
            case "wait":
                return step.Get("ms", 100) "ms"
            case "tap":
                return ConfigManager._FormatStepCombo(step)
            case "keydown":
                return ConfigManager._FormatStepCombo(step) " ↓"
            case "keyup":
                return ConfigManager._FormatStepCombo(step) " ↑"
            case "mouse":
                return ConfigManager.MouseFriendlyName(step.Get("mouseButton", "LButton"))
        }
        return st
    }

    static _FormatStepCombo(step) {
        mods := step.Get("modifiers", [])
        k := step.Get("key", "")
        s := ""
        for m in mods
            s .= m "+"
        return s (k = "" ? "?" : k)
    }

    static FormatTriggerMode(mode, turboMs := 120) {
        switch mode {
            case "hold":        return "Segurar"
            case "tap":         return "Toque"
            case "toggle":      return "Alternar"
            case "turbo":       return "Turbo " turboMs "ms"
            case "double":      return "Duplo Clique"
            case "once":        return "1x"
            case "repeat_hold": return "Repetir Segurando"
            case "toggle_loop": return "Loop Alternar"
            case "step_cycle":  return "Ciclo por Clique"
            default:            return mode
        }
    }

    static MouseFriendlyName(btn) {
        switch btn {
            case "LButton":   return "Clique Esquerdo"
            case "RButton":   return "Clique Direito"
            case "MButton":   return "Clique Meio"
            case "XButton1":  return "Mouse Voltar (X1)"
            case "XButton2":  return "Mouse Avançar (X2)"
            case "WheelUp":   return "Scroll Cima"
            case "WheelDown": return "Scroll Baixo"
            default:          return btn
        }
    }

    static SanitizeName(name) {
        return Trim(RegExReplace(name, '[\\/:*?"<>|]', "_"))
    }

    _WriteUtf8(path, content) {
        f := FileOpen(path, "w", "UTF-8-RAW")
        f.Write(content)
        f.Close()
    }
}
