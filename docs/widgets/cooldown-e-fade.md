# Temporizador (Cooldown) e Modos de Fade

O sistema de **Temporizador (Cooldown)** controla o tempo de recarga das suas habilidades diretamente no widget e impede cliques repetidos enquanto a skill ainda está recarregando.

## Onde Configurar o Cooldown

Você pode configurar um temporizador em dois níveis:

1. **No Widget inteiro (Aba `Temporizador & Fade`):** ideal para widgets de ação única (ex.: uma habilidade com 3 minutos de recarga).
2. **Em cada Passo individual (`Macro / Passos → Estilo do Passo`):** ideal para macros de rotação (`step_cycle`) onde cada skill tem um tempo diferente (ex.: Passo 1 = `15s`, Passo 2 = `3m`, Passo 3 = `45s`).

Em ambos os casos, basta informar o número e escolher a unidade (**`seg`** ou **`min`**). Defina `0` para desativar o cooldown.

---

## Os 3 Modos de Exibição e Fade

<div class="shot-showcase">
  <figure class="shot-card">
    <img src="/screenshots/06-widget-temporizador-fade.png" alt="Aba Temporizador e Fade — Modo Escuro" />
    <figcaption>Aba Temporizador &amp; Fade — Modo Escuro</figcaption>
  </figure>
  <figure class="shot-card">
    <img src="/screenshots/06-widget-temporizador-fade-claro.png" alt="Aba Temporizador e Fade — Modo Claro" />
    <figcaption>Aba Temporizador &amp; Fade — Modo Claro</figcaption>
  </figure>
</div>

Na aba **`Temporizador & Fade`**, escolha como o widget deve se comportar na tela durante a recarga:

| Modo | Comportamento ao Acionar | Durante o Cooldown | Quando Zera |
| :--- | :--- | :--- | :--- |
| **1. Sempre visível (`always`)** | Permanece na tela com máscara escura translúcida | Mostra arco radial (círculo) ou barra de progresso (outras formas) + contagem ao vivo (`3:00`, `2:05`, `45s`) | Volta ao visual normal pronto para uso |
| **2. Exibir somente quando pronto (`only_when_ready`)** | Some imediatamente da tela (`0%` opacidade e *click-through*) | Fica invisível sem atrapalhar a visão do jogo | Reaparece suavemente em fade quando o temporizador zera |
| **3. Sumir ao acionar e voltar em fade carregando (`fade_in_during_cd`)** | Desaparece ao acionar (`0%`) | Vai reaparecendo gradualmente em fade conforme o tempo passa, exibindo também a contagem regressiva de segundos | Atinge a opacidade configurada pronto para uso |

---

## Testando na Tela Antes de Jogar

Na aba **`Temporizador & Fade`**, clique em **`▶ Testar Temporizador / Fade na Tela`**:
- O JoystickPxg dispara uma prévia visual imediata do cooldown e da animação de fade direto no widget aberto, sem enviar a tecla para o jogo.
- Isso permite ajustar a opacidade, o modo de fade e o tempo exato até ficar do jeito que você quer.

### Simule os 3 Modos de Fade Aqui Mesmo

Troque o seletor **Modo de Temporizador & Fade** abaixo e clique nos widgets para comparar os três comportamentos ao vivo:

<HudPlayground initial-shape="circle" initial-fade-mode="fade_in_during_cd" />

---

## Comportamento Inteligente nas Rotações (`step_cycle`)

Quando você usa cooldowns individuais em uma macro de sequência cíclica:

- **Clique direto no símbolo em recarga:** é bloqueado com segurança até o tempo zerar (nenhuma tecla é enviada).
- **Acionamento pelo botão do controle ou gatilho do teclado:** se o próximo passo da fila ainda estiver em cooldown, o JoystickPxg **pula automaticamente** os passos em recarga e dispara o próximo passo pronto!
- Se **todos** os passos estiverem em cooldown, o disparo é ignorado até que pelo menos um fique pronto.

::: tip Sincronia com o teclado físico
Se você apertar a tecla diretamente no teclado físico (ex.: `Ctrl+1`), o `KeyboardSync` também inicia automaticamente o cooldown e o fade daquele widget/passo na tela!
:::
