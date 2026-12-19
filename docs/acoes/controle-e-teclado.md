# Controle, Teclado e Sincronização

O **JoystickPxg** unifica **três formas de acionar qualquer widget** mantendo tudo sincronizado em tempo real:

```text
  ┌─────────────────────┐      ┌──────────────────────┐      ┌──────────────────────┐
  │ Botões do Controle  │      │   Teclado Físico     │      │   Widget na Tela     │
  │ (HID / XInput / MM) │      │ (Gatilho $ / Sync ~) │      │  (Clique no HUD)     │
  └──────────┬──────────┘      └──────────┬───────────┘      └──────────┬───────────┘
             │                            │                             │
             └────────────────────────────┼─────────────────────────────┘
                                          ▼
                                   ActionExecutor
                     • Executa tecla / combo / mouse / macro
                     • Avança rotação (step_cycle) e overrides
                     • Inicia e respeita cooldowns e fade
                                          │
                                          ▼
                            RotationManager → Widgets
                   (Atualiza destaque +5px, cooldown e fade)
```

---

## 1. Detectando Botões do Controle (`+ Controle`)

O JoystickPxg usa **3 motores simultâneos** para reconhecer praticamente qualquer controle USB ou Bluetooth:

- **HID Raw Input (`user32.dll` + `hid.dll`):** escuta em segundo plano mesmo com o jogo focado e inclui o modo **`RAWBIT`** com calibração automática de repouso (detecta botões extras/ocultos do DualShock 3 sem ruído do giroscópio).
- **XInput Estendido (`XInputGetStateEx`):** detecta todos os 15 botões XInput **incluindo o botão PS / Guide**, além de gatilhos e analógicos.
- **WinMM (Fallback):** garante compatibilidade com controles DirectInput legados e gamepads virtuais.

### Passo a Passo para Vincular um Botão

![Assistente Detectar e Adicionar Botão — HID, XInput, WinMM e Calibração de Repouso](/screenshots/12-detectar-controle.png)

1. Clique em **`+ Controle`** na barra lateral (ou em **`Trocar Botão do Controle`** na aba `Ação / Gatilho` de um widget existente).
2. Aguarde a breve calibração de repouso sem encostar no controle.
3. Pressione o botão ou direção do analógico desejado.
4. O controle é registrado automaticamente no perfil.

::: tip Monitor ao Vivo (`Monitor HID`)
Se algum botão não responder como esperado, clique em **`Monitor HID`** no topo da janela principal para ver em tempo real quais dispositivos estão conectados, qual motor detectou o clique e o relatório hexadecimal bruto do controle.
:::

![Monitor de Dispositivos e Debug HID em Tempo Real](/screenshots/11-monitor-hid.png)

---

## 2. Gatilho do Teclado no Widget (`Gatilho do Teclado`)

![Aba Ação e Gatilho — Sinal do Controle e Gatilho do Teclado no Widget](/screenshots/04-widget-acao-gatilho.png)

Você **não precisa de um controle** para usar macros, rotações ou cooldowns! Qualquer widget pode ser acionado por uma tecla ou combinação do seu próprio teclado (ex.: `G`, `F8`, `Alt+Q`):

1. Selecione o widget na barra lateral e abra a aba **`Ação / Gatilho`**.
2. No campo **`Gatilho do Teclado`**, você pode:
   - Clicar em **`Capturar...`** e pressionar a tecla/atalho desejado; ou
   - Digitar diretamente no campo (ex.: `Ctrl+Shift+G`) e clicar em **`Aplicar`** (ou sair do campo).
3. Para remover o gatilho, clique em **`Limpar`**.

### Como o Gatilho Funciona (`Bloqueada / Substituída`)

- Enquanto o JoystickPxg estiver **ATIVO**, as **hotkeys do grupo** estiverem ligadas e você estiver dentro da **Janela Alvo** configurada, a tecla física é **bloqueada e substituída** (hook `$` + `HotIf`) pela ação/macro do widget.
- Quando você sai do jogo (muda para o navegador/Discord), pausa o JoystickPxg (`Ctrl+Alt+P`) ou desliga as hotkeys do grupo, a tecla **volta instantaneamente ao normal** para digitar!

---

## 3. Sincronização Passiva com o Teclado Físico (`KeyboardSync`)

Mesmo sem configurar um gatilho bloqueador, se você tem um widget que envia `Ctrl+1` (ou uma rotação com `Ctrl+1`, `Ctrl+2`, `Ctrl+3`):

- Quando você pressiona **`Ctrl+1` direto no seu teclado**, o `KeyboardSync` detecta o aperto via hook *passthrough* (`~^1`).
- A tecla passa nativamente para o jogo **sem duplicar** e **sem causar loop**, enquanto o JoystickPxg **sincroniza o HUD** automaticamente (destaca o símbolo correspondente, avança o próximo passo da rotação, aplica os *overrides* e inicia o cooldown/fade).

---

## 4. Clicando Diretamente no Widget na Tela

- Todos os widgets usam `WS_EX_NOACTIVATE`: clicar com o mouse sobre o símbolo **envia a ação para a janela alvo sem roubar o foco do jogo**.
- Em widgets de rotação, você pode clicar diretamente em qualquer círculo/símbolo específico (ex.: pular direto para o Símbolo #4), e a próxima ação do controle continuará a partir dali.

---

## Dicas para DualShock 3 (`DsHidMini`)

- Nos modos **`DS4`**, **`SDF`** e **`SXS`** do `DsHidMini`, os botões são lidos via **HID Raw Input**.
- No modo **`XInput`**, o botão **PS / Guide** também é reconhecido via `XInputGetStateEx`.
- Se o botão PS abrir a **Game Bar do Windows**, desative em: *Configurações do Windows → Jogos → Game Bar → desmarque "Abrir a Game Bar usando este botão em um controle"*.
