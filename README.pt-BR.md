# JoystickPxg

<p align="center">
  <a href="README.md">🇺🇸 English</a> | <strong>🇧🇷 Português (BR)</strong>
</p>

**JoystickPxg** é um sistema leve e sem dependências externas de **Widgets interativos em HUD + mapeador universal de controle, teclado e mouse**, desenvolvido em **AutoHotkey v2** para Windows.

Originalmente inspirado no JoyToKey (com suporte completo aos botões extras/ocultos do DualShock 3 e qualquer controle USB/Bluetooth), o projeto evoluiu para um **toolkit completo de Widgets sobrepostos na tela e automação por macros**, onde **botões do controle, atalhos do teclado físico e widgets clicáveis na tela permanecem sincronizados em tempo real**.

---

## Sumário

- [Como Funcionam os Widgets](#como-funcionam-os-widgets)
- [Integração entre Controle, Teclado e Widgets](#integração-entre-controle-teclado-e-widgets)
- [Principais Recursos](#principais-recursos)
- [Tecnologias Utilizadas](#tecnologias-utilizadas)
- [Estrutura do Projeto](#estrutura-do-projeto)
- [Pré-requisitos e Como Usar](#pré-requisitos-e-como-usar)
- [Executando os Testes Automatizados](#executando-os-testes-automatizados)
- [Dicas para DualShock 3 e Jogos](#dicas-para-dualshock-3-e-jogos)
- [Licença](#licença)

---

## Como Funcionam os Widgets

Um **Widget** é um elemento de HUD transparente, sem bordas e sempre no topo (*AlwaysOnTop*), exibido diretamente sobre o jogo ou área de trabalho. Qualquer item do perfil pode virar um Widget — seja vinculado a um **botão do controle** ou criado de forma independente **somente para tela e teclado** (`+ Novo Widget`, sem precisar de controle).

### Tipos de Widget

1. **Widget de Ação Única (1 símbolo)**
   - Criado a partir de **Tecla Simples**, **Combinação de Teclas** (`Ctrl+1`, `Shift+F2`, etc.) ou **Mouse**.
   - Exibe 1 símbolo clicável na tela com forma geométrica, cor, texto, foto e cooldown opcionais.
2. **Widget de Sequência Cíclica (N símbolos)**
   - Criado a partir de **Macro / Sequência → `1 ação por clique (sequência cíclica)`**.
   - Exibe automaticamente **um símbolo para cada ação configurada** (2, 3, 6, 8, 12+ símbolos — sem limite fixo).
   - A cada clique, avança para a próxima ação (`1 → 2 → ... → N → 1`), destacando visualmente o item ativo (`+5px` + cor/foto em destaque) e desativando o anterior.
   - **Trocas Dinâmicas de Botão por Passo (`Step Overrides`):** cada passo da sequência pode trocar temporariamente a ação de um ou mais *outros* botões do controle enquanto aquele passo estiver ativo (ex.: no Passo 1, o botão X solta o Combo A; no Passo 2, o mesmo botão X solta o Combo B; no Passo 3, volta à ação padrão). Teclas seguradas são soltas com segurança em toda troca.

### Visual, Formas Geométricas e Personalização

- **Transparência Real por Pixel (`UpdateLayeredWindow` + GDI+ PARGB):**
  - Fundo da janela 100% invisível e *click-through* (sem caixa escura, sem barra de título e sem borda branca).
  - Símbolos translúcidos em **50% de opacidade** quando inativos e destacados (`+5px` + borda/foto nítida) quando ativos.
  - Estilo `WS_EX_NOACTIVATE`: clicar em qualquer widget envia a ação para a janela alvo **sem roubar o foco do jogo**.
- **6 Formas Geométricas:**
  - **Círculo**, **Quadrado**, **Quadrado Arredondado**, **Triângulo**, **Losango** e **Hexágono** — configuráveis para o widget inteiro (no editor ou via clique direito `Forma do widget ▸`) e opcionalmente sobrescritas por item individual no **Estilo**.
  - Recorte de foto, bordas, máscara de cooldown e detecção de clique (*hit-test*) acompanham exatamente a geometria da forma escolhida.
- **Cores, Textos Personalizados e Fotos:**
  - Paleta rápida + seletor nativo de cores do Windows (`comdlg32.dll`) para cor inativa, cor ativa e cor do texto (com contraste automático por luminância).
  - Fotos/ícones (`PNG`, `JPG`, `BMP`, `GIF`, `TIFF`) recortados na forma (`Cover` ou `Contain`), exibidos em **50% de opacidade** quando inativos e **90% de opacidade** quando ativos, mantidos em cache na memória RAM sem travar os arquivos no disco.
  - Quando há foto e nenhum texto customizado foi digitado, o nome automático da tecla fica oculto para deixar o ícone limpo; se você digitar um texto, ele aparece sobre a imagem.
- **Tamanho e Orientação:**
  - Barrinha (slider) ajustável de **`22px` a `100px`** no editor + orientação **Vertical** ou **Horizontal** (alternável no editor ou pelo clique direito).
- **Cooldown (Recarga Visual):**
  - Configurável em **segundos ou minutos** tanto no botão geral quanto individualmente em cada passo/item.
  - Durante a recarga, o símbolo fica escurecido com indicador de progresso (arco radial no círculo, barra nas formas poligonais) e contagem regressiva ao vivo (`3:00`, `2:05`, `45s`).
  - Cliques diretos em itens em cooldown são bloqueados até terminar; em macros `1 ação por clique`, apertar o botão no controle pula automaticamente os passos em recarga e aciona o próximo passo pronto.
- **Modo Bloqueado, Grid de Alinhamento e Layouts Salvos:**
  - **Modo Bloqueado (`Bloquear widgets`):** trava arraste e menu de clique direito para evitar edições acidentais durante o jogo — os widgets funcionam apenas como botões clicáveis para a janela alvo. Pode ser ligado/desligado pelo menu **Widgets**.
  - **Grid de Alinhamento (`Grid de alinhamento`):** grade translúcida *click-through* na tela inteira (linhas a cada `20px`, linhas principais a cada `100px` e eixos centrais) com encaixe magnético em tempo real (`WM_MOVING`) tanto na grade quanto nas bordas/centros dos outros widgets, além da ação **`Alinhar widgets agora`**.
  - **Layouts Salvos (`Layouts salvos`):** salve e alterne entre vários layouts nomeados por perfil (restaurando posições, tamanhos, formas, orientações e quais widgets ficam abertos).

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
                   (Destaca símbolo ativo +5px e contagem de cooldown)
```

### Como Funciona na Prática

Imagine um Widget vinculado a um botão do controle com uma macro cíclica de 3 passos (`Ctrl+1`, `Ctrl+2`, `Ctrl+3`), onde cada passo troca o combo de outro botão do controle e inicia um cooldown:

1. **Apertando o botão no Controle:** executa o próximo passo disponível (ex.: envia `Ctrl+1` para o jogo), destaca o Símbolo #1 (`+5px`), aplica as trocas de botão do Passo #1 nos outros botões do controle e inicia o cooldown.
2. **Apertando `Ctrl+1` diretamente no Teclado Físico:** o módulo `KeyboardSync` registra hotkeys *passthrough* (`~^1`, `~F9`, etc.) via Keyboard Hook do AutoHotkey v2.
   - O `Ctrl+1` físico passa normalmente para o jogo (sem duplicar envio e sem reagir às teclas virtuais enviadas pelo `ActionExecutor`).
   - Ao mesmo tempo, o JoystickPxg detecta o atalho e sincroniza tudo: destaca o Símbolo #1 no Widget, posiciona o ciclo para que o próximo clique no controle já dispare o Passo #2 (`Ctrl+2`), aplica as trocas de botão do Passo #1 e inicia o cooldown.
   - Só dispara quando o app está **Ativo** (não pausado), respeita a **Janela alvo** do perfil e ignora teclas digitadas dentro das próprias janelas de configuração do JoystickPxg.
3. **Clicando no Símbolo #2 diretamente na Tela:** mantém ou foca a janela alvo (`WS_EX_NOACTIVATE`), envia `Ctrl+2`, destaca o Símbolo #2, aplica as trocas do Passo #2, inicia o cooldown e prepara o Passo #3 como próximo.

---

## Principais Recursos

- **Detecção Universal de Botões (`+ Detectar Botão`):**
  - **HID Raw Input (`user32.dll` + `hid.dll`)**: escuta em segundo plano (`RIDEV_INPUTSINK`) botões, analógicos, gatilhos e D-Pad/Hat Switch.
  - **Fallback de Bits Brutos (`RAWBIT`)**: calibra o ruído de repouso (como giroscópio/acelerômetro do DualShock 3) e detecta mudanças de bits diretamente nos pacotes HID brutos.
  - **XInput Estendido (`XInputGetStateEx`, ordinal 100)**: detecta todos os 15 botões XInput, **incluindo o botão PS / Guide (`0x0400`)**, gatilhos `LT/RT` e analógicos.
  - **Fallback WinMM (`winmm.dll\joyGetPosEx`)**: compatibilidade extra para drivers legados/DirectInput e controles virtuais.
- **Editor Completo de Ações:**
  - **Tecla Simples** (*Segurar*, *Toque*, *Alternar*, *Turbo*)
  - **Combinação de Teclas** (`Ctrl` / `Shift` / `Alt` / `Win` + tecla principal, com *Capturar Combinação*)
  - **Mouse** (cliques esquerdo/direito/meio/X1/X2, duplo clique, scroll e auto-click)
  - **Macros Temporizadas e Sequência Cíclica** (execução não-bloqueante via `SetTimer`: *1x*, *Repetir Segurando*, *Loop Alternar* e *1 Ação por Clique*)
- **Monitor ao Vivo (Debug HID):** visualize dispositivos conectados, eventos em tempo real e dump hexadecimal dos pacotes HID brutos.
- **Perfis, Filtro de Janela e Pausa Global:** perfis em `profiles/*.json`, filtro opcional por janela alvo (ex.: `pxgme.exe`), bandeja do sistema e atalho global `Ctrl+Alt+P` para pausar/retomar.

---

## Tecnologias Utilizadas

- **Linguagem / Runtime:** [AutoHotkey v2.0+](https://www.autohotkey.com/) (AHK v2 puro, sem dependências externas nem compilação obrigatória)
- **Gráficos e Overlays Transparentes:** Windows **GDI+** (`gdiplus.dll`) com `CreateDIBSection` (`PixelFormat32bppPARGB`) e **`UpdateLayeredWindow`** (`user32.dll`)
- **APIs de Entrada e Hardware:** Win32 **Raw Input HID** (`user32.dll`, `hid.dll`), **XInput** (`xinput1_4.dll` / `xinput1_3.dll` via `XInputGetStateEx`), **WinMM** (`winmm.dll`) e **Keyboard Hook** nativo do AHK (`Hotkey` passthrough)
- **Diálogos Nativos do Windows:** `comdlg32.dll` (`ChooseColorW`), `dwmapi.dll` e controles nativos `Gui` / `MenuBar`
- **Persistência:** parser/serializer **JSON** UTF-8 em AHK v2 puro (`src/utils/Json.ahk`), salvando perfis em `profiles/*.json` e preferências locais em `settings.json`

---

## Estrutura do Projeto

```text
JoystickPxg/
├── JoystickPxg.ahk                      # Ponto de entrada principal e atalhos globais
├── README.md                            # Documentação em inglês
├── README.pt-BR.md                      # Documentação em português (BR)
├── LICENSE                              # Licença MIT
├── settings.json                        # Configurações locais e posições dos widgets (ignorado no git)
├── profiles/
│   └── default.json                     # Perfil padrão (mapeamentos, widgets e layouts salvos)
├── src/
│   ├── utils/
│   │   └── Json.ahk                     # Parser e serializer JSON em AHK v2 puro
│   ├── input/
│   │   ├── HidRawInput.ahk              # Motor Raw Input HID + detector RAWBIT com calibração
│   │   ├── XInputEngine.ahk             # Motor XInput com XInputGetStateEx (botão PS/Guide)
│   │   ├── WinMMJoystick.ahk            # Motor legado WinMM (joyGetPosEx)
│   │   └── KeyboardSync.ahk             # Sincronizador de teclado físico via hotkeys (~)
│   ├── core/
│   │   ├── ConfigManager.ahk            # Perfis JSON, metadados de widgets, layouts e settings
│   │   ├── ActionExecutor.ahk           # Executor não-bloqueante, step_cycle, overrides e cooldowns
│   │   └── InputManager.ahk             # Orquestrador unificado de entradas e Modo Detectar
│   └── ui/
│       ├── MainWindow.ahk               # Janela principal, menu Widgets e tabela ao vivo
│       ├── DetectDialog.ahk             # Modal "+ Detectar Botão" com calibração de repouso
│       ├── ActionEditor.ahk             # Editor de Tecla, Combo, Mouse, Macro e seção Widget HUD
│       ├── StepOverridesDialog.ahk      # Configurador de trocas dinâmicas de botão por passo
│       ├── StepStyleDialog.ahk          # Editor de cor, texto, foto, forma geométrica e cooldown
│       ├── RotationWindow.ahk           # Renderizador transparente de Widgets (6 formas em GDI+)
│       ├── RotationManager.ahk          # Gerenciador de múltiplos widgets, snap magnético e layouts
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
    └── test_widgets_shapes.ahk          # Widgets sem controle, ação única e todas as 6 formas
```

---

## Pré-requisitos e Como Usar

### Pré-requisitos

- **Windows 10 ou Windows 11**
- **[AutoHotkey v2.0+](https://www.autohotkey.com/)** instalado

### Primeiros Passos

1. Instale o **AutoHotkey v2**.
2. Execute `JoystickPxg.ahk` (para jogos que rodam como Administrador, clique com o botão direito e escolha **Executar como administrador**).
3. **Para mapear um botão do controle:**
   - Clique em **`+ Detectar Botão`**, solte o controle por ~0,4s durante a calibração, aperte o botão/analógico/D-Pad desejado e configure a ação no **Editor de Ação**.
4. **Para criar um Widget independente (sem controle):**
   - Clique em **`+ Novo Widget`** (na barra principal ou em **`Widgets → + Novo Widget`**), configure **Tecla Simples / Combinação / Mouse** ou **Macro (`1 ação por clique`)**, escolha a **Forma**, o **Tamanho** e o **Estilo / Foto**, e salve.
5. **Para organizar seu HUD:**
   - Use o menu **`Widgets`** para abrir/fechar widgets, ligar o **`Grid de alinhamento`** com encaixe magnético, salvar presets em **`Layouts salvos`** e ativar **`Bloquear widgets`** na hora de jogar.

---

## Executando os Testes Automatizados

Todas as 11 suítes de testes rodam diretamente no AutoHotkey v2 sem dependências externas (393 verificações no total):

```powershell
$ahk = "C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe"
Get-ChildItem tests\test_*.ahk | ForEach-Object {
    $p = Start-Process -FilePath $ahk -ArgumentList "/ErrorStdOut", "`"$($_.FullName)`"" -Wait -PassThru -NoNewWindow
    Write-Host "$($_.Name) -> EXIT=$($p.ExitCode)"
}
```

Você também pode validar a sintaxe e o carregamento do script principal com:

```powershell
& "C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe" /validate /ErrorStdOut JoystickPxg.ahk
```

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
