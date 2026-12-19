#Requires AutoHotkey v2.0

/**
 * Modal para criar, renomear, excluir e montar Pacotes (Pastas) de Widgets.
 *
 * Permite escolher exatamente quais widgets pertencem a cada pasta para abri-los
 * juntos (trocando ou somando aos abertos) com apenas 1 clique no menu Widgets.
 */
class WidgetPacksDialog {
    parentHwnd := 0
    config := ""
    rotationMgr := ""
    onChangedCallback := ""

    gui := ""
    lvPacks := ""
    lvWidgets := ""
    lblSelectedPack := ""
    btnOpenReplace := ""
    btnOpenAdd := ""
    btnClosePack := ""
    btnCheckAll := ""
    btnUncheckAll := ""

    _packNames := []
    _widgetMappings := []
    _selectedPackName := ""
    _suppressCheckEvent := false

    __New(parentHwnd, config, rotationMgr, onChangedCallback := "") {
        this.parentHwnd := parentHwnd
        this.config := config
        this.rotationMgr := rotationMgr
        this.onChangedCallback := onChangedCallback
        this._BuildGui()
        this._RefreshAll()
    }

    Show() {
        this.gui.Show("w650 h434")
    }

    Close() {
        if (this.gui) {
            try this.gui.Destroy()
            this.gui := ""
        }
    }

    _BuildGui() {
        opts := "+ToolWindow"
        if (this.parentHwnd)
            opts .= " +Owner" this.parentHwnd
        g := Gui(opts, "Pacotes (Pastas) de Widgets")
        ThemeHelper.ApplyDarkWindow(g)
        g.OnEvent("Close", (*) => this.Close())
        g.OnEvent("Escape", (*) => this.Close())

        ; Coluna esquerda: Pacotes / Pastas
        g.SetFont("s9 Bold", "Segoe UI")
        g.AddText("x14 y12 w225", "Pacotes / Pastas")
        g.SetFont("s9 Norm", "Segoe UI")

        this.lvPacks := g.AddListView("x14 y34 w225 h294 Grid -Multi NoSortHdr", ["Pacote", "Qtd"])
        this.lvPacks.ModifyCol(1, 165)
        this.lvPacks.ModifyCol(2, 46)
        this.lvPacks.OnEvent("ItemSelect", (ctrl, item, selected) => this._OnPackSelected(item, selected))
        this.lvPacks.OnEvent("Click", (ctrl, row) => this._OnPackClicked(row))

        btnNew := g.AddButton("x14 y334 w74 h26", "+ Novo")
        btnNew.OnEvent("Click", (*) => this._OnNewPack())

        btnRename := g.AddButton("x92 y334 w76 h26", "Renomear")
        btnRename.OnEvent("Click", (*) => this._OnRenamePack())

        btnDelete := g.AddButton("x172 y334 w67 h26", "Excluir")
        btnDelete.OnEvent("Click", (*) => this._OnDeletePack())

        ; Coluna direita: Widgets pertencentes ao pacote selecionado
        g.SetFont("s9 Bold", "Segoe UI")
        this.lblSelectedPack := g.AddText("x252 y12 w384", "Widgets no pacote:")
        g.SetFont("s9 Norm", "Segoe UI")

        this.lvWidgets := g.AddListView("x252 y34 w384 h294 Grid Checked -Multi NoSortHdr", ["Widget", "Resumo"])
        this.lvWidgets.ModifyCol(1, 155)
        this.lvWidgets.ModifyCol(2, 212)
        this.lvWidgets.OnEvent("ItemCheck", (ctrl, item, checked) => this._OnWidgetCheckChanged(item, checked))

        this.btnCheckAll := g.AddButton("x252 y334 w104 h26", "Marcar Todos")
        this.btnCheckAll.OnEvent("Click", (*) => this._OnCheckAll(true))

        this.btnUncheckAll := g.AddButton("x362 y334 w118 h26", "Desmarcar Todos")
        this.btnUncheckAll.OnEvent("Click", (*) => this._OnCheckAll(false))

        ; Rodapé: ações diretas para abrir/trocar/fechar pacote
        this.btnOpenReplace := g.AddButton("x14 y386 w168 h32 Default", "Abrir Pacote (Trocar)")
        this.btnOpenReplace.OnEvent("Click", (*) => this._OnOpenPack(true))

        this.btnOpenAdd := g.AddButton("x188 y386 w148 h32", "Abrir Junto (Somar)")
        this.btnOpenAdd.OnEvent("Click", (*) => this._OnOpenPack(false))

        this.btnClosePack := g.AddButton("x342 y386 w120 h32", "Fechar Pacote")
        this.btnClosePack.OnEvent("Click", (*) => this._OnClosePack())

        btnClose := g.AddButton("x546 y386 w90 h32", "Fechar")
        btnClose.OnEvent("Click", (*) => this.Close())

        this.gui := g
    }

    _RefreshAll(selectPackName := "") {
        this._widgetMappings := this.config.FindRotationSyncedMacros()
        this._packNames := this.config.ListWidgetPacks()

        this.lvPacks.Delete()
        targetRow := 0
        for idx, pName in this._packNames {
            ids := this.config.GetWidgetPack(pName)
            cnt := (ids is Array) ? ids.Length : 0
            this.lvPacks.Add(, pName, String(cnt))
            if (selectPackName != "" && pName = selectPackName)
                targetRow := idx
        }

        if (targetRow = 0 && this._packNames.Length > 0) {
            cur := (this._selectedPackName != "") ? this._selectedPackName : this.config.GetActiveWidgetPackName()
            for idx, pName in this._packNames {
                if (pName = cur) {
                    targetRow := idx
                    break
                }
            }
            if (targetRow = 0)
                targetRow := 1
        }

        if (targetRow >= 1 && targetRow <= this._packNames.Length) {
            this._selectedPackName := this._packNames[targetRow]
            this.lvPacks.Modify(targetRow, "Select Focus Vis")
        } else {
            this._selectedPackName := ""
        }

        this._RefreshWidgetsChecklist()
        this._UpdateButtonsState()
    }

    _RefreshWidgetsChecklist() {
        this._suppressCheckEvent := true
        this.lvWidgets.Delete()

        checkedSet := Map()
        if (this._selectedPackName != "") {
            ids := this.config.GetWidgetPack(this._selectedPackName)
            if (ids is Array) {
                for id in ids
                    checkedSet[id] := true
            }
            this.lblSelectedPack.Text := "Widgets na pasta '" this._selectedPackName "' (marque para incluir):"
        } else {
            this.lblSelectedPack.Text := "Crie um pacote à esquerda para escolher os widgets:"
        }

        for idx, m in this._widgetMappings {
            mid := m.Get("id", "")
            act := m.Has("action") ? m["action"] : ConfigManager.CreateDefaultAction()
            opts := checkedSet.Has(mid) ? "Check" : ""
            this.lvWidgets.Add(opts, m.Get("name", "Widget"), ConfigManager.FormatActionSummary(act))
        }

        this.lvWidgets.Enabled := (this._selectedPackName != "")
        this._suppressCheckEvent := false
    }

    _UpdateButtonsState() {
        hasPack := (this._selectedPackName != "")
        this.btnOpenReplace.Enabled := hasPack
        this.btnOpenAdd.Enabled := hasPack
        this.btnClosePack.Enabled := hasPack
        this.btnCheckAll.Enabled := (hasPack && this._widgetMappings.Length > 0)
        this.btnUncheckAll.Enabled := (hasPack && this._widgetMappings.Length > 0)
    }

    _OnPackSelected(row, selected) {
        if (!selected || row < 1 || row > this._packNames.Length)
            return
        name := this._packNames[row]
        if (name = this._selectedPackName)
            return
        this._selectedPackName := name
        this._RefreshWidgetsChecklist()
        this._UpdateButtonsState()
    }

    _OnPackClicked(row) {
        if (row >= 1 && row <= this._packNames.Length)
            this._OnPackSelected(row, true)
    }

    _IsWidgetRowChecked(row) {
        if (row < 1 || row > this.lvWidgets.GetCount())
            return false
        return (this.lvWidgets.GetNext(row - 1, "Checked") = row)
    }

    _CheckAllWidgets(checked) {
        this._suppressCheckEvent := true
        opt := checked ? "Check" : "-Check"
        loop this.lvWidgets.GetCount()
            this.lvWidgets.Modify(A_Index, opt)
        this._suppressCheckEvent := false
    }

    _OnCheckAll(checked) {
        if (this._selectedPackName = "")
            return
        this._CheckAllWidgets(checked)
        this._SaveSelectedPackWidgets()
    }

    _OnWidgetCheckChanged(item, checked) {
        if (this._suppressCheckEvent || this._selectedPackName = "")
            return
        this._SaveSelectedPackWidgets()
    }

    _SaveSelectedPackWidgets() {
        if (this._selectedPackName = "")
            return
        selectedIds := []
        for idx, m in this._widgetMappings {
            if (this._IsWidgetRowChecked(idx))
                selectedIds.Push(m.Get("id", ""))
        }
        this.config.SaveWidgetPack(this._selectedPackName, selectedIds)

        ; Atualiza contador na coluna Qtd da lista de pacotes
        for idx, pName in this._packNames {
            if (pName = this._selectedPackName) {
                this.lvPacks.Modify(idx, "Col2", String(selectedIds.Length))
                break
            }
        }
        this._NotifyChanged()
    }

    _OnNewPack() {
        ib := InputBox("Digite o nome da nova pasta / pacote de widgets (ex: Hunt, Teleports, Boss):", "Novo Pacote de Widgets", "w380 h135")
        if (ib.Result != "OK")
            return
        name := Trim(ib.Value)
        if (name = "") {
            MsgBox("Informe um nome válido para o pacote.", "Pacotes", "Icon!")
            return
        }
        if (this.config.GetWidgetPack(name) is Array) {
            MsgBox("Já existe um pacote com o nome '" name "'.", "Pacotes", "Icon!")
            return
        }
        this.config.SaveWidgetPack(name, [])
        this._RefreshAll(name)
        this._NotifyChanged()
    }

    _OnRenamePack() {
        if (this._selectedPackName = "")
            return
        ib := InputBox("Novo nome para o pacote '" this._selectedPackName "':", "Renomear Pacote", "w360 h130", this._selectedPackName)
        if (ib.Result != "OK")
            return
        newName := Trim(ib.Value)
        if (newName = "" || newName = this._selectedPackName)
            return
        if !this.config.RenameWidgetPack(this._selectedPackName, newName) {
            MsgBox("Não foi possível renomear (verifique se já existe outro pacote com esse nome).", "Pacotes", "Icon!")
            return
        }
        this._RefreshAll(newName)
        this._NotifyChanged()
    }

    _OnDeletePack() {
        if (this._selectedPackName = "")
            return
        res := MsgBox("Excluir o pacote '" this._selectedPackName "'? (Os widgets não serão apagados.)", "Excluir Pacote", "YesNo Icon?")
        if (res != "Yes")
            return
        this.config.DeleteWidgetPack(this._selectedPackName)
        this._selectedPackName := ""
        this._RefreshAll()
        this._NotifyChanged()
    }

    _OnOpenPack(replaceExisting) {
        if (this._selectedPackName = "" || !this.rotationMgr)
            return
        this._SaveSelectedPackWidgets()
        this.rotationMgr.OpenPack(this._selectedPackName, replaceExisting)
    }

    _OnClosePack() {
        if (this._selectedPackName = "" || !this.rotationMgr)
            return
        this.rotationMgr.ClosePack(this._selectedPackName)
    }

    _NotifyChanged() {
        if (this.onChangedCallback)
            try this.onChangedCallback.Call()
    }
}
