# JoystickPxg

<p align="center">
  <a href="README.md">🇺🇸 English</a> | <strong>🇧🇷 Português (BR)</strong> | <a href="https://jeypow.github.io/JoystickPxg/download">⬇️ Download (v1.1.1)</a> | <a href="https://jeypow.github.io/JoystickPxg/">📖 Tutorial Online (VitePress)</a>
</p>

**JoystickPxg** é um sistema leve e sem dependências externas de **Widgets interativos em HUD estilo WeakAuras + mapeador universal de controle, teclado e mouse**, desenvolvido em **AutoHotkey v2** para Windows.

Originalmente inspirado no JoyToKey (com suporte completo aos botões extras/ocultos do DualShock 3 e qualquer controle USB/Bluetooth), o projeto evoluiu para uma **central unificada de Widgets sobrepostos na tela e automação por macros**, onde **botões do controle, atalhos do teclado físico e widgets clicáveis na tela permanecem sincronizados em tempo real**.

---

## Sumário

- [Interface Estilo WeakAuras e Grupos de Widgets](#interface-estilo-weakaura-e-grupos-de-widgets)
- [Como Funcionam os Widgets](#como-funcionam-os-widgets)
- [Integração entre Controle, Teclado e Widgets](#integração-entre-controle-teclado-e-widgets)
- [Principais Recursos](#principais-recursos)
- [Atualizações Seguras, Assets e Instalador](#atualizações-seguras-assets-e-instalador)
- [Tecnologias Utilizadas](#tecnologias-utilizadas)
- [Estrutura do Projeto](#estrutura-do-projeto)
- [Pré-requisitos e Como Usar](#pré-requisitos-e-como-usar)
- [Executando os Testes Automatizados](#executando-os-testes-automatizados)
- [Versionamento (Gitflow)](#versionamento-gitflow)
- [Dicas para DualShock 3 e Jogos](#dicas-para-dualshock-3-e-jogos)
- [Licença](#licença)

---

## Interface Estilo WeakAuras e Grupos de Widgets

A janela principal (`MainWindow`) adota um layout **split-view inspirado no WeakAuras**, com paleta limpa de 3 cores (fundo branco `#FFFFFF`/`#F1F5F9`, fonte escura `#1E293B`/`#475569` e destaque verde `#16A34A`) e transparência ajustável da janela (`65%`–`100%`, padrão `88%`):

- **Barra Lateral Esquerda (`SidebarTree`):**
  - Campo de busca em tempo real filtrando grupos, widgets e teclas configuradas.
  - Botões rápidos: **`+ Grupo`**, **`+ Widget`** e **`+ Controle`**.
  - **Grupos expansíveis (`▾`/`▸`)** e seção **`Sem Grupo`** para widgets soltos.
  - **Drag-and-Drop real:** arraste qualquer widget para dentro de um grupo, entre grupos ou para `Sem Grupo` para retirá-lo.
  - **Ícones personalizáveis:** escolha qualquer imagem (`PNG`, `JPG`, `ICO`, `BMP`) como ícone do grupo ou widget na árvore, ou mantenha os ícones padrão simples (**pasta simples** para grupos e **círculo simples** para widgets).
  - Duplo clique alterna a exibição na tela; clique direito abre o menu de ações rápidas.
- **Painel Direito Contextual (`InspectorPanel`):**
  - **Ao selecionar um Grupo (`Grupo` | `Posição & Grid`):**
    - Exibir/ocultar o grupo inteiro (ou **`Só Este Grupo`** para trocar imediatamente para aquele grupo).
    - **Ativar / Desativar Hotkeys do Grupo (independente da tela):** liga ou desliga todos os gatilhos de teclado e controle do grupo separadamente da visibilidade dos widgets na tela (também acessível pelo clique direito no grupo; exibe `[Hotkeys OFF]` na barra lateral quando desativado).
    - **Arrastar Grupo Inteiro (`Alt` inverte):** arrastar qualquer widget do grupo move todos os outros widgets do grupo juntos mantendo o alinhamento relativo; segure **`Alt` ao arrastar** para mover apenas 1 widget individualmente (ou alterne **`Mover grupo inteiro junto (Alt inverte)`** direto no menu de clique direito do widget ou no painel do Grupo).
    - **Tamanho / Escala do Grupo (`40%`–`200%`):** redimensiona proporcionalmente todos os widgets do grupo em tempo real sem perder o tamanho base individual de cada um.
    - Controles de deslocamento em bloco (`↑ ↓ ← →`) e alinhamento do grupo ao Grid.
  - **Ao selecionar um Widget (`Exibição` | `Ação / Gatilho` | `Macro / Passos` | `Temporizador & Fade` | `Geral`):**
    - Customização direta de todas as propriedades visuais, gatilhos, macros, temporizador/fade e organização, com atualização instantânea nos overlays abertos.
- **Reabertura Automática:** grupos e widgets deixados visíveis são reabertos automaticamente na tela ao iniciar o JoystickPxg ou ao trocar de perfil.
- **Pacotes de Widgets (`Pacotes de Widgets`):** gerenciador de pastas de abertura rápida acessível pela barra de menu `Widgets`.

---

## Como Funcionam os Widgets

Um **Widget** é um elemento de HUD transparente, sem bordas e sempre no topo (*AlwaysOnTop*), exibido diretamente sobre o jogo ou área de trabalho. Qualquer item do perfil pode virar um Widget — seja vinculado a um **botão do controle** ou criado de forma independente **somente para tela e teclado** (`+ Widget`, sem precisar de controle).

### Tipos de Widget

1. **Widget de Ação Única (1 símbolo)**
   - Criado a partir de **Tecla Simples**, **Combinação de Teclas** (`Ctrl+1`, `Shift+F2`, etc.) ou **Mouse**.
   - Exibe 1 símbolo clicável na tela com forma geométrica, largura/altura, transparência, cor, texto, foto e cooldown/fade opcionais.
2. **Widget de Sequência Cíclica (N símbolos)**
   - Criado a partir de **Macro / Sequência → `Uma ação por clique (Ciclo / Rotação)`**.
   - Exibe automaticamente **um símbolo para cada ação configurada** (2, 3, 6, 8, 12+ símbolos — sem limite fixo).
   - A cada clique, avança para a próxima ação (`1 → 2 → ... → N → 1`), destacando visualmente o item ativo (`+5px` + cor/foto em destaque) e desativando o anterior.
   - **Trocas Dinâmicas de Botão por Passo (`Step Overrides`):** cada passo da sequência pode trocar temporariamente a ação de um ou mais *outros* botões do controle enquanto aquele passo estiver ativo (ex.: no Passo 1, o botão X solta o Combo A; no Passo 2, o mesmo botão X solta o Combo B; no Passo 3, volta à ação padrão). Teclas seguradas são soltas com segurança em toda troca.

### Visual, Formas, Dimensões e Temporizador com Fade

- **Transparência Real por Pixel (`UpdateLayeredWindow` + GDI+ PARGB):**
  - Fundo da janela 100% invisível e *click-through* (sem caixa escura, sem barra de título e sem borda branca).
  - **Transparência ajustável por widget (`10%`–`100%`, padrão `50%`)**.
  - Estilo `WS_EX_NOACTIVATE`: clicar em qualquer widget envia a ação para a janela alvo **sem roubar o foco do jogo**.
- **6 Formas Geométricas e Dimensões Independentes:**
  - **Círculo**, **Quadrado**, **Quadrado Arredondado**, **Triângulo**, **Losango** e **Hexágono** — configuráveis para o widget inteiro ou por item individual.
  - **Largura e Altura independentes (`22px` a `240px`)** com opção de manter proporção (`W = H`), multiplicadas dinamicamente pela **Escala do Grupo (`40%`–`200%`)**.
  - Recorte de foto, bordas, máscara de cooldown e detecção de clique (*hit-test*) acompanham exatamente a geometria e proporção escolhidas.
- **Cores, Textos Personalizados e Fotos:**
  - Paleta rápida + seletor nativo de cores do Windows (`comdlg32.dll`) para cor inativa, cor ativa e cor do texto (com contraste automático por luminância).
  - Fotos/ícones (`PNG`, `JPG`, `BMP`, `GIF`, `TIFF`) recortados na forma (`Cover` ou `Contain`), mantidos em cache na memória RAM sem travar os arquivos no disco.
- **Temporizador (Cooldown) e Modos de Fade:**
  - Configurável em **segundos ou minutos** tanto no botão geral quanto individualmente em cada passo/item.
  - Três modos extensíveis de exibição (com botão **`▶ Testar Temporizador / Fade na Tela`**):
    1. **Sempre visível (`always`):** permanece visível exibindo máscara escura, indicador de progresso (arco radial no círculo, barra nas formas poligonais) e contagem regressiva ao vivo (`3:00`, `2:05`, `45s`).
    2. **Exibir somente quando pronto (`only_when_ready`):** some imediatamente ao acionar (100% invisível e *click-through* durante o cooldown) e reaparece em fade quando o temporizador zera.
    3. **Sumir ao acionar e voltar em fade carregando (`fade_in_during_cd`):** desaparece ao acionar e vai recuperando a opacidade gradualmente de `0%` até a transparência configurada conforme o cooldown carrega, mostrando também a contagem regressiva de segundos.
  - Cliques diretos em itens em cooldown são bloqueados até terminar; em macros cíclicas, apertar o botão no controle pula automaticamente os passos em recarga e aciona o próximo passo pronto.
- **Modo Travado, Grid de Alinhamento e Layouts Salvos:**
  - **Modo Travado (`Travado` / `Bloquear widgets`):** desativa arraste e menu de clique direito para evitar edições acidentais durante o jogo.
  - **Grid de Alinhamento (`Grid`):** grade translúcida *click-through* na tela inteira (`20px` / `100px` e eixos centrais) com encaixe magnético em tempo real (`WM_MOVING`) e alinhamento em 1 clique.
  - **Layouts Salvos (`Layouts salvos`):** salve e alterne entre vários layouts nomeados por perfil.

---

## Integração entre Controle, Teclado e Widgets

O JoystickPxg mantém **três canais de entrada** sincronizados por meio de um núcleo único (`ActionExecutor` + `RotationManager` + `KeyboardSync`):

```text
  ┌─────────────────────┐        ┌──────────────────────┐        ┌──────────────────────┐
  │ Botões do Controle  │        │    Teclado Físico    │        │   Widget na Tela     │
  │ (HID / XInput / MM) │        │  (Passthrough  ~hk)  │        │  (Clique no HUD)     │
  └──────────┬──────────┘        └──────────┬───────────┘        └──────────┬───────────┘
             │                              │                               │
             ▼                              ▼                               ▼
     InputManager                   KeyboardSync                     RotationWindow
  (identifica botão e           (ignora teclas sintéticas,        (WS_EX_NOACTIVATE;
     janela alvo)                respeita pausa/alvo)              foca janela alvo)
             │                              │                               │
             └──────────────────────────────┼───────────────────────────────┘
                                            ▼
                                     ActionExecutor
                    • Envia tecla/combo/mouse (exceto teclado físico)
                    • Avança step_cycle e aplica trocas de botão (overrides)
                    • Inicia/bloqueia cooldowns do botão e de cada passo
                                            │
                                            ▼
                              RotationManager → Widgets
                   (Destaca símbolo ativo +5px, cooldown e fade)
```

### Como Funciona na Prática

1. **Apertando o botão no Controle:** executa o próximo passo disponível (ex.: envia `Ctrl+1` para o jogo), destaca o Símbolo #1 (`+5px`), aplica as trocas de botão do Passo #1 nos outros botões do controle e inicia o cooldown/fade.
2. **Apertando o Gatilho do Teclado do Widget (`Gatilho do Teclado`):** qualquer widget (livre ou vinculado ao controle) pode receber uma tecla ou combinação própria do teclado (ex.: `G`, `F8`, `Alt+Q`) na aba **`Ação / Gatilho`**. Enquanto o JoystickPxg estiver ativo na janela alvo (`HotIf`), a tecla física é **bloqueada e substituída** (hook `$`) pela ação/macro/rotação configurada no widget — e volta a funcionar normalmente fora do jogo ou quando pausado.
3. **Apertando `Ctrl+1` diretamente no Teclado Físico:** o módulo `KeyboardSync` registra hotkeys *passthrough* (`~^1`, `~F9`, etc.) via Keyboard Hook do AutoHotkey v2. O atalho passa nativamente para o jogo (sem duplicação e sem loop com teclas virtuais) enquanto sincroniza destaque, ciclo, overrides e cooldown no HUD.
4. **Clicando no Símbolo #2 diretamente na Tela:** mantém ou foca a janela alvo (`WS_EX_NOACTIVATE`), envia `Ctrl+2`, destaca o Símbolo #2, aplica as trocas do Passo #2, inicia o cooldown e prepara o Passo #3 como próximo.

---

## Principais Recursos

- **Detecção Universal de Botões (`+ Controle`):**
  - **HID Raw Input (`user32.dll` + `hid.dll`)** com escuta em segundo plano (`RIDEV_INPUTSINK`) e **Fallback de Bits Brutos (`RAWBIT`)** com calibração de repouso (botões extras do DualShock 3).
  - **XInput Estendido (`XInputGetStateEx`, ordinal 100)** detectando todos os 15 botões XInput, **incluindo PS / Guide (`0x0400`)**, gatilhos e analógicos.
  - **Fallback WinMM (`winmm.dll\joyGetPosEx`)** para drivers legados/DirectInput e controles virtuais.
- **Suporte Completo a Ações:** Tecla Simples (*Segurar/Toque/Alternar/Turbo*), Combinação (`Ctrl/Shift/Alt/Win`), Mouse (*Cliques/Duplo Clique/Scroll/Auto-Click*) e Macros Temporizadas / Sequência Cíclica (não-bloqueante via `SetTimer`, com botão **`Trocar Todos ms...`** para alterar o atraso de todos os passos de uma vez).
- **Monitor ao Vivo (`Monitor HID`):** visualize dispositivos conectados, eventos em tempo real e dump hexadecimal dos pacotes HID brutos.
- **Perfis, Exportar/Importar, Filtro de Janela e Pausa Global:** perfis JSON autocontidos em `profiles/*.json` (incluindo a posição exata na tela de cada widget em `widgetPositions` e caminhos portáteis de `assets/`), menu **`Perfis → Exportar / Importar`** em 1 clique para transferir entre instalações ou compartilhar com outra pessoa, filtro opcional por janela alvo (ex.: `pxgme.exe`), bandeja do sistema e atalho global `Ctrl+Alt+P`.
- **Pasta Organizada de Imagens (`assets/`):** estrutura pronta para imagens dos botões (`assets/buttons/{skills,items,teleports,custom}`) e ícones da barra lateral (`assets/icons/{groups,widgets}`), aberta automaticamente nos seletores de arquivo.
- **Atualizador Seguro e Instalador (`Atualizações`):** verifica `version.json` no GitHub ao iniciar (ou manualmente pelo menu/bandeja) e atualiza SOMENTE o motor do programa, preservando intactos `profiles/`, `assets/` e `settings.json`.

---

## Atualizações Seguras, Assets e Instalador

O JoystickPxg separa o **motor do programa** (`JoystickPxg.ahk`, `src/`, `version.json`, docs) dos **dados do usuário** (`profiles/`, `assets/`, `settings.json`), permitindo publicar correções sem que ninguém perca suas configurações, macros ou imagens:

- **Verificador e Atualizador Integrado (`src/core/UpdateManager.ahk`):**
  - Consulta o `version.json` remoto no GitHub automaticamente ao iniciar (configurável em **`Atualizações → Verificar automaticamente ao iniciar`**) ou sob demanda em **`Atualizações → Verificar atualizações agora...`**.
  - Ao detectar uma versão mais nova, exibe um aviso amigável com as novidades e confirma que `profiles/`, `assets/` e `settings.json` permanecerão intactos.
  - Baixa e extrai o pacote em uma pasta temporária, substitui apenas os arquivos do motor, garante as subpastas de `assets/` e reinicia o aplicativo.
- **Instalador Inno Setup e Empacotador de Release:**
  - `installer/JoystickPxg.iss` instala em `{localappdata}\JoystickPxg` (sem exigir administrador) usando regras `onlyifdoesntexist uninsneveruninstall` que protegem `profiles/`, `assets/` e `settings.json`.
  - Execute `powershell -ExecutionPolicy Bypass -File scripts\build_release.ps1` para gerar o ZIP portátil limpo (`installer/v<ver>/JoystickPxg-v<ver>-portable.zip`) e, caso o Inno Setup 6 (`ISCC.exe`) esteja instalado, compilar automaticamente `installer/v<ver>/JoystickPxg-Setup-v<ver>.exe` em uma pasta dedicada para cada versão.

---

## Tecnologias Utilizadas

- **Linguagem / Runtime:** [AutoHotkey v2.0+](https://www.autohotkey.com/)
- **Janela Principal Moderna:** **Microsoft Edge WebView2** embutido via [`WebViewToo`](src/lib/WebViewToo/WebViewToo.ahk) (MIT) com interface HTML/CSS/JS 100% offline (`src/ui/web/`), alternância acessível de tema Escuro/Claro e fallback automático para a janela Win32 clássica (`MainWindow.ahk`)
- **Gráficos e Overlays Transparentes:** Windows **GDI+** (`gdiplus.dll`) com `CreateDIBSection` (`PixelFormat32bppPARGB`) e **`UpdateLayeredWindow`** (`user32.dll`)
- **APIs de Entrada e Hardware:** Win32 **Raw Input HID**, **XInput** (`XInputGetStateEx`), **WinMM** e **Keyboard Hook** nativo do AHK (`Hotkey` passthrough)
- **Persistência:** parser/serializer **JSON** UTF-8 em AHK v2 puro (`src/utils/Json.ahk`), salvando perfis em `profiles/*.json` e preferências locais em `settings.json`

---

## Estrutura do Projeto

```text
JoystickPxg/
├── JoystickPxg.ahk                      # Ponto de entrada principal e atalhos globais
├── version.json                         # Versão atual do app e manifesto remoto de atualização
├── README.md                            # Documentação em inglês
├── README.pt-BR.md                      # Documentação em português (BR)
├── LICENSE                              # Licença MIT
├── settings.json                        # Configurações locais e posições dos widgets (ignorado no git)
├── assets/                              # Imagens dos botões e ícones da barra lateral (preservada)
│   ├── README.md                        # Guia da estrutura de assets
│   ├── buttons/{skills,items,teleports,custom}/
│   └── icons/{groups,widgets}/
├── profiles/
│   └── default.json                     # Perfil padrão (mapeamentos, grupos, widgets e layouts)
├── installer/
│   └── JoystickPxg.iss                  # Script Inno Setup 6 (preserva profiles/, assets/ e settings.json)
├── scripts/
│   └── build_release.ps1                # Empacotador de release (ZIP portátil + compilação Inno Setup)
├── .github/
│   └── workflows/
│       └── deploy-docs.yml              # Workflow do GitHub Actions para publicar o VitePress no GitHub Pages
├── docs/
│   ├── .vitepress/                      # Configuração Cookbook VitePress, tema customizado e simuladores Vue
│   ├── public/                          # Logo oficial 2 cores, favicon e prints reais do app
│   ├── tutorial/                        # Tutorial prático em 5 lições estilo Cookbook (do zero ao HUD)
│   ├── guia/                            # Primeiros passos e mapa interativo da interface
│   ├── widgets/                         # Grupos, formas/fotos, cooldown/fade e grid/layouts
│   ├── acoes/                           # Ações, macros/rotações/overrides e controle/teclado
│   ├── sistema/                         # Perfis, atualizações/instalador e solução de problemas (FAQ)
│   └── superpowers/
│       ├── specs/                       # Especificações de design
│       └── plans/                       # Planos de implementação
├── src/
│   ├── assets/
│   │   ├── app_icon.ico                 # Ícone oficial 2 cores multi-resolução (app, bandeja e instalador)
│   │   └── app_icon.svg                 # Vetor mestre do logo (versão principal + variação escura)
│   ├── utils/
│   │   └── Json.ahk                     # Parser e serializer JSON em AHK v2 puro
│   ├── input/
│   │   ├── HidRawInput.ahk              # Motor Raw Input HID + detector RAWBIT com calibração
│   │   ├── XInputEngine.ahk             # Motor XInput com XInputGetStateEx (botão PS/Guide)
│   │   ├── WinMMJoystick.ahk            # Motor legado WinMM (joyGetPosEx)
│   │   └── KeyboardSync.ahk             # Sincronizador de teclado físico via hotkeys (~)
│   ├── core/
│   │   ├── ConfigManager.ahk            # Perfis JSON, widgetGroups, widgetPacks, layouts e settings
│   │   ├── UpdateManager.ahk            # Verificador no GitHub e atualizador seguro in-place
│   │   ├── ActionExecutor.ahk           # Executor não-bloqueante, step_cycle, overrides e cooldowns
│   │   └── InputManager.ahk             # Orquestrador unificado de entradas e Modo Detectar
│   ├── lib/
│   │   └── WebViewToo/                  # Wrapper Microsoft Edge WebView2 embutido para AutoHotkey v2
│   └── ui/
│       ├── ThemeHelper.ahk              # Ícone do app, transparência da janela e ícones GDI+
│       ├── SidebarTree.ahk              # Árvore Win32 clássica (fallback e testes)
│       ├── InspectorPanel.ahk           # Inspetor Win32 clássico (fallback e testes)
│       ├── MainWindow.ahk               # Janela Win32 clássica (fallback automático caso WebView2 indisponível)
│       ├── WebMainWindow.ahk            # Janela principal moderna em WebView2 com ponte JSON bidirecional
│       ├── web/                         # Interface HTML/CSS/JS offline inspirada no PokeXGames (index.html, app.css, app.js)
│       ├── DetectDialog.ahk             # Assistente de detecção de botões com calibração de repouso
│       ├── ActionEditor.ahk             # Editor auxiliar de ações (usado nas trocas de botão)
│       ├── StepOverridesDialog.ahk      # Configurador de trocas dinâmicas de botão por passo
│       ├── StepStyleDialog.ahk          # Editor de cor, texto, foto, forma geométrica e cooldown
│       ├── WidgetPacksDialog.ahk        # Modal de pacotes de abertura rápida
│       ├── RotationWindow.ahk           # Renderizador HUD (6 formas, w×h, opacidade e fade)
│       ├── RadialRingWindow.ahk         # Menu radial estilo OPie (anel luminoso, ponteiro e cooldowns)
│       ├── GroupAnchorWindow.ahk        # Botão flutuante da Pasta na tela para abrir a roda radial
│       ├── RotationManager.ahk          # Gerenciador de widgets/grupos, rodas OPie, dragTogether e snap
│       ├── GridOverlay.ahk              # Grade visual de alinhamento em tela inteira (click-through)
│       └── DeviceMonitor.ahk            # Monitor ao Vivo e Debug HID (hexadecimal)
└── tests/
    ├── test_rotation.ahk                # Persistência, estilo e ciclo de vida dos widgets
    ├── test_macro_cycle.ahk             # Sequência 1 ação por clique, volta ao 1º e sincronia
    ├── test_step_overrides.ahk          # Trocas dinâmicas por passo e soltura segura de teclas
    ├── test_multi_rotation.ahk          # Múltiplos widgets simultâneos e orientações
    ├── test_circle_style.ahk            # Cores, contraste automático de texto e StepStyleDialog
    ├── test_rotation_click_lock.ahk     # Clique na janela alvo, WS_EX_NOACTIVATE e modo bloqueado
    ├── test_circle_image.ahk            # Recorte de foto, Cover/Contain e cache em RAM
    ├── test_cooldown.ahk                # Cooldown geral e por passo, pulo automático e visual
    ├── test_keyboard_sync.ahk           # Sincronização por teclado físico (~) e filtros de segurança
    ├── test_grid_layouts.ahk            # Snap magnético, GridOverlay e persistência de layouts
    ├── test_widgets_shapes.ahk          # Widgets sem controle, ação única e todas as 6 formas
    ├── test_widget_packs.ahk            # CRUD de pacotes, troca em 1 clique e abertura somada
    ├── test_widget_groups.ahk           # CRUD de widgetGroups, exclusividade e migração legada
    ├── test_widget_fade_groups.ahk      # Dimensões w×h, escala do grupo, fade e dragTogether
    ├── test_weakaura_ui.ahk             # Testes do ThemeHelper, SidebarTree, InspectorPanel e MainWindow
    ├── test_keyboard_trigger.ahk        # Gatilhos bloqueadores de teclado ($ + HotIf), dedup e UI
    ├── test_updater.ahk                 # Comparação semver, manifesto e preservação de dados na atualização
    └── test_profile_export.ahk          # Posições salvas no perfil (widgetPositions), migração e Exportar/Importar
```

---

## Pré-requisitos e Como Usar

### Pré-requisitos

- **Windows 10 ou Windows 11**
- **[AutoHotkey v2.0+](https://www.autohotkey.com/)** instalado

### Primeiros Passos

1. Instale o **AutoHotkey v2**.
2. Execute `JoystickPxg.ahk` (para jogos que rodam como Administrador, clique com o botão direito e escolha **Executar como administrador**).
3. **Crie um Grupo ou Widget:** clique em **`+ Grupo`**, **`+ Widget`** (somente tela/teclado) ou **`+ Controle`** (detectar botão do controle) na barra lateral esquerda.
4. **Organize com Drag-and-Drop:** arraste widgets para dentro de grupos ou para `Sem Grupo`, e clique em qualquer grupo ou widget para ajustar tamanho, transparência, formas, cores, ações, macros e cooldown/fade no painel direito.
5. **Alinhe e Trave:** ligue o **`Grid`** no topo para encaixe magnético, redimensione ou mova grupos inteiros pelo painel de Grupo e ative **`Travado`** na hora de jogar.

---

## Executando os Testes Automatizados

Todas as **18 suítes de testes** rodam diretamente no AutoHotkey v2 sem dependências externas (**770 verificações no total**):

```powershell
$ahk = "C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe"
Get-ChildItem tests\test_*.ahk | ForEach-Object {
    $p = Start-Process -FilePath $ahk -ArgumentList "/ErrorStdOut", "`"$($_.FullName)`"" -Wait -PassThru -NoNewWindow
    Write-Host "$($_.Name) -> EXIT=$($p.ExitCode)"
}
```

Valide a sintaxe e o carregamento do script principal:

```powershell
& "C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe" /validate /ErrorStdOut JoystickPxg.ahk
```

---

## Versionamento (Gitflow)

Este repositório utiliza fluxo baseado em **Gitflow**:

- `main`: versão estável pronta para produção.
- `teste`: branch de integração e testes onde novas funcionalidades e correções são validadas.
- `release/*` (ex.: `release/v1.0.0`): branches de preparação de versão criadas a partir de `teste` antes da promoção para `main`.
- `feature/*` / `fix/*`: branches curtas de trabalho mescladas em `teste`.

---

## Dicas para DualShock 3 e Jogos

- **Usando `DsHidMini`:** os modos **DS4**, **SDF** e **SXS** expõem os botões via HID; o modo **XInput** expõe via XInput (com suporte ao botão PS via `XInputGetStateEx`).
- **Botão PS abrindo a Game Bar do Windows:** desative em *Configurações do Windows → Jogos → Game Bar → "Abrir Game Bar usando este botão no controle"*.
- **Se um jogo ignorar as teclas enviadas:**
  - Mantenha **Envio** em **`Event (Jogos)`** na barra superior.
  - Execute o `JoystickPxg.ahk` **como Administrador** se o jogo também rodar elevado.

---

## Licença

Este projeto é licenciado sob os termos do arquivo [LICENSE](LICENSE).
