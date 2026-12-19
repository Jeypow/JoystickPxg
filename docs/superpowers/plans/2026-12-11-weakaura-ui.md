# JoystickPxg WeakAuras-Style Unified UI Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Substituir a janela principal atual do JoystickPxg por uma interface unificada estilo WeakAuras (árvore de grupos/widgets com drag-and-drop à esquerda + painel contextual com abas à direita), utilizando estritamente a paleta de 3 cores do projeto com fundo levemente transparente, e adicionando dimensões `w×h`, transparência por widget, escala e arraste por grupo, ícones personalizáveis e temporizador com fade.

**Architecture:** Modularização em camadas claras de AutoHotkey v2 nativo: `ConfigManager` estendido para `widgetGroups` e novas propriedades visuais; `RotationWindow`/`RotationManager` estendidos para retângulos `w×h`, escala do grupo, opacidade, modos de exibição de cooldown (`always`, `only_when_ready`, `fade_in_during_cd`) e arraste conjunto; novos módulos de UI `ThemeHelper`, `SidebarTree` e `InspectorPanel` orquestrados pela nova `MainWindow`.

**Tech Stack:** AutoHotkey v2.0 (`AutoHotkey64.exe`), Win32 APIs (`TreeView`, `ImageList`, `DwmSetWindowAttribute`, `uxtheme`, `WinSetTransparent`), GDI+ (`gdiplus.dll`), testes automatizados em `tests/*.ahk`.

**Spec:** `docs/superpowers/specs/2026-12-11-weakaura-ui-design.md`

## Global Constraints
- 100% AutoHotkey v2.0 nativo, zero dependências externas.
- Paleta estrita de 3 cores: Slate escuro (`#1E293B`/`#334155`), Verde destaque (`#22C55E`), Claro neutro (`#F1F5F9`/`#94A3B8`).
- Fundo da janela principal levemente transparente (`mainWindowOpacity` 65–100%, padrão 88%).
- Ícones padrão da árvore: pasta simples para grupos e círculo simples para widgets (personalizáveis via arquivo de imagem sem travar o arquivo em disco).
- Retrocompatibilidade com perfis JSON antigos e com todas as 12 suítes de testes existentes (exceto ajuste pontual em `test_step_overrides.ahk` para o novo indicador na `MainWindow`).

## Review Focus
1. **Drag-and-drop cancelado / solto sobre si mesmo ou fora da árvore:** soltar um widget sobre si mesmo, fora da janela ou pressionar `Esc` não deve mover nem corromper nenhum grupo.
2. **Escala do grupo extrema + dimensões mínimas/máximas:** widgets com `widgetWidth`/`widgetHeight` pequenos dentro de grupo com escala `40%` devem respeitar piso seguro (`>= 16px`) sem divisão por zero ou erro GDI+.
3. **Cooldown `fade_in_during_cd` com `totalMs = 0` ou múltiplos slots (`step_cycle`):** não deve gerar divisão por zero; quando apenas 1 de N slots está em cooldown em `only_when_ready`, os outros slots prontos permanecem visíveis.
4. **Exclusão de widget ou grupo enquanto overlays estão abertos:** excluir grupo mantém os widgets soltos sem crash; excluir widget fecha seu overlay, limpa `widgetGroups` e atualiza a árvore/inspetor sem referência pendente.
5. **Reabertura automática no startup / troca de perfil:** ao trocar de perfil, fecha overlays do perfil anterior e abre automaticamente os grupos com `visible = 1` e widgets soltos com `widgetVisible = 1` do novo perfil (sem abrir itens inválidos ou macros não-`step_cycle`).

---

### Task 1: Modelo de Dados de Grupos, Dimensões, Opacidade, Fade e Ícones (`ConfigManager`)

**Files:**
- Modify: `src/core/ConfigManager.ahk`
- Create: `tests/test_widget_groups.ahk`

**Interfaces:**
- Produces on `ConfigManager`:
  - `static COOLDOWN_DISPLAY_MODES := ["always", "only_when_ready", "fade_in_during_cd"]`
  - `static NormalizeCooldownDisplayMode(mode)`
  - `GetMainWindowOpacity()`, `SetMainWindowOpacity(pct)`
  - `ListWidgetGroups()` -> Array of group Maps
  - `GetWidgetGroup(groupId)` -> Map or `""`
  - `FindWidgetGroupId(mappingId)` -> groupId or `""`
  - `CreateWidgetGroup(name)` -> group Map
  - `RenameWidgetGroup(groupId, newName)` -> Bool
  - `DeleteWidgetGroup(groupId)` -> Bool
  - `MoveWidgetToGroup(mappingId, targetGroupId := "")` -> Bool
  - `SetGroupScale(groupId, scalePct)` -> Bool
  - `SetGroupExpanded(groupId, expanded)` -> Bool
  - `SetGroupVisible(groupId, visible)` -> Bool
  - `SetGroupDragTogether(groupId, enabled)` -> Bool
  - `SetGroupIcon(groupId, iconPath)` -> Bool
  - `SetWidgetVisible(mappingId, visible)` -> Bool
  - `SetWidgetIcon(mappingId, iconPath)` -> Bool

- [ ] **Step 1:** Criar `tests/test_widget_groups.ahk` cobrindo CRUD de grupos, pertencimento exclusivo (`MoveWidgetToGroup` entre grupos e para `""`), migração única de `widgetPacks` antigos, remoção automática ao excluir mapeamento, `SetGroupScale` (clamp 40..200), `SetGroupIcon`/`SetWidgetIcon`, `NormalizeCooldownDisplayMode` e `mainWindowOpacity` (clamp 65..100).
- [ ] **Step 2:** Executar `tests/test_widget_groups.ahk` para confirmar falha RED.
- [ ] **Step 3:** Implementar os métodos em `src/core/ConfigManager.ahk` (incluindo `_EnsureWidgetGroups()` com migração única de `widgetPacks` e limpeza em `RemoveMapping`).
- [ ] **Step 4:** Executar `tests/test_widget_groups.ahk` e `tests/test_widget_packs.ahk` para confirmar GREEN (0 falhas).

---

### Task 2: Motor de Overlays — `w×h`, Escala de Grupo, Opacidade, Fade e Arraste de Grupo (`RotationWindow` & `RotationManager`)

**Files:**
- Modify: `src/ui/RotationWindow.ahk`
- Modify: `src/ui/RotationManager.ahk`
- Create: `tests/test_widget_fade_groups.ahk`

**Interfaces:**
- Consumes: `ConfigManager` group APIs from Task 1.
- Produces on `RotationWindow`:
  - `GetWidgetDimensions()` -> `{ w, h, baseW, baseH, scale }`
  - `GetWidgetOpacity()` -> Integer `10..100`
  - `GetCooldownDisplayMode()` -> String
  - `GetFadeDurationMs()` -> Integer
  - `static ComputeCooldownVisualState(cdInfo, displayMode, baseOpacity, fadeDurationMs := 300, elapsedSinceReadyMs := 999999)` -> `{ opacityFactor, showCooldownOverlay, showTimerText, isHidden }`
  - `SetGroupDragHook(onDragDeltaCb)`
  - `StartVisualCooldownPreview(durationSec)`
- Produces on `RotationManager`:
  - `OpenGroup(groupId, replaceExisting := false)` -> Integer (count opened)
  - `CloseGroup(groupId)` -> Integer (count closed)
  - `ToggleGroupVisible(groupId)` -> Bool (new visible state)
  - `SetGroupScale(groupId, scalePct)` -> Bool
  - `MoveGroupByDelta(groupId, dx, dy, persist := true, skipMappingId := "")` -> Integer (count moved)
  - `AlignGroupToGrid(groupId)` -> Integer
  - `RestoreVisibleWidgets()` -> Integer (reabre grupos `visible=1` e widgets soltos `widgetVisible=1`)

- [ ] **Step 1:** Criar `tests/test_widget_fade_groups.ahk` testando `GetWidgetDimensions` com `w×h` + escala do grupo (incluindo piso `>= 16px`), `ComputeCooldownVisualState` para `always`, `only_when_ready`, `fade_in_during_cd` (incluindo `totalMs=0` e `showTimerText`), `OpenGroup`/`CloseGroup`/`ToggleGroupVisible`, `SetGroupScale`, `MoveGroupByDelta` e `RestoreVisibleWidgets`.
- [ ] **Step 2:** Executar `tests/test_widget_fade_groups.ahk` (RED).
- [ ] **Step 3:** Implementar alterações em `src/ui/RotationWindow.ahk` e `src/ui/RotationManager.ahk`.
- [ ] **Step 4:** Executar `tests/test_widget_fade_groups.ahk` e regressões de overlay (`test_widgets_shapes.ahk`, `test_cooldown.ahk`, `test_grid_layouts.ahk`, `test_circle_image.ahk`, `test_circle_style.ahk`) (GREEN).

---

### Task 3: Tema de 3 Cores + Gerador de Ícones GDI+ (`ThemeHelper`)

**Files:**
- Create: `src/ui/ThemeHelper.ahk`
- Create: `tests/test_weakaura_ui.ahk`

**Interfaces:**
- Produces on `ThemeHelper`:
  - `static COLOR_BG := "1E293B"`, `static COLOR_SURFACE := "334155"`, `static COLOR_ACCENT := "22C55E"`, `static COLOR_TEXT := "F1F5F9"`, `static COLOR_MUTED := "94A3B8"`
  - `static ApplyDarkWindow(guiObj, opacityPct := 100)`
  - `static ApplyDarkControl(ctrlObj)`
  - `static SetWindowOpacity(guiObj, opacityPct)`
  - `static CreateSimpleFolderIcon(size := 20)` -> `HICON`
  - `static CreateSimpleCircleIcon(size := 20, fillHex := "")` -> `HICON`
  - `static CreateImageIcon(imagePath, size := 20)` -> `HICON` (0 se inválido)

- [ ] **Step 1:** Iniciar `tests/test_weakaura_ui.ahk` com testes unitários do `ThemeHelper` (constantes de 3 cores, criação válida de `HICON` para pasta simples, círculo simples e imagem temporária sem travar o arquivo em disco, e `SetWindowOpacity`).
- [ ] **Step 2:** Executar `tests/test_weakaura_ui.ahk` (RED).
- [ ] **Step 3:** Implementar `src/ui/ThemeHelper.ahk`.
- [ ] **Step 4:** Executar `tests/test_weakaura_ui.ahk` (GREEN).

---

### Task 4: Árvore Lateral Estilo WeakAuras com Drag-and-Drop (`SidebarTree`)

**Files:**
- Create: `src/ui/SidebarTree.ahk`
- Modify: `tests/test_weakaura_ui.ahk`

**Interfaces:**
- Consumes: `ConfigManager`, `RotationManager`, `ThemeHelper`.
- Produces on `SidebarTree`:
  - `__New(parentGui, config, rotationMgr, executor, callbacks)`
  - `Refresh(preserveSelection := true)`
  - `SetFilter(text)`
  - `GetSelection()` -> `{ type: "group"|"widget"|"ungrouped"|"", id: "" }`
  - `SelectItem(type, id)`
  - `SetPressedHighlight(mappingId, isDown)`
  - `HandleDropOnNode(draggedWidgetId, targetItemHwnd)` -> Bool (método testável usado pelo handler `WM_LBUTTONUP`)
  - `GetMappingNodeLabel(mappingId)` -> String
  - `Resize(x, y, w, h)`
  - `Destroy()`

- [ ] **Step 1:** Adicionar testes em `tests/test_weakaura_ui.ahk` para `SidebarTree` (renderização de grupos + filhos + `Sem Grupo`, busca/filtro, `HandleDropOnNode` movendo widget entre grupos e para `Sem Grupo`, soltar sobre si mesmo sem erro, e destaque de override/pressionado).
- [ ] **Step 2:** Executar `tests/test_weakaura_ui.ahk` (RED).
- [ ] **Step 3:** Implementar `src/ui/SidebarTree.ahk` com `TreeView`, `ImageList` (ícones customizados + fallback pasta/círculo simples), drag-and-drop Win32 (`TVN_BEGINDRAG`/`WM_MOUSEMOVE`/`WM_LBUTTONUP`/`Esc`) e menu de contexto.
- [ ] **Step 4:** Executar `tests/test_weakaura_ui.ahk` (GREEN).

---

### Task 5: Painel Direito Contextual com Abas (`InspectorPanel`)

**Files:**
- Create: `src/ui/InspectorPanel.ahk`
- Modify: `tests/test_weakaura_ui.ahk`

**Interfaces:**
- Consumes: `ConfigManager`, `RotationManager`, `ThemeHelper`, `StepStyleDialog`, `StepOverridesDialog`, `DetectDialog`, `ActionEditor` (constantes `COMMON_KEYS`/`MOUSE_LABELS`).
- Produces on `InspectorPanel`:
  - `__New(parentGui, config, rotationMgr, executor, callbacks)`
  - `ShowGroup(groupId)`
  - `ShowWidget(mappingId)`
  - `ShowEmpty()`
  - `SyncCurrentFromConfig()`
  - `Resize(x, y, w, h)`
  - `CloseSubDialogs()`

- [ ] **Step 1:** Adicionar testes em `tests/test_weakaura_ui.ahk` para `InspectorPanel`: seleção de grupo exibe abas de grupo + slider de escala e atualiza `ConfigManager`/`RotationManager`; seleção de widget exibe abas (`Exibição`, `Ação / Gatilho`, `Macro / Passos`, `Temporizador & Fade`, `Geral`) e salva alterações de largura/altura, transparência, forma e modo de cooldown/fade.
- [ ] **Step 2:** Executar `tests/test_weakaura_ui.ahk` (RED).
- [ ] **Step 3:** Implementar `src/ui/InspectorPanel.ahk`.
- [ ] **Step 4:** Executar `tests/test_weakaura_ui.ahk` (GREEN).

---

### Task 6: Integração na Nova `MainWindow`, Tema Escuro nos Modais e Regressão Total

**Files:**
- Modify: `src/ui/MainWindow.ahk`
- Modify: `JoystickPxg.ahk`
- Modify: `src/ui/DetectDialog.ahk`, `src/ui/StepStyleDialog.ahk`, `src/ui/StepOverridesDialog.ahk`, `src/ui/DeviceMonitor.ahk`, `src/ui/ActionEditor.ahk`
- Modify: `tests/test_step_overrides.ahk` e `#Include` dos testes que incluem `MainWindow.ahk`
- Modify: `tests/test_weakaura_ui.ahk`

**Interfaces:**
- Produces on `MainWindow`:
  - Mantém `AttachInputManager`, `Show`, `HideToTray`, `ToggleActive`, `RefreshUI`, `rotationMgr`, `rotationMenu`, e adiciona `GetMappingDisplaySummary(mappingId)` + restauração automática via `rotationMgr.RestoreVisibleWidgets()` ao exibir/trocar perfil + controle de transparência da janela.

- [ ] **Step 1:** Adicionar testes de integração em `tests/test_weakaura_ui.ahk` para `MainWindow` (split-view, transparência da janela aplicada via `mainWindowOpacity`, restauração automática de grupo visível no startup/troca de perfil, e `GetMappingDisplaySummary` refletindo override ativo).
- [ ] **Step 2:** Implementar a nova `MainWindow.ahk`, atualizar `JoystickPxg.ahk` com os novos `#Include`, aplicar `ThemeHelper.ApplyDarkWindow` nos modais auxiliares e atualizar `tests/test_step_overrides.ahk` + `#Include` dos demais testes.
- [ ] **Step 3:** Validar `JoystickPxg.ahk /validate` (`EXIT=0`) e executar TODAS as suítes de testes (todas as 12 existentes + 3 novas = 15 suítes) confirmando `ALL_OK=True` e `0 failed`.
