# JoystickPxg

Simulador universal de teclado, mouse e macros temporizadas para controles em **AutoHotkey v2**, inspirado no **JoyToKey** e projetado especialmente para detectar **todos os botões do DualShock 3 (incluindo botões extras/ocultos)** e qualquer outro controle USB/Bluetooth.

## Principais Recursos

- **Detecção Universal de Botões ("Detectar e Adicionar")**:
  - **HID Raw Input (`user32.dll` + `hid.dll`)**: escuta controles em segundo plano (`RIDEV_INPUTSINK`) em todas as *Usage Pages* de botões, eixos analógicos, gatilhos e D-Pad/Hat Switch.
  - **Fallback de Bits Brutos (`RAWBIT`)**: calibra o ruído de repouso (como giroscópio/acelerômetro do DualShock 3) e detecta mudanças de bits diretamente no pacote HID bruto — capturando botões extras que outros emuladores não enxergam.
  - **XInput Estendido (`XInputGetStateEx`, ordinal 100)**: detecta todos os 15 botões de controles XInput, **incluindo o botão PS / Guide (`0x0400`)**, além de gatilhos `LT/RT` e analógicos.
  - **Fallback WinMM (`winmm.dll\joyGetPosEx`)**: compatibilidade extra para drivers legados/DirectInput ou controles virtuais.
- **Atribuição Completa de Funções**:
  - **Tecla Simples**: *Segurar (Hold)*, *Toque (Tap)*, *Alternar (Toggle)* ou *Turbo (auto-repetição em ms)*.
  - **Combinações de Teclas**: `Ctrl`, `Shift`, `Alt`, `Win` + tecla principal (com botão **Capturar Combinação**).
  - **Mouse**: cliques esquerdo/direito/meio/X1/X2, duplo clique, scroll e auto-click.
  - **Macros / Sequências Temporizadas**: crie sequências de teclas, combinações, cliques e atrasos em milissegundos (`ms`) com execução *não-bloqueante* (1x, repetir segurando ou loop liga/desliga).
- **Monitor ao Vivo (Debug HID)**: visualize todos os dispositivos conectados, eventos em tempo real e o pacote hexadecimal HID bruto para testar e adicionar qualquer botão diretamente.
- **Perfis e Filtro de Janela**: salve perfis em `profiles/*.json`, limite a ativação a uma janela/jogo específico (ex: `pxg.exe`) e pause/retome de qualquer lugar com `Ctrl+Alt+P`.

## Pré-requisitos

- **Windows 10 / 11**
- **[AutoHotkey v2.0+](https://www.autohotkey.com/)** instalado

## Como Usar

1. Instale o **AutoHotkey v2**.
2. Dê duplo clique em `JoystickPxg.ahk` (para jogos executados como Administrador, clique com o botão direito e escolha **Executar como administrador**).
3. Clique em **`+ Detectar e Adicionar Botão`**:
   - Solte o controle por ~0,4s enquanto o app calibra o repouso.
   - Aperte o botão (ou mova o eixo/D-Pad) que deseja mapear.
   - Dê um nome amigável (ex: `Botão PS`, `X`, `R2`, `Extra 1`) e clique em **Adicionar Botão**.
4. No **Editor de Ação** que abrir em seguida, escolha entre:
   - **Tecla Simples** (use **Capturar Tecla** e aperte a tecla desejada no teclado)
   - **Combinação** (use **Capturar Combinação**, ex: `Ctrl+1`)
   - **Mouse**
   - **Macro / Sequência** (adicione teclas/cliques + tempos em `ms`)
5. Use **`Monitor ao Vivo (Debug HID)`** caso queira inspecionar os pacotes brutos do seu DualShock 3 ou verificar qual motor (`HID`, `XInput` ou `WinMM`) está enxergando um botão extra.

## Dicas para DualShock 3 no Windows

- **Se você usa `DsHidMini`**: os modos **DS4**, **SDF** ou **SXS** expõem os botões via HID; o modo **XInput** expõe via XInput (com suporte ao botão PS via `XInputGetStateEx`).
- **Botão PS abrindo a Game Bar do Windows**: desative em *Configurações do Windows → Jogos → Game Bar → "Abrir Game Bar usando este botão no controle"*.
- **Se um jogo ignorar as teclas enviadas**:
  - Deixe o modo de envio em **`Event (Jogos)`** na barra superior.
  - Execute o `JoystickPxg.ahk` **como Administrador** se o jogo também rodar elevado.

## Estrutura do Projeto

```text
JoystickPxg/
├── JoystickPxg.ahk              # Ponto de entrada principal
├── profiles/
│   └── default.json             # Perfil padrão salvo em JSON
└── src/
    ├── utils/
    │   └── Json.ahk             # Parser e serializer JSON em AHK v2 puro
    ├── input/
    │   ├── HidRawInput.ahk      # Motor Raw Input HID + detector de Bits Brutos
    │   ├── XInputEngine.ahk     # Motor XInput com XInputGetStateEx (Guide/PS)
    │   └── WinMMJoystick.ahk    # Motor legado WinMM (joyGetPosEx)
    ├── core/
    │   ├── ConfigManager.ahk    # Perfis JSON e configurações
    │   ├── ActionExecutor.ahk   # Executor não-bloqueante de teclas, combos, mouse e macros
    │   └── InputManager.ahk     # Orquestrador unificado e Modo Detectar
    └── ui/
        ├── MainWindow.ahk       # Interface principal (estilo JoyToKey)
        ├── DetectDialog.ahk     # Modal "Detectar e Adicionar Botão"
        ├── ActionEditor.ahk     # Editor de Tecla, Combo, Mouse e Macro Temporizada
        └── DeviceMonitor.ahk    # Monitor ao Vivo e Debug HID (hex)
```
