#Requires AutoHotkey v2.0

/**
 * Gerenciador de perfis e configurações em JSON.
 */
class ConfigManager {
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
            "ignoreXInputHid", 1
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
            arr.RemoveAt(index)
            this.SaveProfile()
            return true
        }
        return false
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
            "steps", []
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

        switch t {
            case "key":
                k := action.Get("key", "")
                return (k = "" ? "(Sem tecla)" : k) "  [" modeLabel "]"

            case "combo":
                mods := action.Get("modifiers", [])
                k := action.Get("key", "")
                comboStr := ""
                for mod in mods
                    comboStr .= mod "+"
                comboStr .= (k = "" ? "?" : k)
                return comboStr "  [" modeLabel "]"

            case "mouse":
                mb := action.Get("mouseButton", "LButton")
                return ConfigManager.MouseFriendlyName(mb) "  [" modeLabel "]"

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
                return preview "  [" modeLabel "]"
        }
        return "(Não configurado)"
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
