#Requires AutoHotkey v2.0

/**
 * Gerenciador de hotkeys de teclado físico:
 *
 * 1) Gatilhos bloqueadores de Widgets (prefixo $, com HotIf):
 *    Quando um widget possui `triggerKey` (+ `triggerModifiers`), a tecla física é
 *    bloqueada/substituída SOMENTE quando o JoystickPxg está ativo na janela alvo,
 *    disparando diretamente a ação do widget via ActionExecutor.HandleMapping(m, isDown).
 *    Fora da janela alvo, quando pausado ou dentro do próprio JoystickPxg, a tecla
 *    passa normalmente para o Windows.
 *
 * 2) Sincronizador passthrough (prefixo ~):
 *    Observa teclas de saída configuradas (ex: Ctrl+1, F1) sem bloquear para o jogo,
 *    sincronizando destaque de rotação, overrides e cooldowns quando pressionadas fisicamente.
 */
class KeyboardSync {
    ; Botões de mouse bloqueados por segurança (evita travar clique esquerdo/direito/scroll).
    ; Botões laterais (XButton1, XButton2) e do meio (MButton) são permitidos como gatilhos e sync!
    static MOUSE_KEYS := Map(
        "lbutton", 1,
        "rbutton", 1,
        "wheelup", 1,
        "wheeldown", 1
    )

    static SIDE_MOUSE_KEYS := Map(
        "xbutton1", "XButton1",
        "x1", "XButton1",
        "mx1", "XButton1",
        "mb4", "XButton1",
        "mouse4", "XButton1",
        "xbutton2", "XButton2",
        "x2", "XButton2",
        "mx2", "XButton2",
        "mb5", "XButton2",
        "mouse5", "XButton2",
        "mbutton", "MButton",
        "mx3", "MButton",
        "mb3", "MButton",
        "mouse3", "MButton"
    )

    static NormalizeKeyName(rawKey) {
        k := Trim(String(rawKey))
        if (SubStr(k, 1, 1) = "{" && SubStr(k, -1) = "}" && StrLen(k) >= 3)
            k := Trim(SubStr(k, 2, StrLen(k) - 2))
        if (k = "")
            return ""
        low := StrLower(k)
        if (KeyboardSync.SIDE_MOUSE_KEYS.Has(low))
            return KeyboardSync.SIDE_MOUSE_KEYS[low]
        return k
    }

    config := ""
    executor := ""
    canSyncCallback := ""
    triggerHighlightCallback := ""
    groupRadialTriggerCallback := ""

    _bindings := Map()          ; "~hk" -> Array de { kind: "macro_step"|"mapping_cd", mappingId, stepIndex }
    _registered := Map()        ; "~hk" -> true
    _triggerBindings := Map()   ; "$hk" -> Array de mappingId
    _registeredTriggers := Map() ; "$hk" -> true
    _heldTriggers := Map()      ; "$hk" -> true (evita auto-repeat do Windows)
    _radialBindings := Map()    ; "$hk" -> Array de groupId
    _registeredRadials := Map() ; "$hk" -> true
    _heldRadials := Map()       ; "$hk" -> true
    _fnHotIf := ""

    __New(config, executor, canSyncCallback := "", triggerHighlightCallback := "", groupRadialTriggerCallback := "") {
        this.config := config
        this.executor := executor
        this.canSyncCallback := canSyncCallback
        this.triggerHighlightCallback := triggerHighlightCallback
        this.groupRadialTriggerCallback := groupRadialTriggerCallback
        this._fnHotIf := ObjBindMethod(this, "_CanTriggerBlockingHotkey")
    }

    SyncFromConfig() {
        this.Stop()
        if (!this.config)
            return

        mappings := this.config.GetMappings()
        blockedBases := Map()

        ; 1) Coleta gatilhos bloqueadores de teclado configurados nos widgets/mapeamentos
        for m in mappings {
            if !(m is Map)
                continue
            mid := m.Get("id", "")
            if (mid = "" || !this.config.IsMappingHotkeysEnabled(mid))
                continue
            trigKey := Trim(String(m.Get("triggerKey", "")))
            if (trigKey != "") {
                bhk := KeyboardSync.BuildBlockingHotkeyString(trigKey, m.Get("triggerModifiers", []))
                if (bhk != "") {
                    this._AddTriggerBinding(bhk, mid)
                    blockedBases[StrLower(SubStr(bhk, 2))] := true
                }
            }
        }

        ; 1b) Coleta gatilhos de Menu Radial (OPie) configurados nas pastas/grupos
        for grp in this.config.ListWidgetGroups() {
            if !(grp is Map)
                continue
            gid := grp.Get("id", "")
            if (gid = "" || !this.config.IsGroupHotkeysEnabled(gid))
                continue
            rKey := Trim(String(grp.Get("radialTriggerKey", "")))
            if (rKey != "") {
                rhk := KeyboardSync.BuildBlockingHotkeyString(rKey, grp.Get("radialTriggerModifiers", []))
                if (rhk != "") {
                    if !this._radialBindings.Has(rhk)
                        this._radialBindings[rhk] := []
                    this._radialBindings[rhk].Push(gid)
                    blockedBases[StrLower(SubStr(rhk, 2))] := true
                }
            }
        }

        ; 2) Coleta sincronizadores passthrough (~), evitando conflito com hotkeys bloqueadoras iguais
        for m in mappings {
            if !(m is Map)
                continue
            mid := m.Get("id", "")
            if (mid = "" || !this.config.IsMappingHotkeysEnabled(mid) || !m.Has("action") || !(m["action"] is Map))
                continue

            act := m["action"]
            actType := act.Get("type", "key")
            mode := act.Get("triggerMode", "hold")

            if (actType = "macro" && mode = "step_cycle") {
                actionable := ConfigManager.GetActionableSteps(act.Get("steps", []))
                for stepIdx, step in actionable {
                    kind := step.Get("kind", "tap")
                    if (kind = "mouse") {
                        hk := KeyboardSync.BuildHotkeyString(step.Get("mouseButton", ""), [])
                    } else if (kind = "tap" || kind = "keydown") {
                        hk := KeyboardSync.BuildHotkeyString(step.Get("key", ""), step.Get("modifiers", []))
                    } else {
                        continue
                    }
                    if (hk != "" && !blockedBases.Has(StrLower(SubStr(hk, 2))))
                        this._AddBinding(hk, { kind: "macro_step", mappingId: mid, stepIndex: stepIdx })
                }
            } else if ((actType = "key" || actType = "combo" || actType = "mouse") && (Max(0, Integer(act.Get("cooldownSec", 0))) > 0 || act.Get("syncRotation", 0))) {
                if (actType = "mouse") {
                    hk := KeyboardSync.BuildHotkeyString(act.Get("mouseButton", ""), [])
                } else {
                    mods := (actType = "combo") ? act.Get("modifiers", []) : []
                    hk := KeyboardSync.BuildHotkeyString(act.Get("key", ""), mods)
                }
                if (hk != "" && !blockedBases.Has(StrLower(SubStr(hk, 2))))
                    this._AddBinding(hk, { kind: "mapping_cd", mappingId: mid, stepIndex: 0 })
            }
        }

        ; 3) Registra hotkeys passthrough (~) no contexto global
        HotIf()
        for hk, _ in this._bindings {
            try {
                Hotkey(hk, ObjBindMethod(this, "_OnHotkeyTriggered", hk), "On")
                this._registered[hk] := true
            }
        }

        ; 4) Registra hotkeys bloqueadoras ($) com HotIf contextual (só bloqueia na janela alvo e quando ativo!)
        if (this._triggerBindings.Count > 0 || this._radialBindings.Count > 0) {
            HotIf(this._fnHotIf)
            for bhk, _ in this._triggerBindings {
                try {
                    Hotkey(bhk, ObjBindMethod(this, "_OnTriggerHotkeyDown", bhk), "On")
                    Hotkey(bhk " Up", ObjBindMethod(this, "_OnTriggerHotkeyUp", bhk), "On")
                    this._registeredTriggers[bhk] := true
                }
            }
            for rhk, _ in this._radialBindings {
                try {
                    Hotkey(rhk, ObjBindMethod(this, "_OnRadialHotkeyDown", rhk), "On")
                    Hotkey(rhk " Up", ObjBindMethod(this, "_OnRadialHotkeyUp", rhk), "On")
                    this._registeredRadials[rhk] := true
                }
            }
            HotIf()
        }
    }

    Stop() {
        HotIf()
        for hk, _ in this._registered {
            try Hotkey(hk, "Off")
        }
        if (this._registeredTriggers.Count > 0 || this._registeredRadials.Count > 0) {
            HotIf(this._fnHotIf)
            for bhk, _ in this._registeredTriggers {
                try Hotkey(bhk, "Off")
                try Hotkey(bhk " Up", "Off")
            }
            for rhk, _ in this._registeredRadials {
                try Hotkey(rhk, "Off")
                try Hotkey(rhk " Up", "Off")
            }
            HotIf()
        }
        this._registered := Map()
        this._bindings := Map()
        this._registeredTriggers := Map()
        this._triggerBindings := Map()
        this._heldTriggers := Map()
        this._registeredRadials := Map()
        this._radialBindings := Map()
        this._heldRadials := Map()
    }

    HasRegisteredRadialHotkey(rhk) {
        return this._registeredRadials.Has(rhk)
    }

    HasRegisteredHotkey(hk) {
        return this._registered.Has(hk)
    }

    GetRegisteredCount() {
        return this._registered.Count
    }

    HasRegisteredTriggerHotkey(bhk) {
        return this._registeredTriggers.Has(bhk)
    }

    GetRegisteredTriggerCount() {
        return this._registeredTriggers.Count
    }

    _CanTriggerBlockingHotkey(*) {
        if (this.canSyncCallback)
            return !!this.canSyncCallback.Call()
        return true
    }

    _AddBinding(hk, entry) {
        if !this._bindings.Has(hk)
            this._bindings[hk] := []
        this._bindings[hk].Push(entry)
    }

    _AddTriggerBinding(bhk, mappingId) {
        if !this._triggerBindings.Has(bhk)
            this._triggerBindings[bhk] := []
        this._triggerBindings[bhk].Push(mappingId)
    }

    _OnTriggerHotkeyDown(bhk, *) {
        if (this.canSyncCallback && !this.canSyncCallback.Call())
            return
        if !this._triggerBindings.Has(bhk)
            return
        if (this._heldTriggers.Has(bhk))
            return ; Ignora auto-repeat do teclado enquanto mantido pressionado

        this._heldTriggers[bhk] := true
        for mid in this._triggerBindings[bhk] {
            if (!this.config.IsMappingHotkeysEnabled(mid))
                continue
            m := this.config.FindMappingById(mid)
            if !(m is Map)
                continue
            if (this.triggerHighlightCallback)
                try this.triggerHighlightCallback.Call(mid, true)
            this.executor.HandleMapping(m, true)
        }
    }

    _OnTriggerHotkeyUp(bhk, *) {
        if !this._heldTriggers.Has(bhk)
            return
        this._heldTriggers.Delete(bhk)
        if !this._triggerBindings.Has(bhk)
            return

        for mid in this._triggerBindings[bhk] {
            m := this.config.FindMappingById(mid)
            if !(m is Map)
                continue
            if (this.triggerHighlightCallback)
                try this.triggerHighlightCallback.Call(mid, false)
            this.executor.HandleMapping(m, false)
        }
    }

    _OnRadialHotkeyDown(rhk, *) {
        if (this.canSyncCallback && !this.canSyncCallback.Call())
            return
        if !this._radialBindings.Has(rhk) || this._heldRadials.Has(rhk)
            return
        this._heldRadials[rhk] := true
        for gid in this._radialBindings[rhk] {
            if (!this.config.IsGroupHotkeysEnabled(gid))
                continue
            if (this.groupRadialTriggerCallback)
                try this.groupRadialTriggerCallback.Call(gid, true)
        }
    }

    _OnRadialHotkeyUp(rhk, *) {
        if !this._heldRadials.Has(rhk)
            return
        this._heldRadials.Delete(rhk)
        if !this._radialBindings.Has(rhk)
            return
        for gid in this._radialBindings[rhk] {
            if (this.groupRadialTriggerCallback)
                try this.groupRadialTriggerCallback.Call(gid, false)
        }
    }

    _OnHotkeyTriggered(hk, *) {
        if (this.canSyncCallback && !this.canSyncCallback.Call())
            return
        if !this._bindings.Has(hk)
            return

        for target in this._bindings[hk] {
            if (!this.config.IsMappingHotkeysEnabled(target.mappingId))
                continue
            m := this.config.FindMappingById(target.mappingId)
            if !(m is Map)
                continue
            if (target.kind = "macro_step") {
                this.executor.SyncStepFromExternalTrigger(m, target.stepIndex)
            } else if (target.kind = "mapping_cd") {
                this.executor.SyncMappingCooldownFromExternalTrigger(m)
            }
        }
    }

    /**
     * Converte tecla + modificadores em hotkey passthrough AHK v2 (ex: Ctrl+1 -> "~^1").
     */
    static BuildHotkeyString(keyName, modifiers := "") {
        return KeyboardSync._BuildPrefixedHotkey("~", keyName, modifiers)
    }

    /**
     * Converte tecla + modificadores em hotkey bloqueadora com hook físico (ex: Alt+1 -> "$!1").
     */
    static BuildBlockingHotkeyString(keyName, modifiers := "") {
        return KeyboardSync._BuildPrefixedHotkey("$", keyName, modifiers)
    }

    static _BuildPrefixedHotkey(basePrefix, keyName, modifiers := "") {
        k := KeyboardSync.NormalizeKeyName(keyName)
        if (k = "")
            return ""
        if KeyboardSync.MOUSE_KEYS.Has(StrLower(k))
            return ""

        hasCtrl := false
        hasShift := false
        hasAlt := false
        hasWin := false

        if (modifiers is Array) {
            for mod in modifiers {
                switch StrLower(Trim(String(mod))) {
                    case "ctrl", "control", "lctrl", "rctrl", "lcontrol", "rcontrol":
                        hasCtrl := true
                    case "shift", "lshift", "rshift":
                        hasShift := true
                    case "alt", "lalt", "ralt":
                        hasAlt := true
                    case "win", "lwin", "rwin":
                        hasWin := true
                }
            }
        }

        prefix := basePrefix
        if (hasCtrl)
            prefix .= "^"
        if (hasShift)
            prefix .= "+"
        if (hasAlt)
            prefix .= "!"
        if (hasWin)
            prefix .= "#"

        return prefix k
    }
}
