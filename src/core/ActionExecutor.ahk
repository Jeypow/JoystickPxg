#Requires AutoHotkey v2.0

/**
 * Executor não-bloqueante de ações de teclado, combinações, mouse e macros temporizadas.
 *
 * Usa timers encadeados (SetTimer) em vez de Sleep bloqueante, permitindo executar
 * várias ações/macros simultaneamente sem travar a leitura do controle ou a interface.
 */
class ActionExecutor {
    sendMode := "Event"       ; "Event" (melhor para jogos) ou "Input" (mais rápido)
    pressDuration := 35       ; duração padrão de toque em ms
    _heldKeys := Map()        ; mappingId -> Array de nomes de teclas AHK seguradas
    _toggleStates := Map()    ; mappingId -> Bool
    _turboTimers := Map()     ; mappingId -> BoundFunc timer
    _macroRuns := Map()       ; mappingId -> { active, loop, stepIdx, steps, heldKeys, timerFn, btnDown }
    _macroCycleIndices := Map() ; mappingId -> próximo índice (1..N) no modo step_cycle
    _macroOverrides := Map()    ; sourceMappingId -> Map(targetMappingId -> actionMap)
    _activeOverrides := Map()   ; targetMappingId -> actionMap (ativo no momento)
    _mappingCooldowns := Map()  ; mappingId -> { until, totalMs }
    _stepCooldowns := Map()     ; "mappingId:stepIdx" -> { until, totalMs }
    stepCycleCallback := ""     ; Callback(mappingId, executedStepIdx, totalSteps) no modo step_cycle
    overridesChangedCallback := "" ; Callback() ao alterar/limpar overrides ativos

    NowMs() {
        return A_TickCount
    }

    Configure(sendMode := "Event", pressDuration := 35) {
        this.sendMode := (sendMode = "Input") ? "Input" : "Event"
        this.pressDuration := Max(5, Integer(pressDuration))
    }

    /**
     * Dispara evento de pressionar (isDown = true) ou soltar (isDown = false) de um mapeamento.
     */
    HandleMapping(mapping, isDown) {
        if !mapping.Get("enabled", 1)
            return
        if !mapping.Has("action")
            return

        mappingId := mapping.Get("id", "tmp")
        action := this.GetActiveOverrideAction(mappingId)
        if !(action is Map)
            action := mapping["action"]
        actionType := action.Get("type", "key")

        ; Cooldown do botão geral bloqueia apenas novos acionamentos (key-up sempre passa!)
        if (isDown && this.GetMappingCooldownRemainingMs(mappingId) > 0)
            return

        cdSec := Max(0, Integer(action.Get("cooldownSec", 0)))
        isStepCycle := (actionType = "macro" && action.Get("triggerMode", "once") = "step_cycle")
        if (isDown && cdSec > 0 && !isStepCycle)
            this._StartMappingCooldown(mappingId, cdSec)

        switch actionType {
            case "key":
                this._HandleKey(mappingId, action, isDown)
            case "combo":
                this._HandleCombo(mappingId, action, isDown)
            case "mouse":
                this._HandleMouse(mappingId, action, isDown)
            case "macro":
                this._HandleMacro(mappingId, action, isDown)
        }

        if (isDown && !isStepCycle && action.Get("syncRotation", 0) && this.stepCycleCallback)
            this.stepCycleCallback.Call(mappingId, 1, 1)
    }

    /**
     * Solta TODAS as teclas/botões virtuais segurados e cancela todos os timers/macros.
     * Essencial ao pausar ou encerrar o app para nenhuma tecla ficar presa.
     */
    ReleaseAll() {
        for _, timerFn in this._turboTimers
            SetTimer(timerFn, 0)
        this._turboTimers := Map()

        for _, run in this._macroRuns {
            run.active := false
            if (run.timerFn)
                SetTimer(run.timerFn, 0)
            this._ReleaseKeyList(run.heldKeys)
        }
        this._macroRuns := Map()

        for _, keyList in this._heldKeys
            this._ReleaseKeyList(keyList)
        this._heldKeys := Map()
        this._toggleStates := Map()
        this._macroCycleIndices := Map()
        this.ClearCooldowns()

        hadOverrides := (this._activeOverrides.Count > 0)
        this._macroOverrides := Map()
        this._activeOverrides := Map()
        if (hadOverrides && this.overridesChangedCallback)
            this.overridesChangedCallback.Call()
    }

    ClearCooldowns() {
        this._mappingCooldowns := Map()
        this._stepCooldowns := Map()
    }

    ClearMappingCooldowns(mappingId) {
        if (mappingId = "")
            return
        if (this._mappingCooldowns.Has(mappingId))
            this._mappingCooldowns.Delete(mappingId)
        prefix := mappingId ":"
        toDelete := []
        for k, _ in this._stepCooldowns {
            if (SubStr(k, 1, StrLen(prefix)) = prefix)
                toDelete.Push(k)
        }
        for k in toDelete
            this._stepCooldowns.Delete(k)
    }

    GetMappingCooldownInfo(mappingId) {
        if (mappingId = "" || !this._mappingCooldowns.Has(mappingId))
            return { remainingMs: 0, totalMs: 0 }
        entry := this._mappingCooldowns[mappingId]
        rem := entry.until - this.NowMs()
        if (rem <= 0) {
            this._mappingCooldowns.Delete(mappingId)
            return { remainingMs: 0, totalMs: 0 }
        }
        return { remainingMs: rem, totalMs: entry.totalMs }
    }

    GetMappingCooldownRemainingMs(mappingId) {
        return this.GetMappingCooldownInfo(mappingId).remainingMs
    }

    GetStepCooldownInfo(mappingId, stepIdx) {
        key := mappingId ":" stepIdx
        if (mappingId = "" || !this._stepCooldowns.Has(key))
            return { remainingMs: 0, totalMs: 0 }
        entry := this._stepCooldowns[key]
        rem := entry.until - this.NowMs()
        if (rem <= 0) {
            this._stepCooldowns.Delete(key)
            return { remainingMs: 0, totalMs: 0 }
        }
        return { remainingMs: rem, totalMs: entry.totalMs }
    }

    GetStepCooldownRemainingMs(mappingId, stepIdx) {
        return this.GetStepCooldownInfo(mappingId, stepIdx).remainingMs
    }

    _StartMappingCooldown(mappingId, sec) {
        s := Max(0, Integer(sec))
        if (mappingId = "" || s <= 0)
            return
        totalMs := s * 1000
        this._mappingCooldowns[mappingId] := { until: this.NowMs() + totalMs, totalMs: totalMs }
    }

    _StartStepCooldown(mappingId, stepIdx, sec) {
        s := Max(0, Integer(sec))
        if (mappingId = "" || s <= 0)
            return
        totalMs := s * 1000
        this._stepCooldowns[mappingId ":" stepIdx] := { until: this.NowMs() + totalMs, totalMs: totalMs }
    }

    /**
     * Libera com segurança teclas seguradas, turbo, toggle e macros de um único mapeamento.
     */
    ReleaseMapping(mappingId) {
        if (mappingId = "")
            return
        this._StopTurbo(mappingId)
        this._StopMacroRun(mappingId)
        if this._heldKeys.Has(mappingId) {
            this._ReleaseKeyList(this._heldKeys[mappingId])
            this._heldKeys.Delete(mappingId)
        }
        if this._toggleStates.Has(mappingId)
            this._toggleStates.Delete(mappingId)
    }

    GetActiveOverrideAction(mappingId) {
        if (mappingId != "" && this._activeOverrides.Has(mappingId))
            return this._activeOverrides[mappingId]
        return ""
    }

    /**
     * Aplica as trocas de botão (overrides) definidas em um passo de macro, substituindo
     * as trocas anteriores da mesma macro fonte e liberando com segurança teclas presas.
     */
    ApplyStepOverrides(sourceMappingId, step) {
        if (sourceMappingId = "")
            return

        affected := Map()
        if (this._macroOverrides.Has(sourceMappingId)) {
            for targetId, _ in this._macroOverrides[sourceMappingId]
                affected[targetId] := true
        }

        newMap := Map()
        if (step is Map && step.Has("overrides") && step["overrides"] is Array) {
            for ov in step["overrides"] {
                if !(ov is Map)
                    continue
                targetId := ov.Get("targetMappingId", "")
                act := ov.Has("action") ? ov["action"] : ""
                if (targetId != "" && targetId != sourceMappingId && act is Map) {
                    newMap[targetId] := act
                    affected[targetId] := true
                }
            }
        }

        for targetId, _ in affected
            this.ReleaseMapping(targetId)

        if (newMap.Count > 0)
            this._macroOverrides[sourceMappingId] := newMap
        else if (this._macroOverrides.Has(sourceMappingId))
            this._macroOverrides.Delete(sourceMappingId)

        this._RebuildActiveOverrides()

        if (this.overridesChangedCallback)
            this.overridesChangedCallback.Call()
    }

    _RebuildActiveOverrides() {
        merged := Map()
        for _, ovMap in this._macroOverrides {
            for targetId, act in ovMap
                merged[targetId] := act
        }
        this._activeOverrides := merged
    }

    ; =========================================================================
    ; TECLA SIMPLES
    ; =========================================================================
    _HandleKey(id, action, isDown) {
        key := Trim(action.Get("key", ""))
        if (key = "")
            return
        mode := action.Get("triggerMode", "hold")
        turboMs := Max(20, Integer(action.Get("turboMs", 120)))

        switch mode {
            case "hold":
                if (isDown) {
                    this._SendKeyDown(key, true)
                    this._heldKeys[id] := [key]
                } else {
                    this._SendKeyUp(key, true)
                    if this._heldKeys.Has(id)
                        this._heldKeys.Delete(id)
                }

            case "tap":
                if (isDown)
                    this._SendKeyTap(key, [], this.pressDuration)

            case "toggle":
                if (isDown) {
                    cur := this._toggleStates.Get(id, false)
                    if (!cur) {
                        this._toggleStates[id] := true
                        this._SendKeyDown(key, true)
                        this._heldKeys[id] := [key]
                    } else {
                        this._toggleStates[id] := false
                        this._SendKeyUp(key, true)
                        if this._heldKeys.Has(id)
                            this._heldKeys.Delete(id)
                    }
                }

            case "turbo":
                if (isDown) {
                    this._StopTurbo(id)
                    this._SendKeyTap(key, [], Min(this.pressDuration, turboMs // 2))
                    fn := () => this._SendKeyTap(key, [], Min(this.pressDuration, turboMs // 2))
                    this._turboTimers[id] := fn
                    SetTimer(fn, turboMs)
                } else {
                    this._StopTurbo(id)
                }
        }
    }

    ; =========================================================================
    ; COMBINAÇÃO DE TECLAS (EX: CTRL+1, SHIFT+F2)
    ; =========================================================================
    _HandleCombo(id, action, isDown) {
        key := Trim(action.Get("key", ""))
        mods := action.Get("modifiers", [])
        if (key = "" && mods.Length = 0)
            return

        mode := action.Get("triggerMode", "tap")
        turboMs := Max(25, Integer(action.Get("turboMs", 120)))

        switch mode {
            case "hold":
                if (isDown) {
                    seq := this._BuildComboKeyList(mods, key)
                    for k in seq
                        this._SendKeyDown(k, false)
                    this._heldKeys[id] := seq
                } else {
                    if this._heldKeys.Has(id) {
                        this._ReleaseKeyList(this._heldKeys[id])
                        this._heldKeys.Delete(id)
                    } else {
                        this._ReleaseKeyList(this._BuildComboKeyList(mods, key))
                    }
                }

            case "tap":
                if (isDown)
                    this._SendKeyTap(key, mods, this.pressDuration)

            case "toggle":
                if (isDown) {
                    cur := this._toggleStates.Get(id, false)
                    if (!cur) {
                        this._toggleStates[id] := true
                        seq := this._BuildComboKeyList(mods, key)
                        for k in seq
                            this._SendKeyDown(k, false)
                        this._heldKeys[id] := seq
                    } else {
                        this._toggleStates[id] := false
                        if this._heldKeys.Has(id) {
                            this._ReleaseKeyList(this._heldKeys[id])
                            this._heldKeys.Delete(id)
                        }
                    }
                }

            case "turbo":
                if (isDown) {
                    this._StopTurbo(id)
                    this._SendKeyTap(key, mods, Min(this.pressDuration, turboMs // 2))
                    fn := () => this._SendKeyTap(key, mods, Min(this.pressDuration, turboMs // 2))
                    this._turboTimers[id] := fn
                    SetTimer(fn, turboMs)
                } else {
                    this._StopTurbo(id)
                }
        }
    }

    ; =========================================================================
    ; AÇÕES DE MOUSE
    ; =========================================================================
    _HandleMouse(id, action, isDown) {
        btn := action.Get("mouseButton", "LButton")
        mode := action.Get("triggerMode", "hold")
        turboMs := Max(25, Integer(action.Get("turboMs", 100)))
        isWheel := (btn = "WheelUp" || btn = "WheelDown")

        if (isWheel) {
            if (mode = "hold" || mode = "turbo") {
                if (isDown) {
                    this._StopTurbo(id)
                    this._SendRaw("{" btn "}")
                    fn := () => this._SendRaw("{" btn "}")
                    this._turboTimers[id] := fn
                    SetTimer(fn, turboMs)
                } else {
                    this._StopTurbo(id)
                }
            } else if (isDown) {
                this._SendRaw("{" btn "}")
            }
            return
        }

        switch mode {
            case "hold":
                if (isDown) {
                    this._SendKeyDown(btn, true)
                    this._heldKeys[id] := [btn]
                } else {
                    this._SendKeyUp(btn, true)
                    if this._heldKeys.Has(id)
                        this._heldKeys.Delete(id)
                }

            case "tap":
                if (isDown)
                    this._SendKeyTap(btn, [], this.pressDuration)

            case "double":
                if (isDown) {
                    this._SendKeyTap(btn, [], 25)
                    SetTimer(() => this._SendKeyTap(btn, [], 25), -55)
                }

            case "toggle":
                if (isDown) {
                    cur := this._toggleStates.Get(id, false)
                    if (!cur) {
                        this._toggleStates[id] := true
                        this._SendKeyDown(btn, true)
                        this._heldKeys[id] := [btn]
                    } else {
                        this._toggleStates[id] := false
                        this._SendKeyUp(btn, true)
                        if this._heldKeys.Has(id)
                            this._heldKeys.Delete(id)
                    }
                }

            case "turbo":
                if (isDown) {
                    this._StopTurbo(id)
                    this._SendKeyTap(btn, [], Min(25, turboMs // 2))
                    fn := () => this._SendKeyTap(btn, [], Min(25, turboMs // 2))
                    this._turboTimers[id] := fn
                    SetTimer(fn, turboMs)
                } else {
                    this._StopTurbo(id)
                }
        }
    }

    ; =========================================================================
    ; MACRO / SEQUÊNCIA TEMPORIZADA (NÃO-BLOQUEANTE)
    ; =========================================================================
    _HandleMacro(id, action, isDown) {
        steps := action.Get("steps", [])
        if (steps.Length = 0)
            return

        mode := action.Get("triggerMode", "once")

        switch mode {
            case "once":
                if (!isDown)
                    return
                ; Se já está rodando, evita sobreposição caótica
                if (this._macroRuns.Has(id) && this._macroRuns[id].active)
                    return
                this._StartMacroRun(id, steps, false)

            case "repeat_hold":
                if (isDown) {
                    this._StopMacroRun(id)
                    this._StartMacroRun(id, steps, true)
                } else {
                    this._StopMacroRun(id)
                }

            case "toggle_loop":
                if (!isDown)
                    return
                if (this._macroRuns.Has(id) && this._macroRuns[id].active) {
                    this._StopMacroRun(id)
                } else {
                    this._StartMacroRun(id, steps, true)
                }

            case "step_cycle":
                if (!isDown)
                    return
                this._ExecuteStepCycle(id, steps, Max(0, Integer(action.Get("cooldownSec", 0))))
        }
    }

    /**
     * Reposiciona o próximo passo (1..N) de uma macro em modo step_cycle.
     */
    SetMacroCycleIndex(id, nextIdx) {
        if (id = "")
            return
        this._macroCycleIndices[id] := Max(1, Integer(nextIdx))
    }

    /**
     * Executa diretamente um item específico (1..N) de um Widget (macro step_cycle ou ação única),
     * respeitando cooldown do botão geral e do passo individual.
     */
    TriggerStepAt(mapping, stepIndex) {
        if !(mapping is Map) || !mapping.Has("action") || !(mapping["action"] is Map)
            return false
        id := mapping.Get("id", "tmp")
        action := mapping["action"]
        actType := action.Get("type", "key")

        ; Widget de ação única (Tecla Simples, Combinação ou Mouse)
        if (actType != "macro") {
            if (stepIndex != 1)
                return false
            if (this.GetMappingCooldownRemainingMs(id) > 0)
                return false
            this._ExecuteSingleActionWidget(action)
            mapCd := Max(0, Integer(action.Get("cooldownSec", 0)))
            if (mapCd > 0)
                this._StartMappingCooldown(id, mapCd)
            if (this.stepCycleCallback)
                this.stepCycleCallback.Call(id, 1, 1)
            return true
        }

        actionable := ConfigManager.GetActionableSteps(action.Get("steps", []))
        if (stepIndex < 1 || stepIndex > actionable.Length)
            return false

        if (this.GetMappingCooldownRemainingMs(id) > 0 || this.GetStepCooldownRemainingMs(id, stepIndex) > 0)
            return false

        step := actionable[stepIndex]
        nextIdx := (stepIndex >= actionable.Length) ? 1 : (stepIndex + 1)
        this._macroCycleIndices[id] := nextIdx

        this._ExecuteSingleMacroStep(id, step)
        this.ApplyStepOverrides(id, step)

        stepCd := Max(0, Integer(step.Get("cooldownSec", 0)))
        if (stepCd > 0)
            this._StartStepCooldown(id, stepIndex, stepCd)

        mapCd := Max(0, Integer(action.Get("cooldownSec", 0)))
        if (mapCd > 0)
            this._StartMappingCooldown(id, mapCd)

        if (this.stepCycleCallback)
            this.stepCycleCallback.Call(id, stepIndex, actionable.Length)
        return true
    }

    _ExecuteSingleActionWidget(action) {
        t := action.Get("type", "key")
        switch t {
            case "key":
                k := Trim(action.Get("key", ""))
                if (k != "")
                    this._SendKeyTap(k, [], this.pressDuration)
            case "combo":
                k := Trim(action.Get("key", ""))
                mods := action.Get("modifiers", [])
                if (k != "" || mods.Length > 0)
                    this._SendKeyTap(k, mods, this.pressDuration)
            case "mouse":
                btn := action.Get("mouseButton", "LButton")
                if (btn = "WheelUp" || btn = "WheelDown")
                    this._SendRaw("{" btn "}")
                else
                    this._SendKeyTap(btn, [], 30)
        }
    }

    /**
     * Sincroniza o estado de um passo (círculo, próximo passo, overrides e cooldown)
     * quando a sequência de teclas foi pressionada fisicamente no teclado, sem reenviar a tecla.
     */
    SyncStepFromExternalTrigger(mapping, stepIndex) {
        if !(mapping is Map) || !mapping.Has("action") || !(mapping["action"] is Map)
            return false
        id := mapping.Get("id", "tmp")
        action := mapping["action"]
        actionable := ConfigManager.GetActionableSteps(action.Get("steps", []))
        if (stepIndex < 1 || stepIndex > actionable.Length)
            return false

        step := actionable[stepIndex]
        nextIdx := (stepIndex >= actionable.Length) ? 1 : (stepIndex + 1)
        this._macroCycleIndices[id] := nextIdx

        this.ApplyStepOverrides(id, step)

        stepCd := Max(0, Integer(step.Get("cooldownSec", 0)))
        if (stepCd > 0 && this.GetStepCooldownRemainingMs(id, stepIndex) = 0)
            this._StartStepCooldown(id, stepIndex, stepCd)

        mapCd := Max(0, Integer(action.Get("cooldownSec", 0)))
        if (mapCd > 0 && this.GetMappingCooldownRemainingMs(id) = 0)
            this._StartMappingCooldown(id, mapCd)

        if (this.stepCycleCallback)
            this.stepCycleCallback.Call(id, stepIndex, actionable.Length)
        return true
    }

    /**
     * Sincroniza cooldown e destaque visual de um botão/widget de ação única
     * quando sua tecla é pressionada fisicamente no teclado.
     */
    SyncMappingCooldownFromExternalTrigger(mapping) {
        if !(mapping is Map) || !mapping.Has("action") || !(mapping["action"] is Map)
            return false
        id := mapping.Get("id", "tmp")
        act := mapping["action"]
        changed := false
        cdSec := Max(0, Integer(act.Get("cooldownSec", 0)))
        if (cdSec > 0 && this.GetMappingCooldownRemainingMs(id) = 0) {
            this._StartMappingCooldown(id, cdSec)
            changed := true
        }
        if (act.Get("syncRotation", 0) && this.stepCycleCallback) {
            this.stepCycleCallback.Call(id, 1, 1)
            changed := true
        }
        return changed
    }

    /**
     * Executa 1 passo acionável por clique em ordem sequencial, voltando ao 1º ao terminar.
     * Passos em cooldown são pulados automaticamente; se todos estiverem em recarga, não dispara.
     */
    _ExecuteStepCycle(id, steps, mappingCooldownSec := 0) {
        actionable := ConfigManager.GetActionableSteps(steps)
        if (actionable.Length = 0)
            return false

        startIdx := this._macroCycleIndices.Get(id, 1)
        if (startIdx < 1 || startIdx > actionable.Length)
            startIdx := 1

        chosenIdx := 0
        loop actionable.Length {
            candIdx := Mod(startIdx + A_Index - 2, actionable.Length) + 1
            if (this.GetStepCooldownRemainingMs(id, candIdx) = 0) {
                chosenIdx := candIdx
                break
            }
        }
        if (chosenIdx = 0)
            return false

        step := actionable[chosenIdx]
        nextIdx := (chosenIdx >= actionable.Length) ? 1 : (chosenIdx + 1)
        this._macroCycleIndices[id] := nextIdx

        this._ExecuteSingleMacroStep(id, step)
        this.ApplyStepOverrides(id, step)

        stepCd := Max(0, Integer(step.Get("cooldownSec", 0)))
        if (stepCd > 0)
            this._StartStepCooldown(id, chosenIdx, stepCd)

        if (mappingCooldownSec > 0)
            this._StartMappingCooldown(id, mappingCooldownSec)

        if (this.stepCycleCallback)
            this.stepCycleCallback.Call(id, chosenIdx, actionable.Length)
        return true
    }

    _ExecuteSingleMacroStep(id, step) {
        kind := step.Get("kind", "tap")
        switch kind {
            case "tap":
                key := Trim(step.Get("key", ""))
                mods := step.Get("modifiers", [])
                holdMs := Max(10, Integer(step.Get("holdMs", this.pressDuration)))
                this._SendKeyTap(key, mods, holdMs)

            case "keydown":
                key := Trim(step.Get("key", ""))
                mods := step.Get("modifiers", [])
                seq := this._BuildComboKeyList(mods, key)
                if !this._heldKeys.Has(id)
                    this._heldKeys[id] := []
                for k in seq {
                    this._SendKeyDown(k, false)
                    this._heldKeys[id].Push(k)
                }

            case "keyup":
                key := Trim(step.Get("key", ""))
                mods := step.Get("modifiers", [])
                seq := this._BuildComboKeyList(mods, key)
                this._ReleaseKeyList(seq)
                if this._heldKeys.Has(id)
                    this._RemoveFromList(this._heldKeys[id], seq)

            case "mouse":
                btn := step.Get("mouseButton", "LButton")
                holdMs := Max(10, Integer(step.Get("holdMs", 30)))
                if (btn = "WheelUp" || btn = "WheelDown") {
                    this._SendRaw("{" btn "}")
                } else {
                    this._SendKeyTap(btn, [], holdMs)
                }
        }
    }

    _StartMacroRun(id, steps, shouldLoop) {
        run := {
            id: id,
            active: true,
            shouldLoop: shouldLoop,
            stepIdx: 1,
            steps: ConfigManager.DeepClone(steps),
            heldKeys: [],
            timerFn: ""
        }
        this._macroRuns[id] := run
        this._ExecuteNextMacroStep(run)
    }

    _StopMacroRun(id) {
        if !this._macroRuns.Has(id)
            return
        run := this._macroRuns[id]
        run.active := false
        if (run.timerFn) {
            SetTimer(run.timerFn, 0)
            run.timerFn := ""
        }
        this._ReleaseKeyList(run.heldKeys)
        run.heldKeys := []
        this._macroRuns.Delete(id)
    }

    static _GetStepDelayAfterMs(step, defaultMs := 0) {
        if !(step is Map)
            return defaultMs
        if (step.Has("delayAfterMs"))
            return Max(0, Integer(step["delayAfterMs"]))
        if (step.Has("ms"))
            return Max(0, Integer(step["ms"]))
        return defaultMs
    }

    _ExecuteNextMacroStep(run) {
        if (!run.active)
            return

        if (run.stepIdx > run.steps.Length) {
            if (run.shouldLoop) {
                run.stepIdx := 1
                ; Pequena folga de segurança entre ciclos se a macro não tiver wait
                this._ScheduleMacro(run, 15)
                return
            }
            run.active := false
            this._ReleaseKeyList(run.heldKeys)
            run.heldKeys := []
            if this._macroRuns.Has(run.id)
                this._macroRuns.Delete(run.id)
            return
        }

        step := run.steps[run.stepIdx]
        run.stepIdx += 1
        kind := step.Get("kind", "tap")

        switch kind {
            case "wait":
                ms := Max(1, Integer(step.Get("ms", 100)))
                this._ScheduleMacro(run, ms)

            case "tap":
                key := Trim(step.Get("key", ""))
                mods := step.Get("modifiers", [])
                holdMs := Max(10, Integer(step.Get("holdMs", this.pressDuration)))
                afterMs := ActionExecutor._GetStepDelayAfterMs(step, 0)
                seq := this._BuildComboKeyList(mods, key)
                for k in seq {
                    this._SendKeyDown(k, false)
                    run.heldKeys.Push(k)
                }
                ; Agenda soltura após holdMs, e depois continua para próximo passo após afterMs
                releaseFn := () => this._MacroFinishTap(run, seq, afterMs)
                run.timerFn := releaseFn
                SetTimer(releaseFn, -holdMs)

            case "keydown":
                key := Trim(step.Get("key", ""))
                mods := step.Get("modifiers", [])
                seq := this._BuildComboKeyList(mods, key)
                for k in seq {
                    this._SendKeyDown(k, false)
                    run.heldKeys.Push(k)
                }
                afterMs := Max(5, ActionExecutor._GetStepDelayAfterMs(step, 10))
                this._ScheduleMacro(run, afterMs)

            case "keyup":
                key := Trim(step.Get("key", ""))
                mods := step.Get("modifiers", [])
                seq := this._BuildComboKeyList(mods, key)
                this._ReleaseKeyList(seq)
                this._RemoveFromList(run.heldKeys, seq)
                afterMs := Max(5, ActionExecutor._GetStepDelayAfterMs(step, 10))
                this._ScheduleMacro(run, afterMs)

            case "mouse":
                btn := step.Get("mouseButton", "LButton")
                holdMs := Max(10, Integer(step.Get("holdMs", 30)))
                afterMs := ActionExecutor._GetStepDelayAfterMs(step, 0)
                if (btn = "WheelUp" || btn = "WheelDown") {
                    this._SendRaw("{" btn "}")
                    this._ScheduleMacro(run, Max(10, afterMs))
                } else {
                    this._SendKeyDown(btn, true)
                    run.heldKeys.Push(btn)
                    releaseFn := () => this._MacroFinishTap(run, [btn], afterMs)
                    run.timerFn := releaseFn
                    SetTimer(releaseFn, -holdMs)
                }

            default:
                this._ScheduleMacro(run, 10)
        }
    }

    _MacroFinishTap(run, seq, afterMs) {
        this._ReleaseKeyList(seq)
        this._RemoveFromList(run.heldKeys, seq)
        if (!run.active)
            return
        if (afterMs > 0)
            this._ScheduleMacro(run, afterMs)
        else
            this._ScheduleMacro(run, 10)
    }

    _ScheduleMacro(run, delayMs) {
        if (!run.active)
            return
        fn := () => this._ExecuteNextMacroStep(run)
        run.timerFn := fn
        SetTimer(fn, -Max(1, delayMs))
    }

    ; =========================================================================
    ; UTILITÁRIOS DE ENVIO DE TECLAS
    ; =========================================================================
    _StopTurbo(id) {
        if this._turboTimers.Has(id) {
            SetTimer(this._turboTimers[id], 0)
            this._turboTimers.Delete(id)
        }
    }

    _BuildComboKeyList(mods, key) {
        seq := []
        for m in mods {
            mapped := ActionExecutor.NormalizeModifier(m)
            if (mapped != "")
                seq.Push(mapped)
        }
        if (key != "")
            seq.Push(key)
        return seq
    }

    _SendKeyTap(key, mods, holdMs) {
        seq := this._BuildComboKeyList(mods, key)
        if (seq.Length = 0)
            return
        for k in seq
            this._SendKeyDown(k, mods.Length = 0)
        SetTimer(() => this._ReleaseKeyList(seq), -Max(10, holdMs))
    }

    _SendKeyDown(keyName, useBlind := false) {
        token := ActionExecutor.FormatSendToken(keyName, "down")
        if (token != "")
            this._SendRaw((useBlind ? "{Blind}" : "") token)
    }

    _SendKeyUp(keyName, useBlind := false) {
        token := ActionExecutor.FormatSendToken(keyName, "up")
        if (token != "")
            this._SendRaw((useBlind ? "{Blind}" : "") token)
    }

    _ReleaseKeyList(keyList) {
        idx := keyList.Length
        while (idx >= 1) {
            this._SendKeyUp(keyList[idx], false)
            idx -= 1
        }
    }

    _RemoveFromList(targetArr, toRemove) {
        for rem in toRemove {
            idx := targetArr.Length
            while (idx >= 1) {
                if (targetArr[idx] = rem) {
                    targetArr.RemoveAt(idx)
                    break
                }
                idx -= 1
            }
        }
    }

    _SendRaw(str) {
        if (this.sendMode = "Input") {
            SendInput(str)
        } else {
            SetKeyDelay(-1, -1)
            SendEvent(str)
        }
    }

    static NormalizeModifier(modName) {
        switch StrLower(Trim(modName)) {
            case "ctrl", "control", "lctrl", "lcontrol": return "LCtrl"
            case "rctrl", "rcontrol":                    return "RCtrl"
            case "shift", "lshift":                      return "LShift"
            case "rshift":                               return "RShift"
            case "alt", "lalt":                          return "LAlt"
            case "ralt":                                 return "RAlt"
            case "win", "lwin":                          return "LWin"
            case "rwin":                                 return "RWin"
            default:                                     return ""
        }
    }

    static FormatSendToken(keyName, state := "") {
        k := Trim(keyName)
        if (k = "")
            return ""
        ; Remove chaves externas caso o usuário tenha digitado "{F1}"
        if (SubStr(k, 1, 1) = "{" && SubStr(k, -1) = "}" && StrLen(k) >= 3)
            k := SubStr(k, 2, StrLen(k) - 2)
        if (state != "")
            return "{" k " " state "}"
        return "{" k "}"
    }
}
