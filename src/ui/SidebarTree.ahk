#Requires AutoHotkey v2.0

/**
 * Barra lateral estilo WeakAuras com busca, botões rápidos (+ Grupo / + Widget / + Controle),
 * TreeView de Grupos expansíveis + Widgets Sem Grupo, ícones customizáveis (padrão pasta simples
 * e círculo simples) e Drag-and-Drop real de widgets para dentro/fora de grupos.
 */
class SidebarTree {
    parentGui := ""
    config := ""
    rotationMgr := ""
    executor := ""
    callbacks := Map()

    edtSearch := ""
    btnClearSearch := ""
    btnNewGroup := ""
    btnNewWidget := ""
    btnDetectCtrl := ""
    tv := ""
    lblHint := ""

    _himl := 0
    _filterText := ""
    _suppressEvents := false
    _itemMeta := Map()       ; tvItemId -> { type, id }
    _groupNodeById := Map()  ; groupId -> tvItemId
    _widgetNodeById := Map() ; mappingId -> tvItemId
    _ungroupedRootId := 0
    _pressedIds := Map()

    ; Estado de Drag-and-Drop
    _dragging := false
    _dragWidgetId := ""
    _dragSourceNode := 0
    _fnNotify := ""
    _fnMouseMove := ""
    _fnLButtonUp := ""
    _fnKeyDown := ""
    _fnRButtonDown := ""

    __New(parentGui, config, rotationMgr, executor, callbacks := "") {
        this.parentGui := parentGui
        this.config := config
        this.rotationMgr := rotationMgr
        this.executor := executor
        this.callbacks := (callbacks is Map) ? callbacks : Map()
        this._BuildControls()
        this._RegisterDragHandlers()
    }

    _BuildControls() {
        g := this.parentGui
        g.SetFont("s9 c" ThemeHelper.COLOR_TEXT, "Segoe UI")

        this.edtSearch := g.AddEdit("x12 y82 w246 h24 Background" ThemeHelper.COLOR_SURFACE " c" ThemeHelper.COLOR_TEXT)
        try DllCall("SendMessage", "Ptr", this.edtSearch.Hwnd, "UInt", 0x1501, "Ptr", 1, "WStr", "Buscar widget, tecla ou grupo...") ; EM_SETCUEBANNER
        this.edtSearch.OnEvent("Change", (*) => this._OnSearchChanged())
        ThemeHelper.ApplyDarkControl(this.edtSearch)

        this.btnClearSearch := g.AddButton("x262 y82 w26 h24", "✕")
        this.btnClearSearch.OnEvent("Click", (*) => this.SetFilter(""))
        ThemeHelper.ApplyDarkButton(this.btnClearSearch)

        this.btnNewGroup := g.AddButton("x12 y112 w88 h26", "+ Grupo")
        this.btnNewGroup.OnEvent("Click", (*) => this._InvokeCallback("onNewGroup"))
        ThemeHelper.ApplyDarkButton(this.btnNewGroup)

        this.btnNewWidget := g.AddButton("x104 y112 w88 h26", "+ Widget")
        this.btnNewWidget.OnEvent("Click", (*) => this._InvokeCallback("onNewWidget"))
        ThemeHelper.ApplyDarkButton(this.btnNewWidget)

        this.btnDetectCtrl := g.AddButton("x196 y112 w92 h26", "+ Controle")
        this.btnDetectCtrl.OnEvent("Click", (*) => this._InvokeCallback("onDetectControl"))
        ThemeHelper.ApplyDarkButton(this.btnDetectCtrl)

        this.tv := g.AddTreeView("x12 y144 w276 h442 Background" ThemeHelper.COLOR_BG " c" ThemeHelper.COLOR_TEXT " -Lines +Buttons +0x0020")
        ThemeHelper.ApplyDarkControl(this.tv)
        try SendMessage(0x111B, 26, 0, this.tv.Hwnd) ; TVM_SETITEMHEIGHT = 26px

        this.tv.OnEvent("ItemSelect", (ctrl, item) => this._OnItemSelect(item))
        this.tv.OnEvent("DoubleClick", (ctrl, item) => this._OnDoubleClick(item))
        this.tv.OnEvent("ItemExpand", (ctrl, item, isExpanded) => this._OnItemExpand(item, isExpanded))
        this.tv.OnEvent("ContextMenu", (ctrl, item, isRightClick, x, y) => this._OnContextMenu(item, x, y))

        g.SetFont("s8 c" ThemeHelper.COLOR_MUTED, "Segoe UI")
        this.lblHint := g.AddText("x12 y590 w276 h18", "Arraste widgets p/ grupos • Duplo clique: exibir/ocultar")
        g.SetFont("s9 c" ThemeHelper.COLOR_TEXT, "Segoe UI")
    }

    Resize(x, y, w, h) {
        w := Max(210, Integer(w))
        h := Max(240, Integer(h))
        this.edtSearch.Move(x, y, w - 30, 24)
        this.btnClearSearch.Move(x + w - 26, y, 26, 24)

        btnW := Integer((w - 8) / 3)
        this.btnNewGroup.Move(x, y + 30, btnW, 26)
        this.btnNewWidget.Move(x + btnW + 4, y + 30, btnW, 26)
        this.btnDetectCtrl.Move(x + (btnW + 4) * 2, y + 30, w - (btnW + 4) * 2, 26)

        tvH := Max(120, h - 84)
        this.tv.Move(x, y + 62, w, tvH)
        this.lblHint.Move(x, y + 62 + tvH + 4, w, 18)
    }

    SetFilter(text) {
        clean := Trim(String(text))
        if (this.edtSearch.Value != clean)
            this.edtSearch.Value := clean
        this._filterText := StrLower(clean)
        this.Refresh(true)
    }

    GetSelection() {
        selId := this.tv.GetSelection()
        if (selId && this._itemMeta.Has(selId))
            return this._itemMeta[selId]
        return { type: "", id: "" }
    }

    SelectItem(type, id) {
        targetNode := 0
        if (type = "group" && this._groupNodeById.Has(id))
            targetNode := this._groupNodeById[id]
        else if (type = "widget" && this._widgetNodeById.Has(id))
            targetNode := this._widgetNodeById[id]
        else if (type = "ungrouped" && this._ungroupedRootId)
            targetNode := this._ungroupedRootId

        if (targetNode) {
            this.tv.Modify(targetNode, "Select Vis")
            return true
        }
        return false
    }

    GetMappingNodeLabel(mappingId) {
        if (this._widgetNodeById.Has(mappingId))
            return this.tv.GetText(this._widgetNodeById[mappingId])
        return ""
    }

    SetPressedHighlight(mappingId, isDown) {
        if (mappingId = "")
            return
        if (isDown)
            this._pressedIds[mappingId] := true
        else if (this._pressedIds.Has(mappingId))
            this._pressedIds.Delete(mappingId)

        if (this._widgetNodeById.Has(mappingId)) {
            m := this.config.FindMappingById(mappingId)
            if (m is Map)
                this.tv.Modify(this._widgetNodeById[mappingId], , this._FormatWidgetLabel(m))
        }
    }

    RefreshMappingLabels() {
        for mid, nodeId in this._widgetNodeById {
            m := this.config.FindMappingById(mid)
            if (m is Map)
                this.tv.Modify(nodeId, , this._FormatWidgetLabel(m))
        }
    }

    Refresh(preserveSelection := true) {
        prevSel := preserveSelection ? this.GetSelection() : { type: "", id: "" }
        this._suppressEvents := true

        this._RebuildImageList()
        this.tv.Delete()
        this._itemMeta := Map()
        this._groupNodeById := Map()
        this._widgetNodeById := Map()
        this._ungroupedRootId := 0

        q := this._filterText
        groups := this.config.ListWidgetGroups()
        mappings := this.config.GetMappings()
        inAnyGroup := Map()

        ; 1) Grupos e seus widgets filhos
        for grp in groups {
            if !(grp is Map)
                continue
            gid := grp.Get("id", "")
            gName := grp.Get("name", "Grupo")
            wIds := grp.Get("widgetIds", [])
            children := []
            if (wIds is Array) {
                for wid in wIds {
                    m := this.config.FindMappingById(wid)
                    if (m is Map) {
                        inAnyGroup[wid] := true
                        if (q = "" || InStr(StrLower(gName), q) || this._MatchesFilter(m, q))
                            children.Push(m)
                    }
                }
            }

            if (q != "" && !InStr(StrLower(gName), q) && children.Length = 0)
                continue

            isVis := !!grp.Get("visible", 0)
            hkOn := !!grp.Get("hotkeysEnabled", 1)
            iconIdx := this._ResolveGroupIconIndex(grp, isVis)
            totalCount := (wIds is Array) ? wIds.Length : 0
            visMark := isVis ? "● " : "○ "
            hkTag := hkOn ? "" : " [Hotkeys OFF]"
            grpLabel := visMark gName " (" totalCount ")" hkTag
            opts := "Icon" iconIdx
            if (grp.Get("expanded", 1) || q != "")
                opts .= " Expand"

            gNode := this.tv.Add(grpLabel, 0, opts)
            this._itemMeta[gNode] := { type: "group", id: gid }
            this._groupNodeById[gid] := gNode

            for m in children {
                mid := m.Get("id", "")
                wVis := this._IsWidgetVisibleNow(mid)
                wIconIdx := this._ResolveWidgetIconIndex(m, wVis)
                wNode := this.tv.Add(this._FormatWidgetLabel(m), gNode, "Icon" wIconIdx)
                this._itemMeta[wNode] := { type: "widget", id: mid }
                this._widgetNodeById[mid] := wNode
            }
        }

        ; 2) Seção "Sem Grupo" (sempre visível para servir de destino de drag-and-drop para retirar de grupos)
        ungrouped := []
        for m in mappings {
            if !(m is Map)
                continue
            mid := m.Get("id", "")
            if (inAnyGroup.Has(mid))
                continue
            if (q = "" || this._MatchesFilter(m, q))
                ungrouped.Push(m)
        }

        unNode := this.tv.Add("Sem Grupo (" ungrouped.Length ")", 0, "Icon1 Expand")
        this._ungroupedRootId := unNode
        this._itemMeta[unNode] := { type: "ungrouped", id: "" }

        for m in ungrouped {
            mid := m.Get("id", "")
            wVis := this._IsWidgetVisibleNow(mid)
            wIconIdx := this._ResolveWidgetIconIndex(m, wVis)
            wNode := this.tv.Add(this._FormatWidgetLabel(m), unNode, "Icon" wIconIdx)
            this._itemMeta[wNode] := { type: "widget", id: mid }
            this._widgetNodeById[mid] := wNode
        }

        this._suppressEvents := false

        if (prevSel.type != "" && this.SelectItem(prevSel.type, prevSel.id))
            return

        ; Seleciona o primeiro grupo ou primeiro widget disponivel
        if (groups.Length > 0 && this._groupNodeById.Has(groups[1]["id"])) {
            this.SelectItem("group", groups[1]["id"])
        } else if (mappings.Length > 0 && this._widgetNodeById.Has(mappings[1]["id"])) {
            this.SelectItem("widget", mappings[1]["id"])
        } else if (unNode) {
            this.tv.Modify(unNode, "Select")
        }
    }

    /**
     * Move um widget arrastado para o nó alvo da árvore (Grupo, outro Widget ou Sem Grupo).
     * Retorna true se houve mudança de grupo, false se foi no-op ou cancelado.
     */
    HandleDropOnNode(draggedWidgetId, targetItemHwnd) {
        if (draggedWidgetId = "" || !(this.config.FindMappingById(draggedWidgetId) is Map))
            return false

        targetGroupId := ""
        if (targetItemHwnd = 0) {
            ; Soltar na area vazia da arvore retira do grupo (se pertencia a algum)
            targetGroupId := ""
        } else {
            if !this._itemMeta.Has(targetItemHwnd)
                return false
            meta := this._itemMeta[targetItemHwnd]
            if (meta.type = "widget") {
                if (meta.id = draggedWidgetId)
                    return false ; Soltou sobre si mesmo -> no-op
                targetGroupId := this.config.FindWidgetGroupId(meta.id)
            } else if (meta.type = "group") {
                targetGroupId := meta.id
            } else if (meta.type = "ungrouped") {
                targetGroupId := ""
            } else {
                return false
            }
        }

        currentGroupId := this.config.FindWidgetGroupId(draggedWidgetId)
        if (currentGroupId = targetGroupId)
            return false

        if !this.config.MoveWidgetToGroup(draggedWidgetId, targetGroupId)
            return false

        ; Sincroniza escala do widget se estiver aberto
        if (this.rotationMgr && this.rotationMgr.IsWindowOpen(draggedWidgetId))
            this.rotationMgr.GetWindow(draggedWidgetId).Render()

        this.Refresh(false)
        this.SelectItem("widget", draggedWidgetId)
        this._InvokeCallback("onSelect", "widget", draggedWidgetId)
        this._InvokeCallback("onStructureChanged")
        return true
    }

    Destroy() {
        this._CancelDrag()
        this._UnregisterDragHandlers()
        if (this._himl) {
            try DllCall("comctl32\ImageList_Destroy", "Ptr", this._himl)
            this._himl := 0
        }
    }

    ; =========================================================================
    ; IMAGELIST DE ÍCONES (PASTA SIMPLES, CÍRCULO SIMPLES E CUSTOMIZADOS)
    ; =========================================================================
    _RebuildImageList() {
        newHiml := ThemeHelper.CreateIconImageList(20)
        ; 1 = pasta simples oculta, 2 = pasta simples visível, 3 = círculo simples oculto, 4 = círculo simples visível
        ThemeHelper.AddIconToImageList(newHiml, ThemeHelper.CreateSimpleFolderIcon(20, false))
        ThemeHelper.AddIconToImageList(newHiml, ThemeHelper.CreateSimpleFolderIcon(20, true))
        ThemeHelper.AddIconToImageList(newHiml, ThemeHelper.CreateSimpleCircleIcon(20, "", false))
        ThemeHelper.AddIconToImageList(newHiml, ThemeHelper.CreateSimpleCircleIcon(20, "", true))

        oldHiml := this._himl
        this._himl := newHiml
        try SendMessage(0x1109, 0, this._himl, this.tv.Hwnd) ; TVM_SETIMAGELIST (TVSIL_NORMAL)
        if (oldHiml)
            try DllCall("comctl32\ImageList_Destroy", "Ptr", oldHiml)
    }

    _ResolveGroupIconIndex(grp, isVis) {
        iconPath := Trim(grp.Get("icon", ""))
        if (iconPath != "") {
            hIcon := ThemeHelper.CreateImageIcon(iconPath, 20)
            if (hIcon) {
                idx := ThemeHelper.AddIconToImageList(this._himl, hIcon)
                if (idx > 0)
                    return idx
            }
        }
        return isVis ? 2 : 1
    }

    _ResolveWidgetIconIndex(m, isVis) {
        iconPath := Trim(m.Get("widgetIcon", ""))
        if (iconPath != "") {
            hIcon := ThemeHelper.CreateImageIcon(iconPath, 20)
            if (hIcon) {
                idx := ThemeHelper.AddIconToImageList(this._himl, hIcon)
                if (idx > 0)
                    return idx
            }
        }
        return isVis ? 4 : 3
    }

    _IsWidgetVisibleNow(mappingId) {
        return (this.rotationMgr && this.rotationMgr.IsWindowOpen(mappingId))
    }

    _MatchesFilter(m, q) {
        if (InStr(StrLower(m.Get("name", "")), q))
            return true
        if (InStr(StrLower(m.Get("inputId", "")), q))
            return true
        trig := ConfigManager.FormatKeyboardTrigger(m)
        if (trig != "" && InStr(StrLower(trig), q))
            return true
        act := m.Has("action") ? m["action"] : ConfigManager.CreateDefaultAction()
        if (InStr(StrLower(ConfigManager.FormatActionSummary(act)), q))
            return true
        return false
    }

    _FormatWidgetLabel(m) {
        mid := m.Get("id", "")
        act := m.Has("action") ? m["action"] : ConfigManager.CreateDefaultAction()
        ovAct := this.executor ? this.executor.GetActiveOverrideAction(mid) : ""
        shownAct := (ovAct is Map) ? ovAct : act
        summary := (ovAct is Map)
            ? ("⚡ [Troca] " ConfigManager.FormatActionSummary(shownAct))
            : ConfigManager.FormatActionSummary(shownAct)
        pressedPrefix := this._pressedIds.Has(mid) ? "▶ " : ""
        visDot := this._IsWidgetVisibleNow(mid) ? "● " : "○ "
        disabledTag := m.Get("enabled", 1) ? "" : " [OFF]"
        trig := ConfigManager.FormatKeyboardTrigger(m)
        trigTag := (trig != "") ? (" [⌨ " trig "]") : ""
        return pressedPrefix visDot m.Get("name", "Widget") trigTag disabledTag "  —  " summary
    }

    ; =========================================================================
    ; EVENTOS DO TREEVIEW E MENU DE CONTEXTO
    ; =========================================================================
    _OnSearchChanged() {
        this._filterText := StrLower(Trim(this.edtSearch.Value))
        this.Refresh(true)
    }

    _OnItemSelect(item) {
        if (this._suppressEvents || !item || !this._itemMeta.Has(item))
            return
        meta := this._itemMeta[item]
        this._InvokeCallback("onSelect", meta.type, meta.id)
    }

    _OnDoubleClick(item) {
        if (!item || !this._itemMeta.Has(item))
            return
        meta := this._itemMeta[item]
        if (meta.type = "widget") {
            if (this.rotationMgr)
                this.rotationMgr.ToggleWindow(meta.id)
            this.Refresh(true)
            this._InvokeCallback("onSelect", "widget", meta.id)
        } else if (meta.type = "group") {
            if (this.rotationMgr)
                this.rotationMgr.ToggleGroupVisible(meta.id)
            this.Refresh(true)
            this._InvokeCallback("onSelect", "group", meta.id)
        }
    }

    _OnItemExpand(item, isExpanded) {
        if (this._suppressEvents || this._filterText != "" || !item || !this._itemMeta.Has(item))
            return
        meta := this._itemMeta[item]
        if (meta.type = "group")
            this.config.SetGroupExpanded(meta.id, isExpanded)
    }

    _OnContextMenu(item, x, y) {
        if (!item || !this._itemMeta.Has(item))
            return
        this.tv.Modify(item, "Select")
        meta := this._itemMeta[item]
        ctx := Menu()

        if (meta.type = "group") {
            gid := meta.id
            grp := this.config.GetWidgetGroup(gid)
            if !(grp is Map)
                return
            isVis := !!grp.Get("visible", 0)
            hkOn := !!grp.Get("hotkeysEnabled", 1)
            ctx.Add(isVis ? "Ocultar Grupo da Tela" : "Exibir Grupo na Tela", (*) => this._CtxToggleGroup(gid))
            ctx.Add("Exibir Somente Este Grupo", (*) => this._CtxSoloGroup(gid))
            ctx.Add(hkOn ? "Desativar Hotkeys do Grupo" : "Ativar Hotkeys do Grupo", (*) => this._CtxToggleGroupHotkeys(gid))
            ctx.Add()
            ctx.Add("+ Novo Widget neste Grupo", (*) => this._InvokeCallback("onNewWidgetInGroup", gid))
            ctx.Add("Alterar Ícone do Grupo...", (*) => this._CtxPickGroupIcon(gid))
            if (Trim(grp.Get("icon", "")) != "")
                ctx.Add("Usar Ícone de Pasta Padrão", (*) => this._CtxClearGroupIcon(gid))
            ctx.Add("Renomear Grupo...", (*) => this._CtxRenameGroup(gid))
            ctx.Add()
            ctx.Add("Excluir Grupo", (*) => this._CtxDeleteGroup(gid))
            ctx.Show()
        } else if (meta.type = "widget") {
            wid := meta.id
            m := this.config.FindMappingById(wid)
            if !(m is Map)
                return
            isVis := this._IsWidgetVisibleNow(wid)
            ctx.Add(isVis ? "Ocultar Widget da Tela" : "Exibir Widget na Tela", (*) => this._CtxToggleWidget(wid))
            ctx.Add()

            moveMenu := Menu()
            curGid := this.config.FindWidgetGroupId(wid)
            moveMenu.Add("Sem Grupo", (*) => this._CtxMoveWidget(wid, ""))
            if (curGid = "")
                moveMenu.Check("Sem Grupo")
            for grp in this.config.ListWidgetGroups() {
                if !(grp is Map)
                    continue
                capGid := grp["id"]
                gLbl := grp["name"]
                moveMenu.Add(gLbl, ((id, g, *) => this._CtxMoveWidget(id, g)).Bind(wid, capGid))
                if (curGid = capGid)
                    moveMenu.Check(gLbl)
            }
            ctx.Add("Mover para Grupo", moveMenu)
            ctx.Add("Alterar Ícone do Widget...", (*) => this._CtxPickWidgetIcon(wid))
            if (Trim(m.Get("widgetIcon", "")) != "")
                ctx.Add("Usar Ícone de Círculo Padrão", (*) => this._CtxClearWidgetIcon(wid))
            ctx.Add()
            ctx.Add("Duplicar", (*) => this._InvokeCallback("onDuplicateWidget", wid))
            ctx.Add("Excluir Widget", (*) => this._InvokeCallback("onDeleteWidget", wid))
            ctx.Show()
        }
    }

    _CtxToggleGroup(gid) {
        if (this.rotationMgr)
            this.rotationMgr.ToggleGroupVisible(gid)
        this.Refresh(true)
        this._InvokeCallback("onSelect", "group", gid)
    }

    _CtxSoloGroup(gid) {
        if (this.rotationMgr)
            this.rotationMgr.OpenGroup(gid, true)
        this.Refresh(true)
        this._InvokeCallback("onSelect", "group", gid)
    }

    _CtxToggleGroupHotkeys(gid) {
        grp := this.config.GetWidgetGroup(gid)
        if !(grp is Map)
            return
        newVal := !grp.Get("hotkeysEnabled", 1)
        this.config.SetGroupHotkeysEnabled(gid, newVal)
        this.Refresh(true)
        this._InvokeCallback("onGroupHotkeysToggled", gid, newVal)
        this._InvokeCallback("onSelect", "group", gid)
    }

    _CtxPickGroupIcon(gid) {
        startDir := DirExist(A_ScriptDir "\assets\icons\groups") ? (A_ScriptDir "\assets\icons\groups") : (DirExist(A_ScriptDir "\assets") ? (A_ScriptDir "\assets") : "")
        p := FileSelect(3, startDir, "Escolher ícone do Grupo", "Imagens (*.png; *.jpg; *.jpeg; *.ico; *.bmp)")
        if (p != "") {
            this.config.SetGroupIcon(gid, p)
            this.Refresh(true)
            this._InvokeCallback("onSelect", "group", gid)
        }
    }

    _CtxClearGroupIcon(gid) {
        this.config.SetGroupIcon(gid, "")
        this.Refresh(true)
        this._InvokeCallback("onSelect", "group", gid)
    }

    _CtxRenameGroup(gid) {
        grp := this.config.GetWidgetGroup(gid)
        if !(grp is Map)
            return
        ib := InputBox("Novo nome do grupo:", "Renomear Grupo", "w320 h125", grp["name"])
        if (ib.Result = "OK" && Trim(ib.Value) != "") {
            this.config.RenameWidgetGroup(gid, Trim(ib.Value))
            this.Refresh(true)
            this._InvokeCallback("onSelect", "group", gid)
        }
    }

    _CtxDeleteGroup(gid) {
        this._InvokeCallback("onDeleteGroup", gid)
    }

    _CtxToggleWidget(wid) {
        if (this.rotationMgr)
            this.rotationMgr.ToggleWindow(wid)
        this.Refresh(true)
        this._InvokeCallback("onSelect", "widget", wid)
    }

    _CtxMoveWidget(wid, gid) {
        if (this.config.MoveWidgetToGroup(wid, gid)) {
            if (this.rotationMgr && this.rotationMgr.IsWindowOpen(wid))
                this.rotationMgr.GetWindow(wid).Render()
            this.Refresh(false)
            this.SelectItem("widget", wid)
            this._InvokeCallback("onSelect", "widget", wid)
            this._InvokeCallback("onStructureChanged")
        }
    }

    _CtxPickWidgetIcon(wid) {
        startDir := DirExist(A_ScriptDir "\assets\icons\widgets") ? (A_ScriptDir "\assets\icons\widgets") : (DirExist(A_ScriptDir "\assets") ? (A_ScriptDir "\assets") : "")
        p := FileSelect(3, startDir, "Escolher ícone do Widget", "Imagens (*.png; *.jpg; *.jpeg; *.ico; *.bmp)")
        if (p != "") {
            this.config.SetWidgetIcon(wid, p)
            this.Refresh(true)
            this._InvokeCallback("onSelect", "widget", wid)
        }
    }

    _CtxClearWidgetIcon(wid) {
        this.config.SetWidgetIcon(wid, "")
        this.Refresh(true)
        this._InvokeCallback("onSelect", "widget", wid)
    }

    ; =========================================================================
    ; DRAG-AND-DROP WIN32 NO TREEVIEW
    ; =========================================================================
    _RegisterDragHandlers() {
        this._fnNotify := ObjBindMethod(this, "_OnWmNotify")
        this._fnMouseMove := ObjBindMethod(this, "_OnWmMouseMove")
        this._fnLButtonUp := ObjBindMethod(this, "_OnWmLButtonUp")
        this._fnKeyDown := ObjBindMethod(this, "_OnWmKeyDown")
        this._fnRButtonDown := ObjBindMethod(this, "_OnWmRButtonDown")

        OnMessage(0x004E, this._fnNotify)      ; WM_NOTIFY
        OnMessage(0x0200, this._fnMouseMove)   ; WM_MOUSEMOVE
        OnMessage(0x0202, this._fnLButtonUp)   ; WM_LBUTTONUP
        OnMessage(0x0100, this._fnKeyDown)     ; WM_KEYDOWN
        OnMessage(0x0204, this._fnRButtonDown) ; WM_RBUTTONDOWN
    }

    _UnregisterDragHandlers() {
        if (this._fnNotify) {
            OnMessage(0x004E, this._fnNotify, 0)
            this._fnNotify := ""
        }
        if (this._fnMouseMove) {
            OnMessage(0x0200, this._fnMouseMove, 0)
            this._fnMouseMove := ""
        }
        if (this._fnLButtonUp) {
            OnMessage(0x0202, this._fnLButtonUp, 0)
            this._fnLButtonUp := ""
        }
        if (this._fnKeyDown) {
            OnMessage(0x0100, this._fnKeyDown, 0)
            this._fnKeyDown := ""
        }
        if (this._fnRButtonDown) {
            OnMessage(0x0204, this._fnRButtonDown, 0)
            this._fnRButtonDown := ""
        }
    }

    _OnWmNotify(wParam, lParam, msg, hwnd) {
        if (!this.tv || hwnd != this.parentGui.Hwnd)
            return
        hwndFrom := NumGet(lParam, 0, "Ptr")
        if (hwndFrom != this.tv.Hwnd)
            return
        code := NumGet(lParam, 2 * A_PtrSize, "Int")
        ; TVN_BEGINDRAGW = -456, TVN_BEGINDRAGA = -407
        if (code != -456 && code != -407)
            return

        ; Offset de itemNew.hItem dentro de NMTREEVIEW
        hItemOff := (A_PtrSize = 8) ? 96 : 60
        hItem := NumGet(lParam, hItemOff, "Ptr")
        if (!hItem || !this._itemMeta.Has(hItem))
            return
        meta := this._itemMeta[hItem]
        if (meta.type != "widget")
            return ; Apenas widgets podem ser arrastados para dentro/fora de grupos

        this._dragging := true
        this._dragWidgetId := meta.id
        this._dragSourceNode := hItem
        try DllCall("SetCapture", "Ptr", this.parentGui.Hwnd)
    }

    _OnWmMouseMove(wParam, lParam, msg, hwnd) {
        if (!this._dragging)
            return
        hTarget := this._HitTestCursorInTree(&inBounds)
        ; TVM_SELECTITEM (0x110B), TVGN_DROPHILITE = 8
        try SendMessage(0x110B, 8, inBounds ? hTarget : 0, this.tv.Hwnd)
    }

    _OnWmLButtonUp(wParam, lParam, msg, hwnd) {
        if (!this._dragging)
            return
        wid := this._dragWidgetId
        hTarget := this._HitTestCursorInTree(&inBounds)
        this._CancelDrag()
        if (inBounds)
            this.HandleDropOnNode(wid, hTarget)
    }

    _OnWmKeyDown(wParam, lParam, msg, hwnd) {
        if (this._dragging && wParam = 0x1B) ; ESC cancela drag
            this._CancelDrag()
    }

    _OnWmRButtonDown(wParam, lParam, msg, hwnd) {
        if (this._dragging)
            this._CancelDrag()
    }

    _CancelDrag() {
        if (!this._dragging)
            return
        this._dragging := false
        this._dragWidgetId := ""
        this._dragSourceNode := 0
        try DllCall("ReleaseCapture")
        if (this.tv)
            try SendMessage(0x110B, 8, 0, this.tv.Hwnd) ; limpa TVGN_DROPHILITE
    }

    _HitTestCursorInTree(&inBounds) {
        inBounds := false
        if (!this.tv)
            return 0
        pt := Buffer(8, 0)
        DllCall("GetCursorPos", "Ptr", pt)
        rc := Buffer(16, 0)
        DllCall("GetWindowRect", "Ptr", this.tv.Hwnd, "Ptr", rc)
        sx := NumGet(pt, 0, "Int")
        sy := NumGet(pt, 4, "Int")
        if (sx < NumGet(rc, 0, "Int") || sx > NumGet(rc, 8, "Int") || sy < NumGet(rc, 4, "Int") || sy > NumGet(rc, 12, "Int"))
            return 0
        inBounds := true
        DllCall("ScreenToClient", "Ptr", this.tv.Hwnd, "Ptr", pt)
        ht := Buffer(16 + A_PtrSize, 0)
        NumPut("Int", NumGet(pt, 0, "Int"), "Int", NumGet(pt, 4, "Int"), ht, 0)
        hItem := SendMessage(0x1111, 0, ht.Ptr, this.tv.Hwnd) ; TVM_HITTEST
        return hItem
    }

    _InvokeCallback(name, args*) {
        if (this.callbacks.Has(name) && this.callbacks[name])
            return this.callbacks[name].Call(args*)
    }
}
