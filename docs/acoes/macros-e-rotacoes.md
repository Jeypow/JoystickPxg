# Macros, Rotações e Trocas Dinâmicas (Overrides)

A aba **`Macro / Passos`** é um dos recursos mais poderosos do JoystickPxg. Todas as macros rodam de forma **não-bloqueante** (via `SetTimer`), permitindo apertar outros botões sem travar o programa.

## Os 4 Modos de Macro

| Modo | Como funciona |
| :--- | :--- |
| **1. Executar sequência 1 vez (`once`)** | Ao acionar, executa todos os passos da lista em ordem respeitando os tempos em `ms` e para no final. |
| **2. Repetir enquanto segura (`while_held`)** | Executa a sequência em loop contínuo enquanto você mantém o botão pressionado; para imediatamente ao soltar. |
| **3. Alternar loop (`toggle_loop`)** | 1º aperto liga a repetição contínua; 2º aperto desliga com segurança. |
| **4. Uma ação por clique — Ciclo / Rotação (`step_cycle`)** | **1º clique** dispara o Passo 1; **2º clique** dispara o Passo 2; ... ao terminar o último passo, **volta automaticamente para o Passo 1**. |

---

## Configurando Passos e Atrasos (`ms`)

![Aba Macro e Passos — Rotação de 5 passos com Estilo do Passo, Trocas de Botão e Trocar Todos ms](/screenshots/05-widget-macro-passos.png)

Para cada passo da macro você define:
- **Tecla / Combo:** ex.: `F1`, `Ctrl+1`, `Space`.
- **Atraso após (`ms`):** quanto tempo (em milissegundos) esperar antes de disparar o próximo passo (ex.: `250` ms = 0,25 segundo).
- **Estilo do Passo:** cor, texto, foto, forma geométrica e cooldown individual daquele passo no widget visual.

### Alterando Todos os Atrasos de Uma Vez (`Trocar Todos ms...`)

Se você montou uma macro com vários passos e quer deixá-la mais rápida ou mais lenta sem editar linha por linha:

1. Na aba **`Macro / Passos`**, clique no botão **`Trocar Todos ms...`**.
2. Digite o novo valor em milissegundos (ex.: `150` ou `400`) e confirme.
3. Todos os passos da macro são atualizados e salvos de uma só vez.

---

## Como Funciona a Rotação Visual (`step_cycle`)

Quando o modo **`Uma ação por clique (Ciclo / Rotação)`** está selecionado e o widget está visível na tela:

- O widget exibe automaticamente **um símbolo para cada passo** da lista (2, 3, 6, 8, 12+ passos).
- Ao acionar pelo controle, pelo gatilho do teclado, clicando em um símbolo específico ou apertando a tecla correspondente no teclado físico:
  - O símbolo daquele passo **muda de cor e cresce `+5px`**;
  - O símbolo anterior volta ao estado inativo;
  - O cooldown daquele passo começa a contar (se configurado).

---

## Trocas Dinâmicas de Botão por Passo (`Step Overrides`)

O recurso de **Trocas por Passo** permite que cada passo de uma rotação mude temporariamente o que **outro botão do controle** faz!

### Exemplo Prático

Imagine que você tem:
- **Botão L1 (Rotação de Posturas):** Passo 1 (*Fogo*), Passo 2 (*Gelo*), Passo 3 (*Raio*).
- **Botão X (Ataque Principal):** por padrão envia `F1`.

Com **Trocas por Passo (`Trocas de Botão...`)**:
- Quando **L1** estiver no **Passo 1 (Fogo)** → o **Botão X** passa a enviar **`Ctrl+1`**.
- Quando **L1** avançar para o **Passo 2 (Gelo)** → o **Botão X** passa a enviar **`Ctrl+2`**.
- Quando **L1** avançar para o **Passo 3 (Raio)** → o **Botão X** passa a enviar **`Ctrl+3`** (ou volta ao padrão).

### Como Configurar

![Janela de Trocas Dinâmicas de Botão por Passo (Step Overrides)](/screenshots/09-trocas-de-botao.png)

1. Selecione sua macro em modo **`Uma ação por clique (Ciclo / Rotação)`**.
2. Na aba **`Macro / Passos`**, selecione o passo desejado na lista.
3. Clique em **`Trocas de Botão...`** (`StepOverridesDialog`).
4. Escolha qual outro botão/mapeamento do perfil será alterado enquanto aquele passo estiver ativo e defina a nova ação dele.
5. Salve. Sempre que houver troca de passo, o JoystickPxg solta com segurança qualquer tecla que estivesse segurada antes de aplicar a nova função.

### Teste o Ciclo + Troca Dinâmica (Step Override) ao Vivo

Clique em **🎮 Próximo Passo (Ciclo)** abaixo e observe a barra dourada de **Troca Dinâmica** mudando a função do **Botão X** automaticamente a cada passo:

<HudPlayground initial-shape="rounded" initial-fade-mode="always" />
