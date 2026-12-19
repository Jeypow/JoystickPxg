# Grid Magnético, Modo Travado e Layouts Salvos

Quando você tem vários widgets e grupos abertos ao mesmo tempo, o **Grid**, o **Modo Travado** e os **Layouts Salvos** garantem que sua interface fique alinhada e protegida durante a partida.

---

## Grid de Alinhamento Magnético

Clique em **`Grid: OFF`** na barra superior (ou pelo menu `Widgets`) para ativar a grade visual:

- Uma grade translúcida **em tela inteira** aparece sobre a área de trabalho sem bloquear cliques (`WS_EX_TRANSPARENT` + `WS_EX_NOACTIVATE`).
- **Linhas finas a cada `20px`**, **linhas reforçadas a cada `100px`** e **eixos centrais da tela** facilitam centralizar barras de skills.
- **Snap Magnético em Tempo Real:** enquanto o Grid está ligado, arrastar qualquer widget ou grupo encaixa automaticamente:
  1. Primeiro às **bordas (topo, base, esquerda, direita) e centros de outros widgets vizinhos**;
  2. Caso não haja vizinho próximo, à linha mais próxima do grid (`20px`).
- **Alinhamento em 1 clique:** use **`Alinhar Todos ao Grid`** (menu `Widgets`) ou **`Alinhar Grupo ao Grid`** (aba `Posição & Grid` do grupo) para organizar todos de uma vez.

![Aba Posição e Grid do Grupo — Deslocamento em bloco, Alinhar ao Grid e Salvar Layout](/screenshots/02-grupo-posicao-grid.png)

---

## Modo Travado (`Travado` / `Bloquear widgets`)

Depois de deixar todos os widgets no tamanho e na posição perfeitos, clique em **`Destravado`** no topo (ou clique direito em qualquer widget → **`Bloquear widgets`**):

- O botão muda para **`Travado`**.
- **Arrastar widgets fica bloqueado** — você pode clicar rápido nos botões durante o combate sem arrastar nada sem querer.
- **Menus de clique direito de edição ficam bloqueados** nos widgets da tela.
- Todos os widgets continuam **100% clicáveis** para executar suas ações na janela alvo sem roubar o foco do jogo.

::: tip Desbloquear novamente
Para voltar a mover ou editar widgets pela tela, clique em **`Travado`** na barra superior da janela principal (ou no menu `Widgets`).
:::

---

## Layouts Salvos por Perfil

Cada perfil permite salvar **múltiplos layouts nomeados** (por exemplo: *Monitor FullHD*, *Tela Dividida*, *Modo Boss*):

1. Posicione seus widgets e grupos na tela como desejar.
2. Abra o menu **`Widgets → Layouts salvos → Salvar layout atual...`** e dê um nome.
3. Sempre que quiser alternar de organização, basta escolher o layout salvo em **`Widgets → Layouts salvos`** — todas as janelas saltam instantaneamente para as posições gravadas.
