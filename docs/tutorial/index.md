# Tutorial Prático: Do Zero ao HUD Profissional

Assim como um **Cookbook**, este tutorial guia você **passo a passo** construindo um setup real no **JoystickPxg** — desde a primeira abertura até exportar seu perfil completo (com posições salvas) para enviar a um amigo.

::: info Tempo estimado: 10 minutos
Ao final das 5 lições você terá criado:
- Um perfil isolado para o seu jogo (com **Janela Alvo** ativa);
- Um grupo **`Combate`** com fotos personalizadas em `assets/`;
- Uma **Rotação de 4 Skills** com destaque `+5px`, cooldown e fade;
- Uma **Troca Dinâmica de Botão** + **Gatilho de Teclado**;
- Tudo alinhado no **Grid Magnético**, **Travado** e **Exportado** em 1 arquivo `.json`.
:::

---

## Lição 1 — Criar seu Perfil e Travar na Janela do Jogo

Antes de criar botões, vamos garantir que suas macros só funcionem dentro do jogo (e nunca atrapalhem seu navegador ou Discord).

1. Abra o **JoystickPxg**.
2. Na linha superior, ao lado de **`Perfil:`**, clique em **`+`** e crie um perfil chamado `meu_jogo`.
3. No campo **`Janela alvo:`**, digite o executável do seu jogo (ex.: `pxgme.exe`) e clique em **`OK`**.
4. Observe o selo verde no topo esquerdo mudar de `Global` para o nome da sua janela alvo.
5. Mantenha **`Envio:`** em **`Event (Jogos)`**.

::: tip Atalho de emergência
A qualquer momento você pode pausar ou retomar todos os atalhos pressionando <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>P</kbd>.
:::

---

## Lição 2 — Criar um Grupo e um Widget com Foto de `assets/`

Agora vamos criar uma pasta organizada na barra lateral e adicionar seu primeiro botão flutuante com imagem.

1. Na barra lateral esquerda, clique em **`+ Grupo`** e digite **`Combate`**.
2. Coloque suas imagens PNG ou JPG dentro de `assets\buttons\skills\` (na pasta do programa).
3. Clique com o botão direito no grupo **`Combate`** → **`+ Novo Widget neste Grupo`**.
4. Com o widget selecionado, configure no painel direito:
   - **Aba `Ação / Gatilho`:** escolha **`Combinação`**, marque `Ctrl` + tecla `1` (ou a tecla da sua skill).
   - **Aba `Exibição`:**
     - Marque **`Exibir como Widget na tela`**;
     - Escolha a forma (ex.: **`Hexágono`** ou **`Círculo`**);
     - Ajuste Largura × Altura (ex.: `64 × 64 px`) e Opacidade (`70%`);
     - Clique em **`Estilo do Widget...` → `Foto`** — o seletor abre direto dentro de `assets\buttons\`! Escolha sua imagem e deixe o recorte em **`Cover`**.
5. Dê **duplo clique** no grupo **`Combate`** na barra lateral para exibir o widget na tela.

![Aba Exibição do Widget no JoystickPxg](/screenshots/03-widget-exibicao.png)

![Editor de Estilo do Widget — Cores, Foto e Forma](/screenshots/08-estilo-do-widget.png)

---

## Lição 3 — Montar uma Rotação Cíclica com Cooldown e Fade

Agora vamos criar uma macro de **1 ação por clique** que avança automaticamente entre 4 habilidades, destacando cada uma com `+5px` e mostrando o temporizador.

1. Clique em **`+ Controle`** (se tiver controle conectado) ou **`+ Widget`** (para usar teclado/mouse) e arraste o novo item para dentro do grupo **`Combate`**.
2. No painel direito, abra a aba **`Macro / Passos`**:
   - Em **Modo da Macro**, selecione **`Uma ação por clique (Ciclo / Rotação)`**.
   - Adicione 4 passos na lista (ex.: `Ctrl+1`, `Ctrl+2`, `Ctrl+3`, `Ctrl+4`).
   - Se quiser ajustar o tempo entre passos de uma macro normal, lembre-se do botão **`Trocar Todos ms...`** que atualiza todos de uma vez.
3. Para cada passo da lista, clique em **`Estilo do Passo...`** para definir:
   - **Texto curto** (ex.: `Fogo`, `Gelo`, `Raio`, `Cura`) ou **Foto**;
   - **Cor inativa / ativa**;
   - **Cooldown individual** (ex.: `15 seg` ou `3 min`).
4. Abra a aba **`Temporizador & Fade`**:
   - Escolha um dos 3 modos — por exemplo **`Sumir ao acionar e voltar em fade carregando`**.
   - Clique em **`▶ Testar Temporizador / Fade na Tela`** para ver o efeito ao vivo sem enviar a tecla para o jogo!

![Configuração de Macro em Modo Ciclo / Rotação no JoystickPxg](/screenshots/05-widget-macro-passos.png)

![Aba Temporizador e Fade no JoystickPxg](/screenshots/06-widget-temporizador-fade.png)

### Veja o resultado funcionando aqui mesmo

<HudPlayground initial-shape="hexagon" initial-fade-mode="fade_in_during_cd" />

---

## Lição 4 — Troca Dinâmica de Botão (Override) e Gatilho do Teclado

### A. Mudar outro botão conforme o passo da rotação

1. Selecione sua rotação na árvore esquerda e abra a aba **`Macro / Passos`**.
2. Clique no **Passo 1 (`Fogo`)** e depois no botão **`Trocas de Botão...`**.
3. Escolha outro mapeamento do perfil (ex.: seu `Botão X`) e configure para enviar **`F1`** enquanto o Passo 1 estiver ativo.
4. Repita no **Passo 2 (`Gelo`)** apontando o mesmo `Botão X` para **`F2`**.
5. Agora, toda vez que sua rotação trocar de postura, o `Botão X` muda automaticamente de função!

### B. Acionar qualquer widget por uma tecla do teclado

1. Selecione qualquer widget e abra a aba **`Ação / Gatilho`**.
2. Em **`Gatilho do Teclado`**, clique em **`Capturar...`** (ou digite direto, ex.: `G` ou `Alt+Q`) e clique em **`Aplicar`**.
3. Dentro da **Janela Alvo**, apertar essa tecla dispara o widget (substituindo a tecla original). Fora do jogo, a tecla volta ao normal.

::: tip Hotkeys independentes da tela
Se quiser desligar temporariamente os atalhos de um grupo inteiro sem apagar nada — ou esconder os botões na tela mantendo os atalhos ligados — clique com o botão direito no grupo na árvore esquerda e alterne **`Exibir na tela`** e **`Ativar hotkeys do grupo`** separadamente!
:::

---

## Lição 5 — Alinhar no Grid, Travar e Exportar o Perfil

1. Clique em **`Grid: OFF`** no topo da janela principal para ligar a grade magnética de `20px`.
2. Arraste seu grupo na tela: todos os widgets do grupo se movem juntos!
   - Quer ajustar a posição de **só 1 widget** dentro do grupo? Segure <kbd>Alt</kbd> **enquanto arrasta** esse widget!
3. Quando estiver tudo alinhado, clique em **`Destravado`** no topo — ele vira **`Travado`**, bloqueando arrastes acidentais durante o combate.
4. **Exporte seu perfil completo:** abra o menu **`Perfis → Exportar perfil atual...`** e salve o arquivo `.json`.
   - Esse arquivo já inclui **todas as posições X/Y na tela (`widgetPositions`)**, grupos, macros, cooldowns e caminhos portáteis de `assets/`.
   - Para enviar a um amigo (ou restaurar em outro PC), basta a pessoa abrir **`Perfis → Importar perfil...`** e escolher esse `.json`!

![Aba Posição e Grid do Grupo — Alinhamento em bloco e Layout](/screenshots/02-grupo-posicao-grid.png)

---

## Próximos Passos

Agora que você concluiu o tutorial prático, use o menu lateral à esquerda como manual de consulta sempre que quiser aprofundar algum recurso específico:

- [Mapa Interativo da Interface](/guia/interface)
- [Grupos, Drag-and-Drop e Hotkeys](/widgets/grupos-e-organizacao)
- [Aparência, Formas, Cores e Fotos](/widgets/aparencia-e-formas)
- [Atualizações Seguras e Instalador](/sistema/atualizacoes-e-instalador)
