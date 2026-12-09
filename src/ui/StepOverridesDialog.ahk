#Requires AutoHotkey v2.0

/**
 * Modal para configurar quais botões do perfil mudam de ação durante um passo específico
 * de uma macro "1 ação por clique (sequência cíclica)".
 */
class StepOverridesDialog {
    parentHwnd := 0
    config := ""
    sourceMappingId := ""
    stepIndex := 1
    overrides := []
    availableTargets := []
    onSaveCallback := ""

    gui := ""
    lvOverrides := ""
    ddlTarget := ""
    _subEditor := ""

    __New(parentHwnd, config, sourceMappingId, stepIndex, initialOverrides, onSaveCallback) {
        this.parentHwnd := parentHwnd
        this.config := config
        this.sourceMappingId := sourceMappingId
        this.stepIndex := stepIndex
        this.onSaveCallback := onSaveCallback

        this.overrides := []
        if (initialOverrides is Array) {
            for ov in initialOverrides {
                if (ov is Map && ov.Get("targetMappingId", "") != "" && ov.Get("targetMappingId", "") != sourceMappingId)
                    this.overrides.Push(ConfigManager.DeepClone(ov))
            }
        }

        this.availableTargets := []
        if (this.config) {
            for m in this.config.GetMappings() {
                if (m.Get("id", "") != "" && m.Get("id", "") != sourceMappingId)
                    this.availableTargets.Push(m)
            }
        }

        this._BuildGui()
        this._RefreshList()
    }

    Show() {
        this.gui.Show("w600 h370")
    }

    Close() {
        if (this._subEditor) {
            try this._subEditor.Close()
            this._subEditor := ""
        }
        if (this.gui) {
            try this.gui.Destroy()
            this.gui := ""
        }
    }

    _BuildGui() {
        opts := "+ToolWindow"
        if (this.parentHwnd)
            opts .= " +Owner" this.parentHwnd
        g := Gui(opts, "Trocas de Botão — Passo #" this.stepIndex)
        g.SetFont("s9", "Segoe UI")
        g.BackColor := "FFFFFF"
        g.OnEvent("Close", (*) => this.Close())
        g.OnEvent("Escape", (*) => this.Close())

        g.AddText("x14 y12 w572 c334155",
            "Enquanto a macro estiver no Passo #" this.stepIndex ", os botões listados abaixo executarão a nova ação no lugar da ação padrão:")

        this.lvOverrides := g.AddListView("x14 y46 w572 h186 Grid -Multi NoSortHdr", [
            "Botão do Controle",
            "Ação Padrão",
            "Nova Ação neste Passo"
        ])
        this.lvOverrides.ModifyCol(1, 165)
        this.lvOverrides.ModifyCol(2, 185)
        this.lvOverrides.ModifyCol(3, 210)
        this.lvOverrides.OnEvent("DoubleClick", (ctrl, row) => this._EditOverrideRow(row))

        ; Barra para adicionar / editar troca
        g.AddGroupBox("x14 y240 w572 h76", "Adicionar ou Alterar Troca de Botão")
        g.AddText("x26 y266 w52", "Botão:")

        targetLabels := []
        for m in this.availableTargets {
            act := m.Has("action") ? m["action"] : ConfigManager.CreateDefaultAction()
            targetLabels.Push(m.Get("name", "Botão") "  [" ConfigManager.FormatActionSummary(act) "]")
        }

        this.ddlTarget := g.AddDropDownList("x80 y263 w295", targetLabels)
        if (targetLabels.Length > 0)
            this.ddlTarget.Choose(1)

        btnAddOrEdit := g.AddButton("x382 y262 w192 h26", "Configurar Nova Ação...")
        btnAddOrEdit.OnEvent("Click", (*) => this._OnAddOrEditTarget())

        if (targetLabels.Length = 0) {
            this.ddlTarget.Enabled := false
            btnAddOrEdit.Enabled := false
            g.AddText("x26 y292 w540 c991B1B", "Nenhum outro botão configurado neste perfil para trocar.")
        } else {
            g.AddText("x26 y292 w540 c64748B", "Dica: você pode adicionar vários botões diferentes no mesmo passo (duplo clique na lista edita).")
        }

        ; Botões inferiores
        btnEditSel := g.AddButton("x14 y328 w115 h30", "Editar Ação")
        btnEditSel.OnEvent("Click", (*) => this._EditSelectedOverride())

        btnRemove := g.AddButton("x136 y328 w115 h30", "Remover Troca")
        btnRemove.OnEvent("Click", (*) => this._RemoveSelectedOverride())

        btnSave := g.AddButton("x378 y328 w112 h30 Default", "Salvar Trocas")
        btnSave.OnEvent("Click", (*) => this._OnSave())

        btnCancel := g.AddButton("x496 y328 w90 h30", "Cancelar")
        btnCancel.OnEvent("Click", (*) => this.Close())

        this.gui := g
    }

    _RefreshList(selectRow := 0) {
        this.lvOverrides.Delete()
        for ov in this.overrides {
            tid := ov.Get("targetMappingId", "")
            targetM := this.config ? this.config.FindMappingById(tid) : ""
            btnName := (targetM is Map) ? targetM.Get("name", "Botão") : "(Botão removido)"
            origAct := (targetM is Map && targetM.Has("action")) ? targetM["action"] : ConfigManager.CreateDefaultAction()
            newAct := ov.Has("action") ? ov["action"] : ConfigManager.CreateDefaultAction()

            this.lvOverrides.Add(,
                btnName,
                ConfigManager.FormatActionSummary(origAct),
                ConfigManager.FormatActionSummary(newAct)
            )
        }
        if (selectRow >= 1 && selectRow <= this.overrides.Length)
            this.lvOverrides.Modify(selectRow, "Select Focus Vis")
    }

    _FindOverrideIndex(targetId) {
        for i, ov in this.overrides {
            if (ov.Get("targetMappingId", "") = targetId)
                return i
        }
        return 0
    }

    _OnAddOrEditTarget() {
        idx := this.ddlTarget.Value
        if (idx < 1 || idx > this.availableTargets.Length)
            return
        targetM := this.availableTargets[idx]
        this._OpenActionSubEditor(targetM)
    }

    _EditSelectedOverride() {
        row := this.lvOverrides.GetNext()
        if (row <= 0) {
            MsgBox("Selecione uma troca na lista para editar.", "Trocas de Botão", "Iconi")
            return
        }
        this._EditOverrideRow(row)
    }

    _EditOverrideRow(row) {
        if (row < 1 || row > this.overrides.Length)
            return
        tid := this.overrides[row].Get("targetMappingId", "")
        targetM := this.config ? this.config.FindMappingById(tid) : ""
        if !(targetM is Map) {
            MsgBox("O botão original não existe mais neste perfil.", "Trocas de Botão", "Icon!")
            return
        }
        this._OpenActionSubEditor(targetM)
    }

    _OpenActionSubEditor(targetM) {
        if (this._subEditor)
            this._subEditor.Close()

        tid := targetM.Get("id", "")
        existingIdx := this._FindOverrideIndex(tid)

        tempMapping := ConfigManager.DeepClone(targetM)
        if (existingIdx > 0 && this.overrides[existingIdx].Has("action"))
            tempMapping["action"] := ConfigManager.DeepClone(this.overrides[existingIdx]["action"])

        capturedTid := tid
        this._subEditor := ActionEditor(
            this.gui.Hwnd,
            tempMapping,
            (updatedMapping) => this._OnSubActionSaved(capturedTid, updatedMapping),
            this.config,
            true
        )
        this._subEditor.Show()
    }

    _OnSubActionSaved(targetId, updatedMapping) {
        this._subEditor := ""
        newAct := ConfigManager.DeepClone(updatedMapping["action"])
        newAct["syncRotation"] := 0

        existingIdx := this._FindOverrideIndex(targetId)
        if (existingIdx > 0) {
            this.overrides[existingIdx]["action"] := newAct
            this._RefreshList(existingIdx)
        } else {
            this.overrides.Push(Map("targetMappingId", targetId, "action", newAct))
            this._RefreshList(this.overrides.Length)
        }
    }

    _RemoveSelectedOverride() {
        row := this.lvOverrides.GetNext()
        if (row < 1 || row > this.overrides.Length)
            return
        this.overrides.RemoveAt(row)
        this._RefreshList(Min(row, this.overrides.Length))
    }

    _OnSave() {
        saved := ConfigManager.DeepClone(this.overrides)
        cb := this.onSaveCallback
        this.Close()
        if (cb)
            cb.Call(saved)
    }
}
