# Perfis e Janela Alvo

O JoystickPxg salva suas configurações em arquivos JSON legíveis dentro da pasta `profiles/` (um arquivo por perfil) e suas preferências locais em `settings.json`.

## Gerenciando Perfis (`profiles/*.json`)

Você pode criar quantos perfis quiser — por exemplo, um perfil por jogo ou por personagem:

- **Trocar de perfil:** selecione no menu suspenso **`Perfil`** no topo da janela. Os widgets visíveis do perfil anterior são fechados e os do novo perfil são reabertos automaticamente.
- **Criar novo perfil:** clique no botão **`+`** ao lado do seletor e dê um nome (ex.: `pxg_hunt`, `pvp`).
- **Excluir perfil:** clique em **`Excluir`** (o perfil `default` é sempre recriado se não existir nenhum outro).

### O que Fica Salvo em Cada Perfil

- Todos os **widgets e mapeamentos** (ações, macros, atrasos, cores, textos, caminhos de fotos, formas, tamanhos, transparências, cooldowns e modos de fade).
- As **posições exatas na tela (`widgetPositions`)** de cada widget — assim, mesmo copiando apenas o arquivo `.json` do perfil para outra instalação, cada botão abre no lugar certo sem empilhar num canto da tela.
- Todos os **Grupos** (`widgetGroups`), incluindo ordem, ícones, escala, visibilidade, `hotkeysEnabled` e `dragTogether`.
- **Pacotes de Widgets** (`widgetPacks`) e **Layouts Salvos**.
- A **Janela Alvo** específica daquele perfil.

### O que Fica Salvo em `settings.json`

- Último perfil aberto (`lastProfile`).
- Modo de envio (`Event` ou `Input`), deadzone (`deadzonePercent`) e transparência da janela principal (`mainWindowOpacity`).
- Estado de trava (`rotationLocked`), tamanho do grid (`gridSize`) e preferência de verificar atualizações ao iniciar (`checkUpdatesOnStartup`).

---

## Exportar e Importar Perfil Completo (Compartilhar com Outra Pessoa)

Pelo menu superior **`Perfis`**, você pode transferir um perfil inteiro para outro PC, outra instalação ou enviar para um amigo:

### Exportar Perfil (`Perfis → Exportar perfil atual...`)

1. O JoystickPxg grava automaticamente a posição atual na tela de todos os widgets abertos.
2. Gera um arquivo `.json` completo contendo **widgets, grupos, macros, cooldowns, layouts e todas as posições na tela (`widgetPositions`)**.
3. Imagens e ícones salvos dentro da pasta `assets/` são convertidos para caminhos relativos portáteis (`assets\buttons\...`), funcionando mesmo que a outra pessoa instale em outra pasta do Windows.

### Importar Perfil (`Perfis → Importar perfil...`)

1. Escolha o arquivo `.json` exportado.
2. Digite o nome desejado para salvar o perfil (ou confirme substituir um perfil existente).
3. O JoystickPxg importa todas as configurações, resolve os caminhos de `assets/` para a sua pasta local, ativa o perfil e **reabre os widgets visíveis exatamente nas mesmas posições na tela**.

::: tip Migração automática de versões anteriores
Se você já tinha widgets posicionados em versões antigas (onde as posições ficavam apenas em `settings.json`), ao abrir o perfil o JoystickPxg migra essas coordenadas automaticamente para dentro de `profiles/<perfil>.json`.
:::

---

## Filtro de Janela Alvo (`Janela alvo`)

O campo **`Janela alvo`** no topo da tela evita que suas macros e gatilhos de teclado atrapalhem enquanto você conversa no Discord ou usa o navegador:

- **Vazio (Global):** os atalhos e widgets ficam visíveis e funcionam em qualquer janela do Windows.
- **Preenchido (ex.: `pxgme.exe` ou parte do título da janela):** os atalhos do controle, os gatilhos bloqueadores de teclado e a sincronização só atuam quando aquela janela estiver ativa.
- **Ocultar widgets fora da janela alvo (`Só no alvo ✓`):** ativado por padrão! Quando você dá `Alt+Tab` para outro aplicativo (navegador, Discord, área de trabalho), todos os widgets flutuantes, botões de pasta da Roda OPie e o Grid somem automaticamente da tela — e reaparecem instantaneamente ao voltar para o jogo (ou ao focar a janela do JoystickPxg para editar). Você pode alternar esse comportamento no botão **`Só no alvo ✓`** ao lado da Janela alvo ou em **`Widgets → Exibir só na janela alvo`**.

::: tip Lembre-se de clicar em `OK`
Após digitar o nome do executável ou título em **Janela alvo**, clique em **`OK`** (ou saia do campo). O indicador colorido no topo mudará de `Global` para o nome da janela configurada.
:::

---

## Modo de Envio (`Event` vs `Input`) e Deadzone (`DZ`)

- **`Event (Jogos)` *(Recomendado)*:** respeita a duração real de pressionamento de tecla (`keyPressDuration`), garantindo que jogos que ignoram teclas instantâneas reconheçam perfeitamente seus comandos e macros.
- **`Input (Rápido)`:** envio instantâneo de baixa latência, útil para aplicativos de desktop que não exigem tempo mínimo de tecla pressionada.
- **`DZ` (Deadzone):** define a porcentagem mínima de movimento nos analógicos do controle antes de acionar (padrão `35%`, evitando disparos acidentais por *stick drift*).
