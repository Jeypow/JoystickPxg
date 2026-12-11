# JoystickPxg — Design da Nova Interface Unificada Estilo WeakAuras

**Data:** 2026-12-11  
**Status:** Pronto para aprovação (revisado)  
**Plataforma:** Windows / AutoHotkey v2.0 nativo (zero dependências externas)

---

## 1. Intenção e Motivação

O JoystickPxg evoluiu de um mapeador de controle estilo JoyToKey para uma plataforma completa de **HUD Widgets interativos + mapeamento de controle + macros cíclicas + cooldowns + grid de alinhamento + grupos**. A interface atual (tabela plana estilo JoyToKey + múltiplos modais e submenus) ficou limitada para gerenciar dezenas de widgets e suas customizações visuais e comportamentais.

O objetivo deste projeto é **substituir a janela principal atual do JoystickPxg** por uma central unificada inspirada no addon **WeakAuras (WoW)**:
- **Esquerda:** árvore hierárquica com **Grupos expansíveis** (dropdown `▸`/`▾`) e **Widgets / Botões**, permitindo **arrastar e soltar** widgets para dentro ou fora de grupos e alternar visibilidade com 1 clique.
- **Direita:** painel contextual com abas onde **todas as customizações** do Grupo ou Widget selecionado ficam acessíveis diretamente (sem precisar ficar caçando submenus ou reabrindo modais para cada ajuste).
- **Novos recursos integrados:** largura e altura independentes, transparência configurável por widget, escala e arraste em conjunto por grupo, ícones personalizáveis na árvore e modos de exibição de temporizador com **fade** (incluindo ocultar durante cooldown e reaparecer em fade enquanto carrega).

---

## 2. Objetivos, Não-Objetivos e Anti-Objetivos

### Objetivos
1. Substituir a janela principal atual (`MainWindow`) pelo layout split-view estilo WeakAuras, integrando perfis, janela alvo, envio, deadzone, ligar/pausar (`Ctrl+Alt+P`), Grid, Trava de Widgets e Monitor HID.
2. Árvore esquerda com busca, grupos expansíveis, ícones personalizáveis (fallback: **pasta simples** para grupos e **círculo simples** para widgets), toggle de visibilidade (exibir/ocultar na tela) e **drag-and-drop** de widgets para dentro/fora de grupos.
3. Painel direito contextual:
   - **Grupo selecionado:** exibir/ocultar grupo, arrastar o grupo inteiro na tela, redimensionar o grupo (escala aplicada a todos os widgets dentro dele), alinhar ao grid, renomear, alterar ícone, excluir.
   - **Widget selecionado:** abas `Exibição`, `Ação / Gatilho`, `Macro / Passos`, `Temporizador & Fade`, `Geral`, reunindo todas as customizações existentes + novas opções.
4. Estender o motor visual (`RotationWindow` / `RotationManager`) para suportar:
   - Largura (`widgetWidth`) e altura (`widgetHeight`) independentes (com opção de manter proporção) + multiplicador de escala do grupo pai.
   - Transparência/opacidade configurável por widget (`widgetOpacity`, 10%–100%).
   - Modos extensíveis de exibição de temporizador/cooldown: `always`, `only_when_ready` e `fade_in_during_cd`, com suporte a fade suave.
   - Arraste sincronizado de grupo inteiro (`dragTogether`).
5. Identidade visual limpa com **exatamente 3 cores** herdadas do projeto + **fundo da janela levemente transparente**.
6. Preservar 100% dos recursos existentes (XInput, HID RawInput, WinMM, KeyboardSync, step_cycle, step overrides, fotos em RAM, GridOverlay, layouts salvos) e migrar perfis JSON antigos sem perda de dados.

### Não-Objetivos
- Não reescrever o app em Electron, WebView2 ou outra runtime externa; tudo permanece **AutoHotkey v2.0 nativo** com Win32/GDI+.
- Não introduzir scripts de usuário (Lua/custom code) nem condições complexas de jogo (ex: leitura de memória/tela) nesta fase.
- Não criar subgrupos aninhados recursivamente (profundidade fixa de 1 nível: `Grupo -> Widgets`, além de `Widgets Sem Grupo`). *(Decisão técnica do arquiteto — suficiente para a organização desejada e mantém drag-and-drop simples e previsível.)*

### Anti-Objetivos (o que seria falha mesmo funcionando tecnicamente)
- Janela principal com "carnaval de cores" — deve respeitar rigorosamente a paleta de 3 cores do projeto.
- Drag-and-drop frágil que trava ou perde widgets ao soltar fora de um alvo válido.
- Quebrar perfis JSON existentes ou exigir reconfiguração manual dos botões já salvos.
- Deixar a tela pesada/piscando durante o fade do cooldown ou ao arrastar um grupo inteiro.

---

## 3. Identidade Visual e Paleta (3 Cores + Transparência)

A interface adota estritamente a paleta de **3 cores** já usada pelos widgets do JoystickPxg:

1. **Slate escuro (`#1E293B` / `#334155`):** fundo principal da janela, sidebar, cartões e controles.
2. **Verde destaque (`#22C55E`):** seleção ativa, abas ativas, status `ATIVO`, indicador de visibilidade ligada, botões primários e barra de progresso/sliders.
3. **Claro neutro (`#F1F5F9` / `#94A3B8`):** textos principais, rótulos secundários e bordas sutis.

**Fundo levemente transparente:**
- A janela principal usa `WinSetTransparent(alpha, hwnd)` com valor padrão configurável em `settings.json` (`mainWindowOpacity`, padrão `88` = `224/255`, ajustável entre `65%` e `100%`).
- Nota de implementação Win32/AHK v2: `WinSetTransparent` aplica transparência uniforme e leve à janela inteira sem exigir OwnerDraw de toda a árvore Win32, mantendo legibilidade e desempenho nativo. Aplicamos também tema escuro nativo do Windows (`DwmSetWindowAttribute` `DWMWA_USE_IMMERSIVE_DARK_MODE` + `uxtheme` `SetWindowTheme(..., "DarkMode_Explorer", ...)` quando suportado pelo Windows 10/11) para barra de título, scrollbars e controles ficarem coerentes com o Slate escuro. *(Decisão técnica do arquiteto.)*

**Ícones da árvore (Grupos e Widgets):**
- Cada Grupo e cada Widget tem uma opção de alterar seu ícone (escolher imagem `.png`/`.jpg`/`.ico`/`.bmp` via seletor de arquivo, ou restaurar para o padrão).
- **Ícone padrão quando não personalizado:**
  - **Grupo:** ícone simples de **pasta** (desenhado em GDI+ na cor Claro/Slate da paleta, sem efeitos chamativos).
  - **Widget:** ícone simples de **círculo** (desenhado em GDI+ na paleta, ou preenchido na cor do widget quando personalizado).
- Ícones são carregados em um `ImageList` (`IL_Create` / GDI+ `HBITMAP`/`HICON` 20×20) usado pela árvore esquerda, mantendo a lista leve e sem travar arquivos em disco (clonagem em RAM igual ao `_imgCache` já existente).

---

## 4. Modelo de Dados e Persistência (`ConfigManager`)

Todas as extensões são retrocompatíveis com perfis JSON antigos.

### 4.1 Grupos de Widgets (`currentProfile["widgetGroups"]`)
A nova interface estilo WeakAuras e o menu principal operam sobre **Grupos hierárquicos** em `currentProfile["widgetGroups"]`. O campo legado `currentProfile["widgetPacks"]` e sua API `*WidgetPack*` permanecem intactos e separados para preservar 100% de compatibilidade com perfis e testes legados (`test_widget_packs.ahk`) — *(decisão técnica do arquiteto)*:

```json
"widgetGroups": [
  {
    "id": "grp_1733910000_1234",
    "name": "Rotação de Hunt",
    "expanded": 1,
    "visible": 1,
    "scale": 100,
    "dragTogether": 1,
    "icon": "",
    "widgetIds": ["m_1", "m_2"]
  }
]
```

**Regras de negócio dos Grupos:**
- **Pertencimento exclusivo na árvore (1 grupo por widget):** como o usuário arrasta um widget *para dentro* ou *para fora* de um grupo, cada widget pertence a **no máximo 1 grupo** (ou nenhum, aparecendo em "Sem Grupo"). Mover um widget para o Grupo B remove-o automaticamente do Grupo A.
- **Migração única de `widgetPacks` antigos:** ao carregar um perfil que possui `widgetPacks` mas ainda não possui a chave `widgetGroups`, cada pack é convertido uma única vez em um grupo em `widgetGroups` (se um widget estava em mais de um pack antigo, fica no primeiro grupo encontrado), sem sincronia bidirecional posterior com `widgetPacks`.
- **Restauração automática de visibilidade (decisão do usuário):** ao iniciar o JoystickPxg ou ao trocar de perfil, todos os grupos com `"visible": 1` e widgets soltos com `"widgetVisible": 1` são **reabertos automaticamente na tela** (na posição salva).
- **Ativação automática de HUD em botões compatíveis *(decisão técnica do arquiteto)*:** ao alternar visibilidade (`Exibir na tela`) de um mapeamento compatível (`key`, `combo`, `mouse` ou macro `step_cycle`) ou ao exibi-lo via grupo, se `syncRotation` estiver `0`, ele é promovido automaticamente para `syncRotation = 1`. Macros não-`step_cycle` (`once`/`repeat_hold`/`toggle_loop`) continuam listadas na árvore como botões puros de controle (sem overlay visual).
- **Exclusão de grupo:** remove o grupo e devolve seus widgets para "Sem Grupo" (não exclui os widgets).
- **Exclusão de widget (`RemoveMapping`):** remove automaticamente o `mappingId` do grupo que o continha (e de `widgetPacks`, layouts e overrides).
- **Escala do grupo (`scale`):** inteiro de `40` a `200` (padrão `100` = 100%). Atua como multiplicador sobre o tamanho base (`widgetWidth`, `widgetHeight`) de todos os widgets daquele grupo. Não destrói o tamanho base individual de cada widget (ao retirar um widget do grupo, ele volta ao seu tamanho base de 100%). *(Decisão técnica do arquiteto — evita erro cumulativo de arredondamento ao mover o slider várias vezes.)*

### 4.2 Novos campos no `mapping["action"]` (e `mapping`)
Todos opcionais com fallback seguro para perfis antigos:
- `widgetWidth` (int, `22..240`, fallback: `rotationCircleSize` ou `50`)
- `widgetHeight` (int, `22..240`, fallback: `rotationCircleSize` ou `50`)
- `widgetLockRatio` (0/1, padrão `1` — quando `1`, alterar largura atualiza altura igualmente)
- `widgetOpacity` (int, `10..100`, padrão `50` — preserva o padrão histórico de 50% de opacidade)
- `cooldownDisplayMode` (string enum, padrão `"always"`):
  - `"always"`: sempre visível, exibindo contagem regressiva durante o cooldown.
  - `"only_when_ready"`: visível quando pronto (CD zerado); oculto (alpha 0) enquanto o CD está ativo; reaparece quando o CD zera.
  - `"fade_in_during_cd"`: some imediatamente (alpha 0) ao acionar e reaparece gradualmente em fade de `0%` até `widgetOpacity` proporcionalmente ao progresso `(1 - remainingMs / totalMs)` até zerar.
- `fadeDurationMs` (int, `0..2000`, padrão `300` — duração da transição de fade ao reaparecer/sumir em `only_when_ready` e ao finalizar cooldown).
- `widgetIcon` (string caminho de arquivo no `mapping`, padrão `""` — vazio usa ícone simples de círculo na árvore).
- `widgetVisible` (0/1 no `mapping`, padrão `0` — persiste se um widget solto sem grupo estava aberto para reabrir automaticamente no startup/troca de perfil).

### 4.3 Configurações globais (`settings.json`)
- `mainWindowOpacity` (int `65..100`, padrão `88`).

---

## 5. Arquitetura da Interface Principal (`MainWindow`)

A `MainWindow` é redesenhada (tamanho inicial sugerido `1060×640`, redimensionável `+Resize +MinSize920x560`) com 3 áreas principais:

### 5.1 Cabeçalho / Barra Superior Compacta
- **MenuBar** mantida (`Widgets`) para acesso rápido a pacotes/grupos, layouts e ações globais (preserva compatibilidade com fluxos e testes existentes).
- **Linha superior (Perfil & Controle):**
  - `Perfil` (`DropDownList` + `Novo` + `Excluir`)
  - `Janela alvo` (`Edit` + aplicar ao perder foco / Enter)
  - `Envio` (`Event (Jogos)` / `Input (Rápido)`)
  - `Deadzone` (`Edit` numérico)
  - Transparência da janela (slider compacto ou campo `%`)
- **Linha de status & ações globais:**
  - Botão de estado `● ATIVO` / `■ PAUSADO (Ctrl+Alt+P)` (destaque Verde quando ativo)
  - Toggle `Grid` (liga/desliga `GridOverlay` e snap magnético)
  - Toggle `Travar Widgets` (bloqueia arraste/edição nos overlays)
  - `Monitor HID` (abre `DeviceMonitor`)
  - `Bandeja` (minimiza para tray)

### 5.2 Painel Esquerdo — Árvore de Grupos e Widgets (`SidebarTree`)
Implementado com `TreeView` nativo Win32 (`SysTreeView32` com `ImageList` customizada de 20×20, tema escuro Slate, sem linhas pontilhadas pesadas) + controles de ação acima:

- **Topo da sidebar:**
  - Campo de busca (`Edit`) com limpeza rápida (`✕`) que filtra grupos e widgets em tempo real.
  - 3 botões rápidos: `+ Grupo`, `+ Widget` (cria widget standalone e já seleciona no painel direito), `+ Controle` (abre `DetectDialog` e ao detectar cria e seleciona o mapeamento).
- **Estrutura da árvore:**
  - **Nós de Grupo** (raiz): `[▾/▸] [ícone pasta simples ou custom] [●/○ visível] Nome do Grupo (N)`
    - **Filhos do Grupo:** `[ícone círculo simples ou custom] [●/○ visível] Nome do Widget  [tecla]`
  - **Nó/Seção `Sem Grupo`** (sempre presente como alvo de soltura para retirar widgets de grupos):
    - Contém todos os widgets/botões que não pertencem a nenhum grupo.
- **Drag-and-Drop real na árvore (`TVN_BEGINDRAG` + `WM_MOUSEMOVE` + `WM_LBUTTONUP`):**
  - Somente itens de **Widget** podem ser arrastados (arrastar nó de grupo ou `Sem Grupo` é ignorado).
  - Durante o arraste, o alvo sob o cursor (`TVM_HITTEST`) é destacado com `TVM_SELECTITEM` (`TVGN_DROPHILITE`).
  - Ao soltar (`WM_LBUTTONUP`):
    - Sobre um **Grupo** ou sobre qualquer **Widget dentro de um Grupo**: move o widget para aquele Grupo, expande o grupo e seleciona o widget.
    - Sobre **`Sem Grupo`** ou sobre um widget fora de grupo (ou espaço vazio inferior da árvore): remove o widget do grupo atual (move para `Sem Grupo`).
    - Soltar fora da janela ou pressionar `Esc`: cancela o arraste sem alterações.
- **Atalhos na árvore:**
  - **Clique simples:** seleciona o Grupo ou Widget e carrega imediatamente suas opções no Painel Direito.
  - **Duplo clique** em um widget (ou botão 👁 dedicado na barra do item/menu de contexto): alterna visibilidade na tela (abre/fecha overlay).
  - **Clique direito (menu de contexto):** Exibir/Ocultar na tela, Renomear, Alterar Ícone, Duplicar, Mover para Grupo `▸`, Excluir.
- **Indicador ao vivo de botão pressionado / override:**
  - Quando `InputManager` reporta botão físico pressionado (`_OnRowHighlight`), o texto do nó na árvore ganha prefixo `● ` (e remove ao soltar).
  - Quando `ActionExecutor` ativa um override (`_OnOverridesChanged`), o resumo do nó/painel reflete `⚡ [Troca] ...`.

### 5.3 Painel Direito — Inspetor Contextual com Abas (`InspectorPanel`)
Alterna automaticamente conforme o tipo selecionado na árvore esquerda (sem abrir janelas pop-up para as edições do dia a dia; alterações salvam automaticamente e atualizam os overlays abertos em tempo real):

#### A) Quando um **Grupo** está selecionado
Cabeçalho: Ícone do grupo + Nome + contagem de widgets + botões rápidos `Exibir / Ocultar Grupo` e `Só este Grupo` (fecha outros widgets e exibe apenas este grupo).
- **Aba 1 — `Grupo`:**
  - Nome do grupo (`Edit` + aplicar)
  - Ícone do grupo (`Escolher Ícone...` / `Usar Pasta Padrão`)
  - Checkbox `Exibir grupo na tela` (sincronizado com `RotationManager.OpenGroup` / `CloseGroup`)
  - Checkbox `Arrastar qualquer widget move o grupo inteiro junto` (`dragTogether`)
  - Slider **`Tamanho / Escala do Grupo`** (`40%`–`200%`, mostra `%` atual) — redimensiona ao vivo todos os widgets do grupo
  - Botões: `+ Novo Widget neste Grupo`, `Excluir Grupo`
- **Aba 2 — `Posição & Grid`:**
  - Controles de deslocamento do grupo inteiro (`Mover X / Y` em passos ou coordenadas de referência + botões direcionais finos)
  - `Alinhar Grupo ao Grid Agora`
  - `Salvar Layout Atual...` / `Carregar Layout ▸`

#### B) Quando um **Widget / Botão** está selecionado
Cabeçalho: Ícone + Nome + origem (`XInput: X` ou `Widget livre`) + botão rápido `Exibir / Ocultar na Tela`.
- **Aba 1 — `Exibição`:**
  - Checkbox `Exibir como Widget na tela` (`syncRotation`)
  - Forma geométrica (`Círculo`, `Quadrado`, `Quadrado Arredondado`, `Triângulo`, `Losango`, `Hexágono`)
  - **Largura** (`Slider` + `Edit` numérico, `22–240 px`) e **Altura** (`Slider` + `Edit` numérico, `22–240 px`)
  - Checkbox `Manter proporção (Largura = Altura)`
  - **Transparência / Opacidade** (`Slider` + `%`, `10%–100%`)
  - Orientação (`Vertical` / `Horizontal` — relevante para widgets com múltiplos passos)
  - Texto interno (`Edit`), Cores (`Personalizar Cores / Foto...` abrindo `StepStyleDialog` ou controles diretos de cor/foto para widgets de ação única)
  - Ícone na barra lateral (`Alterar Ícone...` / `Usar Círculo Padrão`)
  - Posição `X` / `Y` + botão `Alinhar ao Grid`
- **Aba 2 — `Ação / Gatilho`:**
  - Botão do controle vinculado + botão `Detectar Botão do Controle` (reutiliza `DetectDialog`) ou `Desvincular (Widget livre)`
  - Tipo de ação (`Tecla Simples`, `Combinação`, `Mouse`, `Macro / Sequência`)
  - Campos dinâmicos conforme o tipo (reutilizando a mesma lógica e listas `COMMON_KEYS` / `MOUSE_LABELS` e captura via `InputHook` do `ActionEditor`)
  - Modo de disparo (`Hold` / `Tap` / `Toggle` / `Turbo` + intervalo ms)
- **Aba 3 — `Macro / Passos`:**
  - Lista de passos (`ListView`), botões `Subir`, `Descer`, `Remover`, `Limpar`, `Estilo do Passo...` (`StepStyleDialog`) e `Trocas de Botão...` (`StepOverridesDialog`)
  - Construtor de passo (Tipo, Ctrl/Shift/Alt, Tecla/Capturar, Mouse, Atraso ms, `+ Add`)
  - Modo da macro (`Sequência completa`, `Segurar`, `Repetir`, `Uma ação por clique / Rotação`)
- **Aba 4 — `Temporizador & Fade`:**
  - Cooldown do botão (valor numérico + unidade `seg` / `min`)
  - **Modo de exibição no temporizador** (`DropDownList` extensível):
    1. `Sempre visível (mostra contagem regressiva)` (`always`)
    2. `Exibir somente quando pronto (some ao acionar)` (`only_when_ready`)
    3. `Sumir ao acionar e reaparecer em fade carregando` (`fade_in_during_cd`)
  - Duração do fade de transição (`ms`, ex: `300 ms`)
  - Botão `Testar Temporizador` (aciona visualmente o cooldown no overlay aberto sem disparar tecla no jogo, para o usuário ver o efeito ao vivo)
- **Aba 5 — `Geral`:**
  - Nome do botão/widget
  - Checkbox `Ativado`
  - Grupo (`DropDownList` sincronizado com a árvore — alternativa acessível ao drag-and-drop)
  - Botões `Duplicar` e `Excluir`

*(Nota: `ActionEditor.ahk` continua existindo para modo `isOverrideMode` chamado pelo `StepOverridesDialog` e para compatibilidade com as suítes de testes existentes.)*

---

## 6. Comportamento dos Overlays (`RotationWindow` & `RotationManager`)

### 6.1 Largura, Altura e Escala do Grupo
- `RotationWindow.GetWidgetDimensions()` retorna `{ w, h }` considerando:
  - Base individual: `widgetWidth` / `widgetHeight` (com fallback para `rotationCircleSize`).
  - Multiplicador do grupo pai (se o widget pertencer a um grupo com `scale != 100`): `effW := Max(16, Round(baseW * groupScale / 100.0))`, `effH := Max(16, Round(baseH * groupScale / 100.0))`.
- `ComputeLayout()`, `_BuildShapePath(shape, left, top, w, h)`, `_GetShapePolygon(shape, left, top, w, h)`, `_HitTestShape(x, y, c, shape)` e `ComputeImageDrawRect(left, top, w, h, imgW, imgH, fitMode)` passam a aceitar `w` e `h` independentes (mantendo assinatura retrocompatível quando `h` é omitido -> `h := w`).
- Quando `SetGroupScale(groupId, scale)` é chamado no `RotationManager`, todas as `RotationWindow` abertas daquele grupo são imediatamente re-renderizadas com as novas dimensões.

### 6.2 Transparência Individual e Temporizador com Fade
- A opacidade base configurada do widget é `baseOpacity := widgetOpacity / 100.0` (padrão `0.50`).
- A função pura `RotationWindow.ComputeCooldownVisualState(cdInfo, displayMode, baseOpacity, fadeDurationMs, elapsedSinceReadyMs)` retorna `{ opacityFactor, showCooldownOverlay, showTimerText, isHidden }`:
  - **`always`**: `opacityFactor = 1.0`, `showCooldownOverlay = (remainingMs > 0)`, `showTimerText = (remainingMs > 0)`, `isHidden = false`. Comportamento idêntico ao atual (máscara escura + borda âmbar + contagem regressiva).
  - **`only_when_ready`**:
    - Enquanto `remainingMs > 0`: `opacityFactor = 0.0`, `showCooldownOverlay = false`, `showTimerText = false`, `isHidden = true` (totalmente invisível).
    - Ao zerar (`remainingMs = 0`): se `fadeDurationMs > 0` e acabou de zerar, `opacityFactor` sobe suavemente de `0.0 -> 1.0` durante `fadeDurationMs`; depois estabiliza em `1.0`. `showTimerText = false`, `isHidden = false`.
  - **`fade_in_during_cd`** *(decisão do usuário: fade gradual + contagem regressiva)*:
    - Enquanto `remainingMs > 0` e `totalMs > 0`: `progress = Clamp(1.0 - (remainingMs / totalMs), 0.0, 1.0)`, `opacityFactor = progress`, `showCooldownOverlay = false` (sem escurecer a forma que já está em fade), `showTimerText = (progress >= 0.05)` (mostra a contagem regressiva de segundos sobre o widget conforme ele reaparece em fade), `isHidden = (progress <= 0.01)`.
    - Ao zerar: `opacityFactor = 1.0`, `showCooldownOverlay = false`, `showTimerText = false`, `isHidden = false`.
- **Interação de clique durante cooldown *(decisão técnica do arquiteto)*:**
  - Quando `isHidden = true` (`opacityFactor <= 0.01`), o `UpdateLayeredWindow` envia bitmap 100% transparente (alpha = 0), tornando o widget automaticamente invisível e **click-through** no Windows `WS_EX_LAYERED` (cliques passam direto para o jogo).
  - Quando parcialmente visível em `fade_in_during_cd` (`opacityFactor > 0.01`) ou em `always`, o widget continua bloqueando novo disparo da ação (regra já existente `GetSlotCooldownInfo().remainingMs > 0`), sem alternar `WS_EX_TRANSPARENT` dinamicamente (evitando perda de clique em outros slots prontos de um widget `step_cycle`).
- O timer `_OnCooldownTick` roda a `60ms` quando há fade ou transição ativa (e `250ms` no modo `always`), desligando automaticamente (`SetTimer(..., 0)`) assim que nenhum slot está em cooldown nem em transição de fade — zero consumo de CPU em repouso.

### 6.3 Arraste de Grupo Inteiro (`dragTogether`)
- No `RotationManager`:
  - `RotationWindow` recebe um callback adicional `onDragDeltaCallback` chamado durante `WM_MOVING` (e/ou `WM_EXITSIZEMOVE`) com `(mappingId, dx, dy, isFinal)`.
  - Se o widget pertence a um grupo com `dragTogether = 1`, o `RotationManager` desloca todas as outras janelas abertas do mesmo grupo pelo mesmo `(dx, dy)` em tempo real, preservando o layout relativo entre elas, e ao soltar (`isFinal = true`) persiste as posições de todas elas no `ConfigManager`.
  - Se o Grid estiver ligado, o snap magnético é calculado sobre a janela arrastada e o delta resultante (já com snap) é aplicado às janelas irmãs do grupo, mantendo o grupo rigidamente alinhado.

### 6.4 Exibir / Ocultar Grupo
- `RotationManager.OpenGroup(groupId, replaceExisting := false)`: abre todos os widgets do grupo (com opção de fechar os demais se `replaceExisting = true`, mantendo janelas compartilhadas sem piscar).
- `RotationManager.CloseGroup(groupId)`: fecha todos os widgets abertos daquele grupo.
- `RotationManager.ToggleGroupVisible(groupId)`: alterna visibilidade do grupo e atualiza `group["visible"]`.

---

## 7. Estratégia de Modularização e Compatibilidade

Para manter o código limpo, testável e sem arquivos monolíticos:
- `src/core/ConfigManager.ahk` — CRUD de `widgetGroups` (incluindo `MoveWidgetToGroup`, `SetGroupScale`, `SetGroupDragTogether`, `SetGroupIcon`, `SetGroupExpanded`, `SetGroupVisible`), migração automática de `widgetPacks`, normalização de `widgetWidth`/`widgetHeight`/`widgetOpacity`/`cooldownDisplayMode`/`fadeDurationMs`.
- `src/ui/ThemeHelper.ahk` *(novo)* — Constantes da paleta de 3 cores (`SLATE_DARK`, `SLATE_SURFACE`, `GREEN_ACCENT`, `TEXT_LIGHT`, `TEXT_MUTED`), dark mode DWM/uxtheme e gerador de ícones padrão GDI+ (`CreateSimpleFolderIcon`, `CreateSimpleCircleIcon`, `CreateImageIcon` para `ImageList`). Também fornece `ApplyDarkWindow(gui, opacity := 100)` aplicado de forma centralizada na `MainWindow` e nos modais auxiliares reutilizados (`DetectDialog`, `StepStyleDialog`, `StepOverridesDialog`, `DeviceMonitor`, `ActionEditor`) para manter 100% de coesão visual sem flash branco *(decisão técnica do arquiteto)*.
- `src/ui/SidebarTree.ahk` *(novo)* — Encapsula o `TreeView` estilo WeakAuras, filtro/busca, `ImageList` de ícones, drag-and-drop (`TVN_BEGINDRAG` / `WM_MOUSEMOVE` / `WM_LBUTTONUP`), destaque de sinal pressionado e menu de contexto.
- `src/ui/InspectorPanel.ahk` *(novo)* — Encapsula o painel direito contextual (abas de Grupo e abas de Widget: `Exibição`, `Ação / Gatilho`, `Macro / Passos`, `Temporizador & Fade`, `Geral`).
- `src/ui/MainWindow.ahk` — Orquestrador enxuto com barra superior, `SidebarTree`, `InspectorPanel`, `MenuBar`, bandeja e callbacks de `InputManager`/`ActionExecutor`/`RotationManager` + transparência configurável da janela.
- `src/ui/RotationWindow.ahk` & `src/ui/RotationManager.ahk` — Suporte a largura/altura independentes, transparência por widget, escala do grupo, temporizador com modos de exibição & fade, e arraste em conjunto do grupo.

### Compatibilidade com Testes Existentes
- Todas as 12 suítes existentes continuam rodando e passando.
- Em `test_step_overrides.ahk` (único teste que consultava diretamente `mw.lvMappings.GetText(1, 7)`), atualizaremos a asserção para validar o novo indicador de override na `MainWindow` (ou via método público `GetMappingDisplaySummary(mappingId)`).
- Serão criadas novas suítes TDD dedicadas para:
  - `widgetGroups` CRUD, pertencimento exclusivo, migração de `widgetPacks`, escala e ícones (`ConfigManager`).
  - Dimensões independentes (`w × h`), escala de grupo, opacidade customizada, `ComputeCooldownVisualState` (`always`, `only_when_ready`, `fade_in_during_cd`) e arraste de grupo (`RotationWindow` / `RotationManager`).
  - `SidebarTree` (expansão, filtro, `MoveWidgetToGroup`, ícones padrão e customizados) e `InspectorPanel` / `MainWindow` (seleção Grupo vs Widget, transparência da janela).

---

## 8. Decisões Deixadas ao Implementador (Builder)
- Medidas exatas de coordenadas `x/y/w/h` dos controles dentro de cada aba do `InspectorPanel` e política de redimensionamento (`OnEvent("Size", ...)`).
- Frequência exata do timer de fade (`50ms–80ms`) e curva de interpolação linear ou ease-out no retorno de `only_when_ready`.
- Detalhes de cache de `HICON`/`HBITMAP` na `ImageList` ao reconstruir a árvore após edição/filtro.
