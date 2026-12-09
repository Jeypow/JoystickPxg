#Requires AutoHotkey v2.0

/**
 * Gerenciador de perfis e configurações em JSON.
 */
class ConfigManager {
    static ROTATION_SLOT_COUNT := 6
    static SHAPE_CODES := ["circle", "square", "rounded_square", "triangle", "diamond", "hexagon"]
    static SHAPE_LABELS := ["Círculo", "Quadrado", "Quadrado Arredondado", "Triângulo", "Losango", "Hexágono"]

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
            "gridSize", 20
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
        if (mappingId = "" || !this.settings.Has("rotationWindows"))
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
        if !this.settings.Has("rotationWindows") || !(this.settings["rotationWindows"] is Map)
            this.settings["rotationWindows"] := Map()
        this.settings["rotationWindows"][mappingId] := Map("x", Integer(x), "y", Integer(y))
        this.SaveSettings()
    }

    RemoveRotationWindowPos(mappingId) {
        if (mappingId = "" || !this.settings.Has("rotationWindows"))
            return
        wins := this.settings["rotationWindows"]
        if (wins is Map && wins.Has(mappingId)) {
            wins.Delete(mappingId)
            this.SaveSettings()
        }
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
        if !this.currentProfile.Has("activeRotationLayout")
            this.currentProfile["activeRotationLayout"] := ""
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
            "rotationOrientation", "vertical",
            "widgetShape", "circle",
            "cooldownSec", 0,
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
