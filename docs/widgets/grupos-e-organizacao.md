# Grupos, Drag-and-Drop e Hotkeys

Os **Grupos** permitem organizar dezenas de widgets como pastas (ex.: *Teleporte*, *Hunt*, *PvP*, *Buffs*), controlando exibição, escala, movimentação e hotkeys de todos eles juntos.

## Criando e Organizando Grupos

1. Clique em **`+ Grupo`** na barra lateral esquerda e dê um nome (ex.: *Teleporte*).
2. Para colocar um widget dentro do grupo:
   - **Arraste e solte** o widget diretamente sobre o nome do grupo na árvore à esquerda; ou
   - Clique com o botão direito no grupo e escolha **`+ Novo Widget neste Grupo`**; ou
   - Na aba **`Geral`** do widget, selecione o grupo no campo de destino.
3. Para retirar um widget de um grupo, arraste-o para a seção **`Sem Grupo`**.

::: info Exclusão segura de grupo
Excluir um grupo **não apaga** os widgets que estavam dentro dele — todos voltam automaticamente para `Sem Grupo` preservando suas macros e configurações.
:::

---

## Visibilidade vs Hotkeys (Controles Independentes)

![Aba Grupo no JoystickPxg — Visibilidade, Hotkeys independentes, Arrastar junto e Escala](/screenshots/01-grupo-geral.png)

No painel do Grupo (aba **`Grupo`**) ou pelo **clique direito** no grupo na barra lateral, você controla **dois estados independentes**:

| Opção | O que controla | Exemplo de uso |
| :--- | :--- | :--- |
| **Exibir na tela** (`Grupo visível`) | Mostra ou oculta os botões flutuantes na tela | Esconder os botões visuais para deixar a tela limpa, mas continuar usando os atalhos no teclado/controle. |
| **Ativar hotkeys do grupo** | Liga ou desliga todos os gatilhos de teclado e controle do grupo | Desligar completamente os atalhos de um grupo *PvP* enquanto estiver farmando, sem precisar apagar nada. |

Quando as hotkeys de um grupo estão desligadas, a árvore exibe o selo **`[Hotkeys OFF]`** ao lado do nome do grupo para você identificar na hora.

### Troca Exclusiva (`Só Este Grupo`)

Clique em **`Só Este Grupo`** no painel do grupo para ocultar todos os outros grupos abertos e exibir **apenas** os widgets daquele grupo em 1 clique — ideal para alternar rapidamente entre um grupo de *Teleporte* e um grupo de *Combate*.

### Reabertura Automática

Todos os grupos e widgets que estiverem marcados como visíveis são **reabertos automaticamente** nas mesmas posições sempre que você abre o JoystickPxg ou troca de perfil.

---

## Mover Grupo Inteiro vs Mover 1 Widget Só

Por padrão, grupos têm a opção **`Arrastar grupo inteiro junto`** ativada: ao arrastar qualquer widget do grupo na tela, todos os outros widgets daquele grupo acompanham o movimento preservando o alinhamento relativo entre eles.

Mas você pode mover apenas **um único widget** dentro do grupo a qualquer momento de **três maneiras**:

1. **Atalho rápido (recomendado):** segure a tecla **`Alt` enquanto arrasta** o widget — o `Alt` inverte temporariamente o comportamento (move só aquele 1 widget, sem mexer nos outros).
2. **Clique direito no próprio widget na tela:** clique com o botão direito sobre o widget e desmarque **`Mover grupo inteiro junto (Alt inverte)`**.
3. **Painel do Grupo:** selecione o grupo na árvore, abra a aba **`Grupo`** e desmarque **`Arrastar grupo inteiro junto`**.

::: tip Dica prática
Deixe **Arrastar grupo inteiro junto** ligado para posicionar o bloco todo na tela, e use **`Alt + arrastar`** sempre que quiser ajustar a distância fina de um único botão dentro do grupo.
:::

---

## Tamanho / Escala do Grupo e Deslocamento em Bloco

- **Escala do Grupo (`40%` a `200%`):** na aba **`Grupo`**, mova o controle de escala para aumentar ou diminuir proporcionalmente todos os widgets do grupo de uma vez, sem perder a largura/altura base individual de cada widget.
- **Deslocamento fino (`Posição & Grid`):** use os botões direcionais (`↑`, `↓`, `←`, `→`) para mover o grupo inteiro pixel a pixel ou em passos do grid, e use **`Alinhar Grupo ao Grid`** para encaixar todos os widgets do grupo automaticamente.

---

## Ícones Personalizados na Barra Lateral

Tanto grupos quanto widgets possuem ícones na árvore lateral:
- Por padrão, grupos usam um ícone de **pasta simples** e widgets usam um **círculo simples**.
- Para personalizar, clique com o botão direito no grupo ou widget (ou no painel direito) e escolha **`Trocar Ícone...`**. O seletor abre automaticamente em `assets/icons/groups/` ou `assets/icons/widgets/`.

---

## Pacotes de Widgets (`Widgets → Pacotes de Widgets`)

![Janela de Pacotes e Pastas de Widgets](/screenshots/10-pacotes-de-widgets.png)

Além dos Grupos hierárquicos da barra lateral, o menu **`Widgets`** mantém o gerenciador de **Pacotes de Widgets** para combinações rápidas:
- **Abrir pacote (substituir):** fecha os widgets atuais e abre só os widgets daquele pacote.
- **Abrir somando:** abre os widgets do pacote sem fechar os que já estão na tela.
- **Fechar pacote:** fecha apenas os widgets pertencentes àquele pacote.
