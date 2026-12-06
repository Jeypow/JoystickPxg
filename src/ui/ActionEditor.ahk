#Requires AutoHotkey v2.0

/**
 * Editor de Ações para cada botão mapeado.
 *
 * Suporta:
 *  1) Tecla Simples (Segurar / Toque / Alternar / Turbo)
 *  2) Combinação de Teclas (Ctrl/Shift/Alt/Win + Tecla)
 *  3) Ações de Mouse (Cliques, Duplo Clique, Scroll, Turbo)
 *  4) Macro / Sequência Temporizada (lista de passos com tempos em ms)
 */
class ActionEditor {
    static COMMON_KEYS := [
        "", "Space", "Enter", "Escape", "Tab", "Backspace", "Delete",
        "Up", "Down", "Left", "Right",
        "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12",
        "1", "2", "3", "4", "5", "6", "7", "8", "9", "0",
        "w", "a", "s", "d", "q", "e", "r", "f", "z", "x", "c", "v",
        "LShift", "LCtrl", "LAlt", "Numpad0", "Numpad1", "Numpad2", "Numpad3"
    ]

    static MOUSE_CODES := ["LButton", "RButton", "MButton", "XButton1", "XButton2", "WheelUp", "WheelDown"]
    static MOUSE_LABELS := [
        "Clique Esquerdo (LButton)",
        "Clique Direito (RButton)",
        "Botão do Meio (MButton)",
        "Mouse Voltar (XButton1)",
        "Mouse Avançar (XButton2)",
        "Scroll Cima (WheelUp)",
        "Scroll Baixo (WheelDown)"
    ]

    parentHwnd := 0
    mapping := ""
    onSaveCallback := ""
    gui := ""
    activeHook := ""

    ; Campos gerais
    edtName := ""
    chkEnabled := ""
    tab := ""

    ; Aba 1: Tecla Simples
    edtKey := ""
    ddlKeyCommon := ""
    btnCaptureKey := ""
    ddlKeyMode := ""
    edtKeyTurbo := ""

    ; Aba 2: Combinação
    chkModCtrl := ""
    chkModShift := ""
    chkModAlt := ""
    chkModWin := ""
    edtComboKey := ""
    btnCaptureCombo := ""
    ddlComboMode := ""
    edtComboTurbo := ""

    ; Aba 3: Mouse
    ddlMouseBtn := ""
    ddlMouseMode := ""
    edtMouseTurbo := ""

    ; Aba 4: Macro / Sequência
    lvSteps := ""
    macroSteps := []
    ddlStepKind := ""
    chkStepCtrl := ""
    chkStepShift := ""
    chkStepAlt := ""
    edtStepKey := ""
    btnCaptureStep := ""
    ddlStepMouse := ""
    edtStepMs := ""
    lblStepMs := ""
    ddlMacroMode := ""

    __New(parentHwnd, mapping, onSaveCallback) {
        this.parentHwnd := parentHwnd
        this.mapping := ConfigManager.DeepClone(mapping)
        if !this.mapping.Has("action")
            this.mapping["action"] := ConfigManager.CreateDefaultAction()
        this.onSaveCallback := onSaveCallback
        this._BuildGui()
        this._PopulateFromMapping()
    }

    Show() {
        this.gui.Show("w580 h495")
    }

    Close() {
        if (this.activeHook) {
            try this.activeHook.Stop()
            this.activeHook := ""
        }
        if (this.gui) {
            this.gui.Destroy()
            this.gui := ""
        }
    }

    _BuildGui() {
        opts := "+ToolWindow"
        if (this.parentHwnd)
            opts .= " +Owner" this.parentHwnd
        g := Gui(opts, "Configurar Ação do Botão")
        g.SetFont("s9", "Segoe UI")
        g.BackColor := "FFFFFF"
        g.OnEvent("Close", (*) => this.Close())
        g.OnEvent("Escape", (*) => this.Close())

        ; Cabeçalho do botão
        g.AddText("x16 y14 w95", "Nome do botão:")
        this.edtName := g.AddEdit("x114 y11 w335", this.mapping.Get("name", ""))
        this.chkEnabled := g.AddCheckBox("x462 y14 w100 Checked", "Ativado")

        sigText := Format("Sinal: {}  |  {}  |  {}",
            this.mapping.Get("deviceName", ""),
            this.mapping.Get("backend", ""),
            this.mapping.Get("inputId", ""))
        g.AddText("x16 y40 w548 h20 c555555", sigText)

        ; Abas de tipo de ação
        this.tab := g.AddTab3("x14 y66 w552 h376", ["Tecla Simples", "Combinação", "Mouse", "Macro / Sequência"])

        ; =====================================================================
        ; ABA 1: TECLA SIMPLES
        ; =====================================================================
        this.tab.UseTab(1)
        g.AddText("x30 y106 w518", "Mapeie este botão do controle para simular uma tecla do teclado (como no JoyToKey).")

        g.AddText("x30 y140 w120", "Tecla do teclado:")
        this.edtKey := g.AddEdit("x155 y137 w160", "")
        this.btnCaptureKey := g.AddButton("x324 y136 w140 h26", "Capturar Tecla")
        this.btnCaptureKey.OnEvent("Click", (*) => this._CaptureSingleKey(this.edtKey, this.btnCaptureKey))

        g.AddText("x30 y176 w120", "Atalho rápido:")
        this.ddlKeyCommon := g.AddDropDownList("x155 y173 w160", ActionEditor.COMMON_KEYS)
        this.ddlKeyCommon.OnEvent("Change", (*) => this._ApplyCommonKey())

        g.AddText("x30 y220 w120", "Modo de disparo:")
        this.ddlKeyMode := g.AddDropDownList("x155 y217 w230 Choose1", [
            "Segurar enquanto pressionado (Hold)",
            "Clique único ao apertar (Tap)",
            "Alternar Segurar/Soltar (Toggle)",
            "Turbo / Repetir enquanto segura"
        ])
        this.ddlKeyMode.OnEvent("Change", (*) => this._UpdateModeStates())

        g.AddText("x30 y258 w120", "Intervalo Turbo (ms):")
        this.edtKeyTurbo := g.AddEdit("x155 y255 w90 Number", "120")
        g.AddText("x252 y258 w280 c666666", "(usado somente no modo Turbo)")

        ; =====================================================================
        ; ABA 2: COMBINAÇÃO DE TECLAS
        ; =====================================================================
        this.tab.UseTab(2)
        g.AddText("x30 y106 w518", "Dispare atalhos com modificadores (ex: Ctrl+1, Shift+F2, Alt+Q, Ctrl+Shift+A).")

        g.AddText("x30 y142 w120", "Modificadores:")
        this.chkModCtrl := g.AddCheckBox("x155 y142 w65", "Ctrl")
        this.chkModShift := g.AddCheckBox("x228 y142 w70", "Shift")
        this.chkModAlt := g.AddCheckBox("x305 y142 w60", "Alt")
        this.chkModWin := g.AddCheckBox("x372 y142 w65", "Win")

        g.AddText("x30 y178 w120", "Tecla principal:")
        this.edtComboKey := g.AddEdit("x155 y175 w160", "")
        this.btnCaptureCombo := g.AddButton("x324 y174 w165 h26", "Capturar Combinação")
        this.btnCaptureCombo.OnEvent("Click", (*) => this._CaptureCombo())

        g.AddText("x30 y222 w120", "Modo de disparo:")
        this.ddlComboMode := g.AddDropDownList("x155 y219 w230 Choose1", [
            "Toque único (Tap)",
            "Segurar enquanto pressionado (Hold)",
            "Alternar Segurar/Soltar (Toggle)",
            "Turbo / Repetir enquanto segura"
        ])
        this.ddlComboMode.OnEvent("Change", (*) => this._UpdateModeStates())

        g.AddText("x30 y260 w120", "Intervalo Turbo (ms):")
        this.edtComboTurbo := g.AddEdit("x155 y257 w90 Number", "120")

        ; =====================================================================
        ; ABA 3: MOUSE
        ; =====================================================================
        this.tab.UseTab(3)
        g.AddText("x30 y106 w518", "Simule cliques, duplo clique ou rolagem do mouse com o botão do controle.")

        g.AddText("x30 y144 w120", "Botão do mouse:")
        this.ddlMouseBtn := g.AddDropDownList("x155 y141 w240 Choose1", ActionEditor.MOUSE_LABELS)

        g.AddText("x30 y184 w120", "Modo de disparo:")
        this.ddlMouseMode := g.AddDropDownList("x155 y181 w240 Choose1", [
            "Segurar enquanto pressionado (Hold)",
            "Clique simples (Tap)",
            "Duplo clique (Double)",
            "Alternar Segurar/Soltar (Toggle)",
            "Auto-Click / Turbo enquanto segura"
        ])
        this.ddlMouseMode.OnEvent("Change", (*) => this._UpdateModeStates())

        g.AddText("x30 y224 w120", "Intervalo Turbo (ms):")
        this.edtMouseTurbo := g.AddEdit("x155 y221 w90 Number", "100")

        ; =====================================================================
        ; ABA 4: MACRO / SEQUÊNCIA TEMPORIZADA
        ; =====================================================================
        this.tab.UseTab(4)
        this.lvSteps := g.AddListView("x28 y98 w522 h148 Grid -Multi NoSortHdr", ["#", "Ação", "Tecla / Botão", "Tempo / Info"])
        this.lvSteps.ModifyCol(1, 35)
        this.lvSteps.ModifyCol(2, 115)
        this.lvSteps.ModifyCol(3, 180)
        this.lvSteps.ModifyCol(4, 175)

        ; Controles da lista de passos
        btnUp := g.AddButton("x28 y250 w72 h24", "Subir")
        btnUp.OnEvent("Click", (*) => this._MoveStep(-1))
        btnDown := g.AddButton("x106 y250 w72 h24", "Descer")
        btnDown.OnEvent("Click", (*) => this._MoveStep(1))
        btnRem := g.AddButton("x184 y250 w105 h24", "Remover Passo")
        btnRem.OnEvent("Click", (*) => this._RemoveStep())
        btnClear := g.AddButton("x295 y250 w85 h24", "Limpar")
        btnClear.OnEvent("Click", (*) => this._ClearSteps())

        ; Construtor de novo passo
        g.AddGroupBox("x28 y278 w522 h112", "Adicionar Passo na Sequência")

        g.AddText("x38 y298 w40", "Tipo:")
        this.ddlStepKind := g.AddDropDownList("x80 y295 w165 Choose1", [
            "Clicar Tecla (Tap)",
            "Aguardar Tempo (ms)",
            "Segurar Tecla (Down)",
            "Soltar Tecla (Up)",
            "Clique de Mouse"
        ])
        this.ddlStepKind.OnEvent("Change", (*) => this._UpdateStepBuilderUI())

        this.chkStepCtrl := g.AddCheckBox("x258 y298 w48", "Ctrl")
        this.chkStepShift := g.AddCheckBox("x310 y298 w52", "Shift")
        this.chkStepAlt := g.AddCheckBox("x366 y298 w45", "Alt")

        g.AddText("x38 y330 w40", "Tecla:")
        this.edtStepKey := g.AddEdit("x80 y327 w110", "")
        this.btnCaptureStep := g.AddButton("x196 y326 w75 h24", "Capturar")
        this.btnCaptureStep.OnEvent("Click", (*) => this._CaptureSingleKey(this.edtStepKey, this.btnCaptureStep))

        this.ddlStepMouse := g.AddDropDownList("x80 y327 w190 Choose1 Hidden", ActionEditor.MOUSE_LABELS)

        this.lblStepMs := g.AddText("x282 y330 w115", "Atraso após (ms):")
        this.edtStepMs := g.AddEdit("x400 y327 w60 Number", "100")

        btnAddStep := g.AddButton("x468 y325 w72 h26", "+ Add")
        btnAddStep.OnEvent("Click", (*) => this._AddStep())

        g.AddText("x38 y360 w495 c666666", "Dica: Em 'Clicar Tecla', o campo ms adiciona pausa automática depois do clique (0 = imediato).")

        ; Modo de execução da macro
        g.AddText("x28 y400 w130", "Execução da Macro:")
        this.ddlMacroMode := g.AddDropDownList("x162 y397 w260 Choose1", [
            "Executar 1 vez ao pressionar",
            "Repetir enquanto segurar o botão",
            "Alternar Loop Liga/Desliga (Toggle)"
        ])

        ; Sai das abas para botões inferiores
        this.tab.UseTab()

        btnSave := g.AddButton("x358 y452 w110 h30 Default", "Salvar Ação")
        btnSave.OnEvent("Click", (*) => this._OnSave())

        btnCancel := g.AddButton("x476 y452 w90 h30", "Cancelar")
        btnCancel.OnEvent("Click", (*) => this.Close())

        this.gui := g
    }

    _PopulateFromMapping() {
        this.edtName.Value := this.mapping.Get("name", "")
        this.chkEnabled.Value := this.mapping.Get("enabled", 1) ? 1 : 0

        act := this.mapping["action"]
        t := act.Get("type", "key")
        mode := act.Get("triggerMode", "hold")

        ; Preenche dados de todas as abas com valores sensatos
        this.edtKey.Value := act.Get("key", "")
        this.edtKeyTurbo.Value := String(act.Get("turboMs", 120))
        this.ddlKeyMode.Choose(ActionEditor._KeyModeToIdx(mode))

        this.edtComboKey.Value := act.Get("key", "")
        this.edtComboTurbo.Value := String(act.Get("turboMs", 120))
        this.ddlComboMode.Choose(ActionEditor._ComboModeToIdx(mode))
        mods := act.Get("modifiers", [])
        for m in mods {
            ml := StrLower(m)
            if (ml = "ctrl")
                this.chkModCtrl.Value := 1
            else if (ml = "shift")
                this.chkModShift.Value := 1
            else if (ml = "alt")
                this.chkModAlt.Value := 1
            else if (ml = "win")
                this.chkModWin.Value := 1
        }

        mb := act.Get("mouseButton", "LButton")
        mbIdx := 1
        for i, code in ActionEditor.MOUSE_CODES {
            if (code = mb) {
                mbIdx := i
                break
            }
        }
        this.ddlMouseBtn.Choose(mbIdx)
        this.ddlMouseMode.Choose(ActionEditor._MouseModeToIdx(mode))
        this.edtMouseTurbo.Value := String(act.Get("turboMs", 100))

        this.macroSteps := ConfigManager.DeepClone(act.Get("steps", []))
        this.ddlMacroMode.Choose(ActionEditor._MacroModeToIdx(mode))
        this._RefreshStepList()

        ; Seleciona aba correspondente
        switch t {
            case "key":   this.tab.Choose(1)
            case "combo": this.tab.Choose(2)
            case "mouse": this.tab.Choose(3)
            case "macro": this.tab.Choose(4)
            default:      this.tab.Choose(1)
        }

        this._UpdateModeStates()
        this._UpdateStepBuilderUI()
    }

    _ApplyCommonKey() {
        txt := this.ddlKeyCommon.Text
        if (txt != "")
            this.edtKey.Value := txt
    }

    _UpdateModeStates() {
        this.edtKeyTurbo.Enabled := (this.ddlKeyMode.Value = 4)
        this.edtComboTurbo.Enabled := (this.ddlComboMode.Value = 4)
        this.edtMouseTurbo.Enabled := (this.ddlMouseMode.Value = 5)
    }

    _UpdateStepBuilderUI() {
        idx := this.ddlStepKind.Value
        isWait := (idx = 2)
        isMouse := (idx = 5)
        isKey := (idx = 1 || idx = 3 || idx = 4)

        this.edtStepKey.Visible := isKey
        this.btnCaptureStep.Visible := isKey
        this.chkStepCtrl.Visible := isKey
        this.chkStepShift.Visible := isKey
        this.chkStepAlt.Visible := isKey
        this.ddlStepMouse.Visible := isMouse

        if (isWait) {
            this.lblStepMs.Text := "Esperar (ms):"
            if (this.edtStepMs.Value = "" || this.edtStepMs.Value = "0")
                this.edtStepMs.Value := "250"
        } else {
            this.lblStepMs.Text := "Atraso após (ms):"
        }
    }

    _CaptureSingleKey(targetEdit, targetBtn) {
        if (this.activeHook) {
            try this.activeHook.Stop()
            this.activeHook := ""
        }
        oldText := targetBtn.Text
        targetBtn.Text := "Aperte a tecla..."
        targetBtn.Enabled := false

        ih := InputHook("T5")
        ih.VisibleNonText := false
        ih.KeyOpt("{All}", "E")
        this.activeHook := ih
        ih.Start()
        ih.Wait()
        this.activeHook := ""

        if !this.gui
            return

        targetBtn.Text := oldText
        targetBtn.Enabled := true

        if (ih.EndReason = "EndKey" && ih.EndKey != "") {
            targetEdit.Value := ih.EndKey
        }
    }

    _CaptureCombo() {
        if (this.activeHook) {
            try this.activeHook.Stop()
            this.activeHook := ""
        }
        oldText := this.btnCaptureCombo.Text
        this.btnCaptureCombo.Text := "Aperte o atalho..."
        this.btnCaptureCombo.Enabled := false

        ih := InputHook("T5")
        ih.VisibleNonText := false
        ih.KeyOpt("{All}", "E")
        ih.KeyOpt("{LCtrl}{RCtrl}{LShift}{RShift}{LAlt}{RAlt}{LWin}{RWin}", "-E")
        this.activeHook := ih
        ih.Start()
        ih.Wait()
        this.activeHook := ""

        if !this.gui
            return

        this.btnCaptureCombo.Text := oldText
        this.btnCaptureCombo.Enabled := true

        if (ih.EndReason = "EndKey" && ih.EndKey != "") {
            mods := ih.EndMods
            this.chkModCtrl.Value := InStr(mods, "^") ? 1 : 0
            this.chkModShift.Value := InStr(mods, "+") ? 1 : 0
            this.chkModAlt.Value := InStr(mods, "!") ? 1 : 0
            this.chkModWin.Value := InStr(mods, "#") ? 1 : 0
            this.edtComboKey.Value := ih.EndKey
        }
    }

    _AddStep() {
        idx := this.ddlStepKind.Value
        msVal := (this.edtStepMs.Value != "") ? Integer(this.edtStepMs.Value) : 0

        if (idx = 2) {
            ; Aguardar tempo (ms)
            if (msVal <= 0)
                msVal := 100
            this.macroSteps.Push(Map("kind", "wait", "ms", msVal))
        } else if (idx = 5) {
            ; Clique de mouse
            mCode := ActionEditor.MOUSE_CODES[this.ddlStepMouse.Value]
            this.macroSteps.Push(Map(
                "kind", "mouse",
                "mouseButton", mCode,
                "holdMs", 30,
                "delayAfterMs", Max(0, msVal)
            ))
        } else {
            k := Trim(this.edtStepKey.Value)
            if (k = "") {
                MsgBox("Informe ou capture uma tecla antes de adicionar o passo.", "Macro", "Icon!")
                return
            }
            mods := []
            if (this.chkStepCtrl.Value)
                mods.Push("Ctrl")
            if (this.chkStepShift.Value)
                mods.Push("Shift")
            if (this.chkStepAlt.Value)
                mods.Push("Alt")

            kind := (idx = 1) ? "tap" : (idx = 3 ? "keydown" : "keyup")
            this.macroSteps.Push(Map(
                "kind", kind,
                "key", k,
                "modifiers", mods,
                "holdMs", 35,
                "delayAfterMs", Max(0, msVal)
            ))
        }

        this._RefreshStepList()
    }

    _MoveStep(delta) {
        row := this.lvSteps.GetNext()
        if (row <= 0)
            return
        newIdx := row + delta
        if (newIdx < 1 || newIdx > this.macroSteps.Length)
            return
        tmp := this.macroSteps[row]
        this.macroSteps[row] := this.macroSteps[newIdx]
        this.macroSteps[newIdx] := tmp
        this._RefreshStepList(newIdx)
    }

    _RemoveStep() {
        row := this.lvSteps.GetNext()
        if (row <= 0 || row > this.macroSteps.Length)
            return
        this.macroSteps.RemoveAt(row)
        this._RefreshStepList(Min(row, this.macroSteps.Length))
    }

    _ClearSteps() {
        this.macroSteps := []
        this._RefreshStepList()
    }

    _RefreshStepList(selectRow := 0) {
        this.lvSteps.Delete()
        for i, step in this.macroSteps {
            kind := step.Get("kind", "tap")
            kindLabel := ""
            targetLabel := ""
            infoLabel := ""
            switch kind {
                case "wait":
                    kindLabel := "Aguardar"
                    targetLabel := "Pausa"
                    infoLabel := step.Get("ms", 100) " ms"
                case "tap":
                    kindLabel := "Clicar Tecla"
                    targetLabel := ConfigManager.FormatStepShort(step)
                    after := step.Get("delayAfterMs", 0)
                    infoLabel := (after > 0) ? "Atraso após: " after " ms" : "Imediato"
                case "keydown":
                    kindLabel := "Segurar Tecla"
                    targetLabel := ConfigManager.FormatStepShort(step)
                    infoLabel := "Atraso após: " step.Get("delayAfterMs", 10) " ms"
                case "keyup":
                    kindLabel := "Soltar Tecla"
                    targetLabel := ConfigManager.FormatStepShort(step)
                    infoLabel := "Atraso após: " step.Get("delayAfterMs", 10) " ms"
                case "mouse":
                    kindLabel := "Mouse"
                    targetLabel := ConfigManager.MouseFriendlyName(step.Get("mouseButton", "LButton"))
                    after := step.Get("delayAfterMs", 0)
                    infoLabel := (after > 0) ? "Atraso após: " after " ms" : "Imediato"
            }
            this.lvSteps.Add(, String(i), kindLabel, targetLabel, infoLabel)
        }
        if (selectRow >= 1 && selectRow <= this.macroSteps.Length)
            this.lvSteps.Modify(selectRow, "Select Focus Vis")
    }

    _OnSave() {
        name := Trim(this.edtName.Value)
        if (name = "")
            name := this.mapping.Get("inputLabel", "Botão")

        this.mapping["name"] := name
        this.mapping["enabled"] := this.chkEnabled.Value ? 1 : 0

        act := ConfigManager.CreateDefaultAction()
        tabIdx := this.tab.Value

        switch tabIdx {
            case 1: ; Tecla Simples
                k := Trim(this.edtKey.Value)
                if (k = "") {
                    MsgBox("Informe ou capture uma tecla na aba 'Tecla Simples'.", "Ação incompleta", "Icon!")
                    return
                }
                act["type"] := "key"
                act["key"] := k
                act["triggerMode"] := ActionEditor._IdxToKeyMode(this.ddlKeyMode.Value)
                act["turboMs"] := Max(20, Integer(this.edtKeyTurbo.Value != "" ? this.edtKeyTurbo.Value : 120))

            case 2: ; Combinação
                mods := []
                if (this.chkModCtrl.Value)
                    mods.Push("Ctrl")
                if (this.chkModShift.Value)
                    mods.Push("Shift")
                if (this.chkModAlt.Value)
                    mods.Push("Alt")
                if (this.chkModWin.Value)
                    mods.Push("Win")
                k := Trim(this.edtComboKey.Value)
                if (k = "" && mods.Length = 0) {
                    MsgBox("Selecione pelo menos um modificador ou uma tecla principal.", "Ação incompleta", "Icon!")
                    return
                }
                act["type"] := "combo"
                act["modifiers"] := mods
                act["key"] := k
                act["triggerMode"] := ActionEditor._IdxToComboMode(this.ddlComboMode.Value)
                act["turboMs"] := Max(25, Integer(this.edtComboTurbo.Value != "" ? this.edtComboTurbo.Value : 120))

            case 3: ; Mouse
                act["type"] := "mouse"
                act["mouseButton"] := ActionEditor.MOUSE_CODES[this.ddlMouseBtn.Value]
                act["triggerMode"] := ActionEditor._IdxToMouseMode(this.ddlMouseMode.Value)
                act["turboMs"] := Max(25, Integer(this.edtMouseTurbo.Value != "" ? this.edtMouseTurbo.Value : 100))

            case 4: ; Macro / Sequência
                if (this.macroSteps.Length = 0) {
                    MsgBox("Adicione pelo menos um passo na sequência da macro.", "Macro vazia", "Icon!")
                    return
                }
                act["type"] := "macro"
                act["steps"] := ConfigManager.DeepClone(this.macroSteps)
                act["triggerMode"] := ActionEditor._IdxToMacroMode(this.ddlMacroMode.Value)
        }

        this.mapping["action"] := act
        saved := this.mapping
        cb := this.onSaveCallback

        this.Close()
        if (cb)
            cb.Call(saved)
    }

    static _KeyModeToIdx(m) {
        switch m {
            case "hold":   return 1
            case "tap":    return 2
            case "toggle": return 3
            case "turbo":  return 4
            default:       return 1
        }
    }

    static _IdxToKeyMode(i) {
        static arr := ["hold", "tap", "toggle", "turbo"]
        return arr[Max(1, Min(4, i))]
    }

    static _ComboModeToIdx(m) {
        switch m {
            case "tap":    return 1
            case "hold":   return 2
            case "toggle": return 3
            case "turbo":  return 4
            default:       return 1
        }
    }

    static _IdxToComboMode(i) {
        static arr := ["tap", "hold", "toggle", "turbo"]
        return arr[Max(1, Min(4, i))]
    }

    static _MouseModeToIdx(m) {
        switch m {
            case "hold":   return 1
            case "tap":    return 2
            case "double": return 3
            case "toggle": return 4
            case "turbo":  return 5
            default:       return 1
        }
    }

    static _IdxToMouseMode(i) {
        static arr := ["hold", "tap", "double", "toggle", "turbo"]
        return arr[Max(1, Min(5, i))]
    }

    static _MacroModeToIdx(m) {
        switch m {
            case "once":        return 1
            case "repeat_hold": return 2
            case "toggle_loop": return 3
            default:            return 1
        }
    }

    static _IdxToMacroMode(i) {
        static arr := ["once", "repeat_hold", "toggle_loop"]
        return arr[Max(1, Min(3, i))]
    }
}
