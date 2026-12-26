#Requires AutoHotkey v2.0

/**
 * Gerenciador de múltiplas janelas simultâneas de Rotação, Grid de Alinhamento e Layouts Salvos.
 *
 * - Permite abrir, fechar, bloquear e sincronizar independentemente quantas janelas de rotação
 *   existirem no perfil atual.
 * - Controla o Grid visual (GridOverlay) e o encaixe magnético (snap) na grade e no alinhamento
 *   com as outras janelas abertas.
 * - Permite salvar, carregar e excluir múltiplos layouts nomeados dentro do perfil atual.
 */
class RotationManager {
    static SNAP_THRESHOLD := 12

    config := ""
    executor := ""
    onChangeCallback := ""
    onNewWidgetCallback := ""
    onManagePacksCallback := ""
    windows := Map() ; mappingId -> RotationWindow
    groupAnchors := Map() ; groupId -> GroupAnchorWindow
    radialRing := ""
    gridOverlay := ""
    gridEnabled := false
    _overlaysHiddenByTarget := false
    _targetMonitorFn := ""
    _targetMonitorRunning := false
    targetActiveCheckFn := "" ; Hook opcional (targetWin) -> Bool para testes determinísticos
    ownProcessCheckFn := ""   ; Hook opcional () -> Bool para testes determinísticos

    __New(config, executor, onChangeCallback := "", onNewWidgetCallback := "", onManagePacksCallback := "") {
        this.config := config
        this.executor := executor
        this.onChangeCallback := onChangeCallback
        this.onNewWidgetCallback := onNewWidgetCallback
        this.onManagePacksCallback := onManagePacksCallback
        this.gridOverlay := GridOverlay(this.config.GetGridSize())
        if (IsSet(RadialRingWindow))
            this.radialRing := RadialRingWindow(this.config, this.executor, ObjBindMethod(this, "_OnRadialWidgetExecuted"))
    }

    GetRotationMappings() {
        return this.config.FindRotationSyncedMacros()
    }

    GetWindow(mappingId) {
        if (mappingId != "" && this.windows.Has(mappingId))
            return this.windows[mappingId]
        return ""
    }

    IsWindowOpen(mappingId) {
        return (mappingId != "" && this.windows.Has(mappingId) && this.windows[mappingId].IsOpen())
    }

    GetOpenCount() {
        cnt := 0
        for _, w in this.windows {
            if (w.IsOpen())
                cnt += 1
        }
        return cnt
    }

    IsLocked() {
        return this.config.IsRotationLocked()
    }

    SetLocked(locked) {
        this.config.SetRotationLocked(!!locked)
        this._NotifyChanged()
    }

    ToggleLocked() {
        this.SetLocked(!this.IsLocked())
    }

    ; =========================================================================
    ; VISIBILIDADE AUTOMÁTICA CONFORME JANELA ALVO (OCULTA NO ALT+TAB)
    ; =========================================================================
    IsOnlyShowOnTargetWindow() {
        return this.config.IsOnlyShowWidgetsOnTargetWindow()
    }

    SetOnlyShowOnTargetWindow(enabled) {
        this.config.SetOnlyShowWidgetsOnTargetWindow(!!enabled)
        this.CheckTargetVisibility()
        this._NotifyChanged()
    }

    ToggleOnlyShowOnTargetWindow() {
        this.SetOnlyShowOnTargetWindow(!this.IsOnlyShowOnTargetWindow())
    }

    IsOverlaysHiddenByTarget() {
        return this._overlaysHiddenByTarget
    }

    static ShouldDisplayOverlays(targetWindow, onlyOnTarget, isTargetActive, isOwnAppActive) {
        if (!onlyOnTarget)
            return true
        if (Trim(String(targetWindow)) = "")
            return true
        return (!!isTargetActive || !!isOwnAppActive)
    }

    static IsTargetWindowActive(targetWindow) {
        target := Trim(String(targetWindow))
        if (target = "")
            return true
        try {
            if WinActive(target)
                return true
            if !InStr(target, "ahk_") && RegExMatch(target, "i)\.exe$") {
                if WinActive("ahk_exe " target)
                    return true
            }
        }
        return false
    }

    static IsOwnProcessActive() {
        try return !!WinActive("ahk_pid " DllCall("GetCurrentProcessId", "UInt"))
        return false
    }

    StartTargetMonitor(intervalMs := 120) {
        if (!this._targetMonitorFn)
            this._targetMonitorFn := ObjBindMethod(this, "CheckTargetVisibility")
        SetTimer(this._targetMonitorFn, Max(50, Integer(intervalMs)))
        this._targetMonitorRunning := true
        this.CheckTargetVisibility()
    }

    StopTargetMonitor() {
        if (this._targetMonitorFn)
            SetTimer(this._targetMonitorFn, 0)
        this._targetMonitorRunning := false
    }

    CheckTargetVisibility() {
        target := Trim(String(this.config.currentProfile.Get("targetWindow", "")))
        onlyOnTarget := this.config.IsOnlyShowWidgetsOnTargetWindow()
        isTargetActive := this.targetActiveCheckFn
            ? !!this.targetActiveCheckFn.Call(target)
            : RotationManager.IsTargetWindowActive(target)
        isOwnActive := this.ownProcessCheckFn
            ? !!this.ownProcessCheckFn.Call()
            : RotationManager.IsOwnProcessActive()

        shouldShow := RotationManager.ShouldDisplayOverlays(target, onlyOnTarget, isTargetActive, isOwnActive)
        wantHidden := !shouldShow
        if (wantHidden != this._overlaysHiddenByTarget) {
            this._overlaysHiddenByTarget := wantHidden
            this._ApplyTargetHiddenToAll(wantHidden)
        }
        return shouldShow
    }

    _ApplyTargetHiddenToAll(hidden) {
        hidden := !!hidden
        if (hidden && this.radialRing && this.radialRing.IsOpen())
            this.radialRing.Close(false)
        if (this.gridOverlay && this.gridOverlay.IsOpen())
            this.gridOverlay.SetTargetHidden(hidden)
        for _, w in this.windows {
            if (w.IsOpen())
                w.SetTargetHidden(hidden)
        }
        for _, anc in this.groupAnchors {
            if (anc.IsOpen())
                anc.SetTargetHidden(hidden)
        }
        if (!hidden && this.gridEnabled)
            this._RaiseAllWindowsAboveGrid()
    }

    ResetWidgetCooldown(mappingId) {
        if (mappingId = "")
            return
        if (this.executor)
            this.executor.ClearMappingCooldowns(mappingId)
        if (this.windows.Has(mappingId) && this.windows[mappingId].IsOpen())
            this.windows[mappingId].ResetCooldown()
    }

    ResetGroupCooldowns(groupId) {
        if (groupId = "" || !this.config)
            return
        grp := this.config.GetWidgetGroup(groupId)
        if !(grp is Map) || !grp.Has("widgetIds") || !(grp["widgetIds"] is Array)
            return
        for wid in grp["widgetIds"]
            this.ResetWidgetCooldown(wid)
    }

    ResetAllCooldowns() {
        if (this.executor)
            this.executor.ClearCooldowns()
        for _, w in this.windows {
            if (w.IsOpen())
                w.ResetCooldown()
        }
    }

    ; =========================================================================
    ; MENU RADIAL (ESTILO OPIE) E BOTÕES FLUTUANTES DE PASTA
    ; =========================================================================
    OpenRadialForGroup(groupId, mode := "toggle_click", centerX := "", centerY := "") {
        if (!this.radialRing && IsSet(RadialRingWindow))
            this.radialRing := RadialRingWindow(this.config, this.executor, ObjBindMethod(this, "_OnRadialWidgetExecuted"))
        if (!this.radialRing || groupId = "")
            return false
        return this.radialRing.Open(groupId, mode, centerX, centerY)
    }

    CloseRadial(executeSelected := false) {
        if (this.radialRing && this.radialRing.IsOpen())
            this.radialRing.Close(executeSelected)
    }

    ToggleRadialForGroup(groupId, centerX := "", centerY := "") {
        if (this.radialRing && this.radialRing.IsOpen() && this.radialRing.GetCurrentGroupId() = groupId) {
            this.radialRing.Close(false)
            return false
        }
        return this.OpenRadialForGroup(groupId, "toggle_click", centerX, centerY)
    }

    HandleRadialTrigger(groupId, isDown) {
        if (groupId = "")
            return
        rCfg := this.config.GetGroupRadialConfig(groupId)
        mode := rCfg["radialTriggerMode"]
        if (mode = "hold_release") {
            if (isDown)
                this.OpenRadialForGroup(groupId, "hold_release")
            else
                this.CloseRadial(true)
        } else if (isDown) {
            this.ToggleRadialForGroup(groupId)
        }
    }

    _OnRadialWidgetExecuted(mappingId) {
        if (mappingId != "" && this.windows.Has(mappingId) && this.windows[mappingId].IsOpen())
            this.windows[mappingId].Render()
    }

    SyncGroupAnchors() {
        if (!IsSet(GroupAnchorWindow))
            return
        wantIds := Map()
        col := 0
        for grp in this.config.ListWidgetGroups() {
            if !(grp is Map)
                continue
            gid := grp.Get("id", "")
            if (gid = "")
                continue
            rCfg := this.config.GetGroupRadialConfig(gid)
            if (rCfg["radialEnabled"]) {
                wantIds[gid] := true
                if (!this.groupAnchors.Has(gid)) {
                    anc := GroupAnchorWindow(
                        this.config,
                        gid,
                        ObjBindMethod(this, "ToggleRadialForGroup"),
                        ObjBindMethod(this, "ResetGroupCooldowns"),
                        ObjBindMethod(this, "_OnGroupAnchorClosed"),
                        ObjBindMethod(this, "SetLocked", true)
                    )
                    anc.SetGridHooks(
                        ObjBindMethod(this, "_OnWindowSnapRequest"),
                        ObjBindMethod(this, "ToggleGrid"),
                        ObjBindMethod(this, "IsGridEnabled")
                    )
                    this.groupAnchors[gid] := anc
                    if (this._overlaysHiddenByTarget)
                        anc.SetTargetHidden(true)
                    anc.Show(120 + (col * 80), 120)
                } else {
                    this.groupAnchors[gid].SetTargetHidden(this._overlaysHiddenByTarget)
                    this.groupAnchors[gid].SyncFromConfig()
                }
                col += 1
            }
        }
        toRemove := []
        for gid, anc in this.groupAnchors {
            if (!wantIds.Has(gid))
                toRemove.Push(gid)
        }
        for gid in toRemove {
            anc := this.groupAnchors[gid]
            this.groupAnchors.Delete(gid)
            if (anc.IsOpen())
                anc.Close()
        }
    }

    _OnGroupAnchorClosed(groupId) {
        if (this.groupAnchors.Has(groupId))
            this.groupAnchors.Delete(groupId)
        this._NotifyChanged()
    }

    ; =========================================================================
    ; GRID DE ALINHAMENTO E SNAP MAGNÉTICO
    ; =========================================================================
    IsGridEnabled() {
        return this.gridEnabled
    }

    SetGridEnabled(enabled) {
        this.gridEnabled := !!enabled
        if (this.gridEnabled) {
            if (!this.gridOverlay)
                this.gridOverlay := GridOverlay(this.config.GetGridSize())
            this.gridOverlay.SetTargetHidden(this._overlaysHiddenByTarget)
            this.gridOverlay.Show(this.config.GetGridSize())
            if (!this._overlaysHiddenByTarget)
                this._RaiseAllWindowsAboveGrid()
        } else if (this.gridOverlay && this.gridOverlay.IsOpen()) {
            this.gridOverlay.Close()
        }
        this._NotifyChanged()
    }

    ToggleGrid() {
        this.SetGridEnabled(!this.gridEnabled)
    }

    _RaiseAllWindowsAboveGrid() {
        for _, w in this.windows {
            if (w.IsOpen())
                try WinSetAlwaysOnTop(1, w.gui.Hwnd)
        }
    }

    _OnWindowSnapRequest(movingId, rawX, rawY, w, h) {
        if (!this.gridEnabled)
            return ""
        sibs := []
        for mid, win in this.windows {
            if (mid != movingId && win.IsOpen())
                sibs.Push(win.GetBounds())
        }
        return RotationManager.ComputeSnappedPos(rawX, rawY, w, h, sibs, this.config.GetGridSize(), RotationManager.SNAP_THRESHOLD)
    }

    /**
     * Calcula posição com encaixe magnético:
     *  - Prioridade 1: alinha bordas/centros ou encosta nas janelas vizinhas dentro de `threshold` px.
     *  - Prioridade 2: encaixa o eixo não alinhado na linha mais próxima da grade (`gridSize`).
     */
    static ComputeSnappedPos(rawX, rawY, w, h, siblingRects, gridSize := 20, threshold := 12) {
        gs := Max(1, Integer(gridSize))
        th := Max(0, Integer(threshold))

        bestX := rawX
        bestDistX := th + 1
        bestY := rawY
        bestDistY := th + 1

        if (siblingRects is Array) {
            for s in siblingRects {
                ; Candidatos no eixo X (esquerda=esquerda, direita=direita, centro=centro, lado a lado)
                candX := [
                    s.x,
                    s.x + s.w - w,
                    Round(s.x + (s.w - w) / 2.0),
                    s.x + s.w,
                    s.x - w
                ]
                for cx in candX {
                    d := Abs(rawX - cx)
                    if (d < bestDistX) {
                        bestDistX := d
                        bestX := cx
                    }
                }

                ; Candidatos no eixo Y (topo=topo, base=base, centro=centro, acima/abaixo)
                candY := [
                    s.y,
                    s.y + s.h - h,
                    Round(s.y + (s.h - h) / 2.0),
                    s.y + s.h,
                    s.y - h
                ]
                for cy in candY {
                    d := Abs(rawY - cy)
                    if (d < bestDistY) {
                        bestDistY := d
                        bestY := cy
                    }
                }
            }
        }

        outX := (bestDistX <= th) ? bestX : (Round(rawX / gs) * gs)
        outY := (bestDistY <= th) ? bestY : (Round(rawY / gs) * gs)
        return { x: Integer(outX), y: Integer(outY) }
    }

    /**
     * Alinha imediatamente todas as janelas de rotação abertas na grade e nos eixos umas das outras.
     */
    AlignAllWindows() {
        gs := this.config.GetGridSize()
        alignTh := Max(RotationManager.SNAP_THRESHOLD, gs)

        openList := []
        for mid, w in this.windows {
            if (w.IsOpen())
                openList.Push({ id: mid, win: w, bounds: w.GetBounds() })
        }
        if (openList.Length = 0)
            return

        placed := []
        for item in openList {
            b := item.bounds
            snapped := RotationManager.ComputeSnappedPos(b.x, b.y, b.w, b.h, placed, gs, alignTh)
            item.win.MoveTo(snapped.x, snapped.y, true)
            placed.Push({ x: snapped.x, y: snapped.y, w: b.w, h: b.h })
        }
    }

    ; =========================================================================
    ; ABERTURA E CONTROLE DE JANELAS
    ; =========================================================================
    OpenWindow(mappingId, defaultX := "", defaultY := "", autoPromote := false) {
        if (mappingId = "")
            return false
        m := this.config.FindMappingById(mappingId)
        if !(m is Map)
            return false
        if (autoPromote && !ConfigManager.IsRotationSyncedMacro(m)) {
            if (RotationManager._CanPromoteToWidget(m)) {
                m["action"]["syncRotation"] := 1
                this.config.SaveProfile()
            }
        }
        if !ConfigManager.IsRotationSyncedMacro(m)
            return false
        steps := ConfigManager.GetWidgetItems(m)
        if (steps.Length = 0)
            return false

        if (this.windows.Has(mappingId)) {
            w := this.windows[mappingId]
            w.SetTargetHidden(this._overlaysHiddenByTarget)
            w.Show(defaultX, defaultY)
            this._NotifyChanged()
            return true
        }

        w := RotationWindow(
            this.config,
            mappingId,
            this.executor,
            ObjBindMethod(this, "_OnWindowClosed"),
            ObjBindMethod(this, "SetLocked", true)
        )
        w.SetGridHooks(
            ObjBindMethod(this, "_OnWindowSnapRequest"),
            ObjBindMethod(this, "ToggleGrid"),
            ObjBindMethod(this, "IsGridEnabled")
        )
        w.SetGroupDragHook(
            ObjBindMethod(this, "_OnWindowDragDelta"),
            ObjBindMethod(this, "ToggleGroupDragTogether")
        )
        this.windows[mappingId] := w
        if (this._overlaysHiddenByTarget)
            w.SetTargetHidden(true)
        w.Show(defaultX, defaultY)
        this._NotifyChanged()
        return true
    }

    static _CanPromoteToWidget(mapping) {
        if !(mapping is Map) || !mapping.Has("action") || !(mapping["action"] is Map)
            return false
        act := mapping["action"]
        t := act.Get("type", "key")
        if (t = "macro")
            return (act.Get("triggerMode", "") = "step_cycle" && ConfigManager.GetActionableSteps(act.Get("steps", [])).Length > 0)
        return (t = "key" || t = "combo" || t = "mouse")
    }

    CloseWindow(mappingId) {
        if (mappingId = "" || !this.windows.Has(mappingId))
            return false
        w := this.windows[mappingId]
        this.windows.Delete(mappingId)
        w.onCloseCallback := "" ; Evita reentrância no callback
        if (w.IsOpen())
            w.Close()
        this._NotifyChanged()
        return true
    }

    ToggleWindow(mappingId, persistStandalone := true) {
        if (this.IsWindowOpen(mappingId)) {
            ok := this.CloseWindow(mappingId)
            if (ok && persistStandalone && this.config.FindWidgetGroupId(mappingId) = "")
                this.config.SetWidgetVisible(mappingId, false)
            return ok
        }
        ok := this.OpenWindow(mappingId, "", "", true)
        if (ok && persistStandalone && this.config.FindWidgetGroupId(mappingId) = "")
            this.config.SetWidgetVisible(mappingId, true)
        return ok
    }

    OpenAll() {
        list := this.GetRotationMappings()
        if (list.Length = 0)
            return 0

        opened := 0
        col := 0
        row := 0
        maxX := Max(400, A_ScreenWidth - 140)
        for m in list {
            mid := m.Get("id", "")
            defX := 80 + (col * 100)
            defY := 80 + (row * 120)
            if (defX > maxX) {
                col := 0
                row += 1
                defX := 80
                defY := 80 + (row * 120)
            }
            if (this.OpenWindow(mid, defX, defY)) {
                opened += 1
                col += 1
            }
        }
        return opened
    }

    CloseAll(keepGrid := false) {
        ids := []
        for mid, _ in this.windows
            ids.Push(mid)
        for mid in ids {
            w := this.windows[mid]
            this.windows.Delete(mid)
            w.onCloseCallback := ""
            if (w.IsOpen())
                w.Close()
        }
        if (this.radialRing && this.radialRing.IsOpen())
            this.radialRing.Close(false)
        ancIds := []
        for gid, _ in this.groupAnchors
            ancIds.Push(gid)
        for gid in ancIds {
            anc := this.groupAnchors[gid]
            this.groupAnchors.Delete(gid)
            if (anc.IsOpen())
                anc.Close()
        }
        if (!keepGrid) {
            this.gridEnabled := false
            if (this.gridOverlay && this.gridOverlay.IsOpen())
                this.gridOverlay.Close()
        }
        this._NotifyChanged()
    }

    PersistAllOpenPositions() {
        for _, win in this.windows {
            if (win.IsOpen())
                try win._SaveWindowPos()
        }
        for _, anc in this.groupAnchors {
            if (anc.IsOpen()) {
                b := anc.GetBounds()
                this.config.SetRotationWindowPos(anc._PosKey(), b.x, b.y)
            }
        }
    }

    OnMacroStepExecuted(mappingId, executedStepIdx) {
        if (mappingId != "" && this.windows.Has(mappingId)) {
            w := this.windows[mappingId]
            if (w.IsOpen())
                return w.OnMacroStepExecuted(mappingId, executedStepIdx)
        }
        return false
    }

    SyncAllFromConfig() {
        toClose := []
        for mid, w in this.windows {
            m := this.config.FindMappingById(mid)
            if (!ConfigManager.IsRotationSyncedMacro(m)) {
                toClose.Push(mid)
                continue
            }
            steps := ConfigManager.GetWidgetItems(m)
            if (steps.Length = 0) {
                toClose.Push(mid)
                continue
            }
            w.SyncFromConfig()
        }
        for mid in toClose
            this.CloseWindow(mid)
        this.SyncGroupAnchors()
    }

    ; =========================================================================
    ; LAYOUTS SALVOS
    ; =========================================================================
    SaveCurrentLayout(name) {
        clean := Trim(String(name))
        if (clean = "")
            return false

        winMap := Map()
        for m in this.GetRotationMappings() {
            mid := m.Get("id", "")
            if (mid = "")
                continue
            isOpen := this.IsWindowOpen(mid)
            x := 80
            y := 80
            if (isOpen) {
                b := this.windows[mid].GetBounds()
                x := b.x
                y := b.y
            } else {
                saved := this.config.GetRotationWindowPos(mid)
                if (saved is Map) {
                    x := saved["x"]
                    y := saved["y"]
                }
            }
            act := m["action"]
            winMap[mid] := Map(
                "x", Integer(x),
                "y", Integer(y),
                "orientation", act.Get("rotationOrientation", "vertical"),
                "circleSize", Max(22, Min(100, Integer(act.Get("rotationCircleSize", 50)))),
                "widgetShape", ConfigManager.NormalizeShape(act.Get("widgetShape", "circle")),
                "open", isOpen ? 1 : 0
            )
        }

        ok := this.config.SaveRotationLayout(clean, Map("windows", winMap))
        if (ok)
            this._NotifyChanged()
        return ok
    }

    LoadLayout(name) {
        lay := this.config.GetRotationLayout(name)
        if !(lay is Map) || !lay.Has("windows") || !(lay["windows"] is Map)
            return false

        winMap := lay["windows"]
        this.CloseAll(true)

        for mid, info in winMap {
            if !(info is Map)
                continue
            m := this.config.FindMappingById(mid)
            if !ConfigManager.IsRotationSyncedMacro(m)
                continue
            if (info.Has("orientation"))
                m["action"]["rotationOrientation"] := (StrLower(info["orientation"]) = "horizontal") ? "horizontal" : "vertical"
            if (info.Has("circleSize"))
                m["action"]["rotationCircleSize"] := Max(22, Min(100, Integer(info["circleSize"])))
            if (info.Has("widgetShape"))
                m["action"]["widgetShape"] := ConfigManager.NormalizeShape(info["widgetShape"])
            if (info.Has("x") && info.Has("y"))
                this.config.SetRotationWindowPos(mid, Integer(info["x"]), Integer(info["y"]))
        }

        this.config.SetActiveRotationLayoutName(name)

        for mid, info in winMap {
            if !(info is Map)
                continue
            if (info.Get("open", 1)) {
                x := info.Has("x") ? Integer(info["x"]) : ""
                y := info.Has("y") ? Integer(info["y"]) : ""
                this.OpenWindow(mid, x, y)
            }
        }

        if (this.gridEnabled)
            this._RaiseAllWindowsAboveGrid()

        this._NotifyChanged()
        return true
    }

    DeleteLayout(name) {
        ok := this.config.DeleteRotationLayout(name)
        if (ok)
            this._NotifyChanged()
        return ok
    }

    PromptSaveLayout() {
        cur := this.config.GetActiveRotationLayoutName()
        ib := InputBox("Digite um nome para salvar o layout atual das rotações (ex: Hunt, Boss, Compacto):", "Salvar Layout de Rotação", "w380 h135", cur)
        if (ib.Result != "OK")
            return
        name := Trim(ib.Value)
        if (name = "") {
            MsgBox("Informe um nome válido para o layout.", "Layouts", "Icon!")
            return
        }
        this.SaveCurrentLayout(name)
    }

    PromptDeleteLayout(name) {
        res := MsgBox("Deseja excluir o layout salvo '" name "'?", "Excluir Layout", "YesNo Icon?")
        if (res = "Yes")
            this.DeleteLayout(name)
    }

    ; =========================================================================
    ; GRUPOS HIERÁRQUICOS DE WIDGETS (ESTILO WEAKAURAS)
    ; =========================================================================
    OpenGroup(groupId, replaceExisting := false) {
        grp := this.config.GetWidgetGroup(groupId)
        if !(grp is Map)
            return 0
        ids := grp.Get("widgetIds", [])
        if !(ids is Array)
            return 0

        targetSet := Map()
        for wid in ids
            targetSet[wid] := true

        if (replaceExisting) {
            toClose := []
            for mid, _ in this.windows {
                if !targetSet.Has(mid)
                    toClose.Push(mid)
            }
            for mid in toClose
                this.CloseWindow(mid)
            for other in this.config.ListWidgetGroups() {
                if (other is Map && other["id"] != groupId && other.Get("visible", 0))
                    this.config.SetGroupVisible(other["id"], false)
            }
        }

        opened := 0
        col := 0
        row := 0
        maxX := Max(400, A_ScreenWidth - 140)
        for wid in ids {
            if (this.IsWindowOpen(wid)) {
                opened += 1
                col += 1
                continue
            }
            defX := 80 + (col * 100)
            defY := 80 + (row * 120)
            if (defX > maxX) {
                col := 0
                row += 1
                defX := 80
                defY := 80 + (row * 120)
            }
            if (this.OpenWindow(wid, defX, defY, true)) {
                opened += 1
                col += 1
            }
        }

        this.config.SetGroupVisible(groupId, true)
        if (this.gridEnabled)
            this._RaiseAllWindowsAboveGrid()
        this._NotifyChanged()
        return opened
    }

    CloseGroup(groupId) {
        grp := this.config.GetWidgetGroup(groupId)
        if !(grp is Map)
            return 0
        ids := grp.Get("widgetIds", [])
        closed := 0
        if (ids is Array) {
            for wid in ids {
                if (this.CloseWindow(wid))
                    closed += 1
            }
        }
        this.config.SetGroupVisible(groupId, false)
        this._NotifyChanged()
        return closed
    }

    ToggleGroupVisible(groupId) {
        grp := this.config.GetWidgetGroup(groupId)
        if !(grp is Map)
            return false
        if (grp.Get("visible", 0)) {
            this.CloseGroup(groupId)
            return false
        }
        this.OpenGroup(groupId, false)
        return true
    }

    SetGroupScale(groupId, scalePct) {
        if !this.config.SetGroupScale(groupId, scalePct)
            return false
        grp := this.config.GetWidgetGroup(groupId)
        if (grp is Map && grp.Has("widgetIds") && grp["widgetIds"] is Array) {
            for wid in grp["widgetIds"] {
                if (this.IsWindowOpen(wid))
                    this.windows[wid].Render()
            }
        }
        this._NotifyChanged()
        return true
    }

    MoveGroupByDelta(groupId, dx, dy, persist := true, skipMappingId := "") {
        grp := this.config.GetWidgetGroup(groupId)
        if !(grp is Map)
            return 0
        ids := grp.Get("widgetIds", [])
        if !(ids is Array)
            return 0

        moved := 0
        for wid in ids {
            if (wid = skipMappingId)
                continue
            if (this.IsWindowOpen(wid)) {
                w := this.windows[wid]
                b := w.GetBounds()
                w.MoveTo(b.x + Integer(dx), b.y + Integer(dy), persist)
                moved += 1
            } else if (persist) {
                pos := this.config.GetRotationWindowPos(wid)
                if (pos is Map)
                    this.config.SetRotationWindowPos(wid, pos["x"] + Integer(dx), pos["y"] + Integer(dy))
            }
        }
        return moved
    }

    AlignGroupToGrid(groupId) {
        grp := this.config.GetWidgetGroup(groupId)
        if !(grp is Map)
            return 0
        ids := grp.Get("widgetIds", [])
        if !(ids is Array)
            return 0

        gs := this.config.GetGridSize()
        alignTh := Max(RotationManager.SNAP_THRESHOLD, gs)
        placed := []
        aligned := 0
        for wid in ids {
            if (!this.IsWindowOpen(wid))
                continue
            w := this.windows[wid]
            b := w.GetBounds()
            snapped := RotationManager.ComputeSnappedPos(b.x, b.y, b.w, b.h, placed, gs, alignTh)
            w.MoveTo(snapped.x, snapped.y, true)
            placed.Push({ x: snapped.x, y: snapped.y, w: b.w, h: b.h })
            aligned += 1
        }
        return aligned
    }

    RestoreVisibleWidgets() {
        restored := 0
        ; 1) Reabre todos os grupos marcados como visible=1
        for grp in this.config.ListWidgetGroups() {
            if (grp is Map && grp.Get("visible", 0)) {
                ids := grp.Get("widgetIds", [])
                if (ids is Array) {
                    col := 0
                    for wid in ids {
                        if (!this.IsWindowOpen(wid) && this.OpenWindow(wid, 80 + (col * 90), 80, false)) {
                            restored += 1
                            col += 1
                        }
                    }
                }
            }
        }
        ; 2) Reabre widgets soltos (sem grupo) marcados como widgetVisible=1
        col2 := 0
        for m in this.config.GetMappings() {
            if !(m is Map)
                continue
            mid := m.Get("id", "")
            if (mid = "" || this.config.FindWidgetGroupId(mid) != "")
                continue
            if (m.Get("widgetVisible", 0) && !this.IsWindowOpen(mid)) {
                if (this.OpenWindow(mid, 80 + (col2 * 90), 200, false)) {
                    restored += 1
                    col2 += 1
                }
            }
        }
        ; 3) Reabre botões flutuantes de Pastas com Menu Radial (OPie) ativado
        this.SyncGroupAnchors()
        return restored
    }

    static ShouldMoveGroupTogether(dragTogether, invertModifier := false) {
        return (!!dragTogether != !!invertModifier)
    }

    _OnWindowDragDelta(mappingId, dx, dy, isFinal, invertModifier := false) {
        gid := this.config.FindWidgetGroupId(mappingId)
        if (gid = "")
            return
        grp := this.config.GetWidgetGroup(gid)
        if !(grp is Map)
            return
        if (!RotationManager.ShouldMoveGroupTogether(grp.Get("dragTogether", 1), invertModifier))
            return
        this.MoveGroupByDelta(gid, dx, dy, isFinal, mappingId)
    }

    ToggleGroupDragTogether(groupId) {
        grp := this.config.GetWidgetGroup(groupId)
        if !(grp is Map)
            return false
        newVal := !grp.Get("dragTogether", 1)
        this.config.SetGroupDragTogether(groupId, newVal)
        this._NotifyChanged()
        return newVal
    }

    ; =========================================================================
    ; PACOTES (PASTAS) DE WIDGETS
    ; =========================================================================
    OpenPack(name, replaceExisting := true) {
        ids := this.config.GetWidgetPack(name)
        if !(ids is Array)
            return false

        targetSet := Map()
        orderedValid := []
        for id in ids {
            m := this.config.FindMappingById(id)
            if (ConfigManager.IsRotationSyncedMacro(m) && ConfigManager.GetWidgetItems(m).Length > 0) {
                if !targetSet.Has(id) {
                    targetSet[id] := true
                    orderedValid.Push(id)
                }
            }
        }

        if (replaceExisting) {
            toClose := []
            for mid, w in this.windows {
                if (!targetSet.Has(mid))
                    toClose.Push(mid)
            }
            for mid in toClose {
                w := this.windows[mid]
                this.windows.Delete(mid)
                w.onCloseCallback := ""
                if (w.IsOpen())
                    w.Close()
            }
            this.config.SetActiveWidgetPackName(name)
        }

        col := 0
        row := 0
        maxX := Max(400, A_ScreenWidth - 140)
        for id in orderedValid {
            if (this.IsWindowOpen(id)) {
                col += 1
                continue
            }
            defX := 80 + (col * 100)
            defY := 80 + (row * 120)
            if (defX > maxX) {
                col := 0
                row += 1
                defX := 80
                defY := 80 + (row * 120)
            }
            this.OpenWindow(id, defX, defY)
            col += 1
        }

        if (this.gridEnabled)
            this._RaiseAllWindowsAboveGrid()

        this._NotifyChanged()
        return true
    }

    ClosePack(name) {
        ids := this.config.GetWidgetPack(name)
        if !(ids is Array)
            return false

        for id in ids {
            if (this.windows.Has(id)) {
                w := this.windows[id]
                this.windows.Delete(id)
                w.onCloseCallback := ""
                if (w.IsOpen())
                    w.Close()
            }
        }

        if (this.config.GetActiveWidgetPackName() = name)
            this.config.SetActiveWidgetPackName("")

        this._NotifyChanged()
        return true
    }

    ; =========================================================================
    ; SUBMENU "WIDGETS"
    ; =========================================================================
    BuildMenu(menuObj) {
        try menuObj.Delete()

        list := this.GetRotationMappings()
        openCnt := this.GetOpenCount()
        packs := this.config.ListWidgetPacks()
        activePack := this.config.GetActiveWidgetPackName()

        if (this.onNewWidgetCallback) {
            menuObj.Add("+ Novo Widget (Tela / Teclado)...", (*) => this.onNewWidgetCallback.Call())
            menuObj.Add()
        }

        ; Pacotes diretos para troca em 1 clique
        if (packs.Length > 0) {
            for pName in packs {
                pIds := this.config.GetWidgetPack(pName)
                pCnt := (pIds is Array) ? pIds.Length : 0
                pLabel := "📁 " pName " (" pCnt ")"
                captured := pName
                menuObj.Add(pLabel, ((n, *) => this.OpenPack(n, true)).Bind(captured))
                if (pName = activePack)
                    menuObj.Check(pLabel)
            }
        }

        ; Submenu Pacotes de Widgets (Gerenciar, Abrir junto / Somar, Fechar pacote)
        packsMenu := Menu()
        if (this.onManagePacksCallback)
            packsMenu.Add("Gerenciar pacotes / pastas...", (*) => this.onManagePacksCallback.Call())
        if (packs.Length > 0) {
            if (this.onManagePacksCallback)
                packsMenu.Add()
            addMenu := Menu()
            closeMenu := Menu()
            for pName in packs {
                capturedAdd := pName
                addMenu.Add(pName, ((n, *) => this.OpenPack(n, false)).Bind(capturedAdd))
                capturedClose := pName
                closeMenu.Add(pName, ((n, *) => this.ClosePack(n)).Bind(capturedClose))
            }
            packsMenu.Add("Abrir junto (somar)", addMenu)
            packsMenu.Add("Fechar pacote", closeMenu)
        } else if (!this.onManagePacksCallback) {
            packsMenu.Add("(Nenhum pacote criado)", (*) => "")
            packsMenu.Disable("(Nenhum pacote criado)")
        }
        menuObj.Add("Pacotes de Widgets", packsMenu)

        menuObj.Add()

        lblOpenAll := "Abrir todos os widgets (" list.Length ")"
        menuObj.Add(lblOpenAll, (*) => this.OpenAll())
        if (list.Length = 0)
            menuObj.Disable(lblOpenAll)

        lblCloseAll := "Fechar todos os widgets"
        menuObj.Add(lblCloseAll, (*) => this.CloseAll())
        if (openCnt = 0 && !this.gridEnabled)
            menuObj.Disable(lblCloseAll)

        lblLock := "Bloquear widgets (somente clique)"
        menuObj.Add(lblLock, (*) => this.ToggleLocked())
        if (this.IsLocked())
            menuObj.Check(lblLock)

        lblOnlyTarget := "Exibir widgets só na janela alvo"
        menuObj.Add(lblOnlyTarget, (*) => this.ToggleOnlyShowOnTargetWindow())
        if (this.IsOnlyShowOnTargetWindow())
            menuObj.Check(lblOnlyTarget)

        menuObj.Add()

        ; Grid e Alinhamento
        lblGrid := "Grid de alinhamento (" this.config.GetGridSize() "px)"
        menuObj.Add(lblGrid, (*) => this.ToggleGrid())
        if (this.IsGridEnabled())
            menuObj.Check(lblGrid)

        lblAlign := "Alinhar widgets agora"
        menuObj.Add(lblAlign, (*) => this.AlignAllWindows())
        if (openCnt = 0)
            menuObj.Disable(lblAlign)

        ; Submenu de Layouts salvos
        layMenu := Menu()
        layMenu.Add("Salvar layout atual...", (*) => this.PromptSaveLayout())
        layouts := this.config.ListRotationLayouts()
        activeLay := this.config.GetActiveRotationLayoutName()
        if (layouts.Length > 0) {
            layMenu.Add()
            for layName in layouts {
                captured := layName
                layMenu.Add(layName, ((n, *) => this.LoadLayout(n)).Bind(captured))
                if (layName = activeLay)
                    layMenu.Check(layName)
            }
            layMenu.Add()
            delMenu := Menu()
            for layName in layouts {
                capturedDel := layName
                delMenu.Add(layName, ((n, *) => this.PromptDeleteLayout(n)).Bind(capturedDel))
            }
            layMenu.Add("Excluir layout", delMenu)
        }
        menuObj.Add("Layouts salvos", layMenu)

        menuObj.Add()

        ; Submenu de Widgets individuais (mantém o menu principal enxuto mesmo com muitos widgets)
        indivMenu := Menu()
        if (list.Length = 0) {
            hint := "(Nenhum widget ativo — marque 'Exibir como Widget' ou clique em '+ Novo Widget')"
            indivMenu.Add(hint, (*) => "")
            indivMenu.Disable(hint)
        } else {
            for idx, m in list {
                mid := m.Get("id", "")
                items := ConfigManager.GetWidgetItems(m)
                suffix := (items.Length = 1) ? "1 item" : (items.Length " itens")
                itemLabel := idx ". " m.Get("name", "Widget") "  (" suffix ")"
                capturedId := mid
                indivMenu.Add(itemLabel, ((id, *) => this.ToggleWindow(id)).Bind(capturedId))
                if (this.IsWindowOpen(mid))
                    indivMenu.Check(itemLabel)
            }
        }
        menuObj.Add("Widgets individuais (" list.Length ")", indivMenu)
    }

    _OnWindowClosed(mappingId) {
        if (mappingId != "" && this.windows.Has(mappingId))
            this.windows.Delete(mappingId)
        this._NotifyChanged()
    }

    _NotifyChanged() {
        if (this.onChangeCallback)
            try this.onChangeCallback.Call()
    }
}
