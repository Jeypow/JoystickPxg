#Requires AutoHotkey v2.0

/**
 * Sincronizador de teclado físico (hotkeys passthrough com ~).
 *
 * Observa teclas e combinações configuradas no perfil atual (ex: Ctrl+1, F1, Shift+F2)
 * sem bloquear a tecla para o jogo e sem reagir às teclas virtuais enviadas pelo próprio
 * ActionExecutor (Keyboard Hook + SendLevel 0).
 *
 * Ao detectar um pressionamento físico:
 *  - Em macros "1 ação por clique": sincroniza círculo na janela de Rotação, próximo passo,
 *    trocas de botão (overrides) e cooldown daquele passo.
 *  - Em botões simples/combinação com cooldown: inicia o cooldown daquele botão.
 */
class KeyboardSync {
    static MOUSE_KEYS := Map(
        "lbutton", 1,
        "rbutton", 1,
        "mbutton", 1,
        "xbutton1", 1,
        "xbutton2", 1,
        "wheelup", 1,
        "wheeldown", 1
    )

    config := ""
    executor := ""
    canSyncCallback := ""

    _bindings := Map() ; hkStr -> Array de { kind: "macro_step"|"mapping_cd", mappingId, stepIndex }
    _registered := Map() ; hkStr -> true

    __New(config, executor, canSyncCallback := "") {
        this.config := config
        this.executor := executor
        this.canSyncCallback := canSyncCallback
    }

    SyncFromConfig() {
        this.Stop()
        if (!this.config)
            return

        mappings := this.config.GetMappings()
        for m in mappings {
            if !(m is Map) || !m.Get("enabled", 1)
                continue
            mid := m.Get("id", "")
            if (mid = "" || !m.Has("action") || !(m["action"] is Map))
                continue

            act := m["action"]
            actType := act.Get("type", "key")
            mode := act.Get("triggerMode", "hold")

            if (actType = "macro" && mode = "step_cycle") {
                actionable := ConfigManager.GetActionableSteps(act.Get("steps", []))
                for stepIdx, step in actionable {
                    kind := step.Get("kind", "tap")
                    if (kind != "tap" && kind != "keydown")
                        continue
                    hk := KeyboardSync.BuildHotkeyString(step.Get("key", ""), step.Get("modifiers", []))
                    if (hk != "")
                        this._AddBinding(hk, { kind: "macro_step", mappingId: mid, stepIndex: stepIdx })
                }
            } else if ((actType = "key" || actType = "combo") && (Max(0, Integer(act.Get("cooldownSec", 0))) > 0 || act.Get("syncRotation", 0))) {
                mods := (actType = "combo") ? act.Get("modifiers", []) : []
                hk := KeyboardSync.BuildHotkeyString(act.Get("key", ""), mods)
                if (hk != "")
                    this._AddBinding(hk, { kind: "mapping_cd", mappingId: mid, stepIndex: 0 })
            }
        }

        for hk, _ in this._bindings {
            try {
                Hotkey(hk, ObjBindMethod(this, "_OnHotkeyTriggered", hk), "On")
                this._registered[hk] := true
            }
        }
    }

    Stop() {
        for hk, _ in this._registered {
            try Hotkey(hk, "Off")
        }
        this._registered := Map()
        this._bindings := Map()
    }

    HasRegisteredHotkey(hk) {
        return this._registered.Has(hk)
    }

    GetRegisteredCount() {
        return this._registered.Count
    }

    _AddBinding(hk, entry) {
        if !this._bindings.Has(hk)
            this._bindings[hk] := []
        this._bindings[hk].Push(entry)
    }

    _OnHotkeyTriggered(hk, *) {
        if (this.canSyncCallback && !this.canSyncCallback.Call())
            return
        if !this._bindings.Has(hk)
            return

        for target in this._bindings[hk] {
            m := this.config.FindMappingById(target.mappingId)
            if !(m is Map) || !m.Get("enabled", 1)
                continue
            if (target.kind = "macro_step") {
                this.executor.SyncStepFromExternalTrigger(m, target.stepIndex)
            } else if (target.kind = "mapping_cd") {
                this.executor.SyncMappingCooldownFromExternalTrigger(m)
            }
        }
    }

    /**
     * Converte tecla + modificadores em uma hotkey passthrough AHK v2 (ex: Ctrl+1 -> "~^1").
     * Retorna "" para teclas vazias ou botões de mouse.
     */
    static BuildHotkeyString(keyName, modifiers := "") {
        k := Trim(String(keyName))
        if (k = "")
            return ""
        if (SubStr(k, 1, 1) = "{" && SubStr(k, -1) = "}" && StrLen(k) >= 3)
            k := Trim(SubStr(k, 2, StrLen(k) - 2))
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

        prefix := "~"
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
