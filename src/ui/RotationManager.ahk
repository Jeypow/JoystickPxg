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
    windows := Map() ; mappingId -> RotationWindow
    gridOverlay := ""
    gridEnabled := false

    __New(config, executor, onChangeCallback := "", onNewWidgetCallback := "") {
        this.config := config
        this.executor := executor
        this.onChangeCallback := onChangeCallback
        this.onNewWidgetCallback := onNewWidgetCallback
        this.gridOverlay := GridOverlay(this.config.GetGridSize())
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
            this.gridOverlay.Show(this.config.GetGridSize())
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
    OpenWindow(mappingId, defaultX := "", defaultY := "") {
        if (mappingId = "")
            return false
        m := this.config.FindMappingById(mappingId)
        if !ConfigManager.IsRotationSyncedMacro(m)
            return false
        steps := ConfigManager.GetWidgetItems(m)
        if (steps.Length = 0)
            return false

        if (this.windows.Has(mappingId)) {
            w := this.windows[mappingId]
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
        this.windows[mappingId] := w
        w.Show(defaultX, defaultY)
        this._NotifyChanged()
        return true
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

    ToggleWindow(mappingId) {
        if (this.IsWindowOpen(mappingId))
            return this.CloseWindow(mappingId)
        return this.OpenWindow(mappingId)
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
        if (!keepGrid) {
            this.gridEnabled := false
            if (this.gridOverlay && this.gridOverlay.IsOpen())
                this.gridOverlay.Close()
        }
        this._NotifyChanged()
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
    ; SUBMENU "WIDGETS"
    ; =========================================================================
    BuildMenu(menuObj) {
        try menuObj.Delete()

        list := this.GetRotationMappings()
        openCnt := this.GetOpenCount()

        if (this.onNewWidgetCallback) {
            menuObj.Add("+ Novo Widget (Tela / Teclado)...", (*) => this.onNewWidgetCallback.Call())
            menuObj.Add()
        }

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

        if (list.Length = 0) {
            hint := "(Nenhum widget ativo — marque 'Exibir como Widget' ou clique em '+ Novo Widget')"
            menuObj.Add(hint, (*) => "")
            menuObj.Disable(hint)
            return
        }

        for idx, m in list {
            mid := m.Get("id", "")
            items := ConfigManager.GetWidgetItems(m)
            suffix := (items.Length = 1) ? "1 item" : (items.Length " itens")
            itemLabel := idx ". " m.Get("name", "Widget") "  (" suffix ")"
            capturedId := mid
            menuObj.Add(itemLabel, ((id, *) => this.ToggleWindow(id)).Bind(capturedId))
            if (this.IsWindowOpen(mid))
                menuObj.Check(itemLabel)
        }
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
