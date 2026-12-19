# Solução de Problemas (FAQ)

Respostas rápidas para as dúvidas e situações mais comuns no uso do **JoystickPxg**.

---

## O jogo não reconhece as teclas ou macros enviadas

1. **Execute como Administrador:** muitos jogos rodam com privilégios elevados. Feche o JoystickPxg, clique com o botão direito em `JoystickPxg.ahk` e escolha **Executar como administrador**.
2. **Confira o modo de envio:** na barra superior, mantenha **`Envio`** em **`Event (Jogos)`**.
3. **Verifique a Janela Alvo:** confirme se o campo **`Janela alvo`** está escrito corretamente (ex.: `pxgme.exe`) ou deixe em branco temporariamente para testar em modo Global.
4. **Veja se não está pausado:** olhe o selo no topo esquerdo (`● ATIVO`) ou aperte `Ctrl + Alt + P`.

---

## Consigo mover o grupo inteiro, mas quero mover só 1 widget

Quando a opção **`Arrastar grupo inteiro junto`** está ligada no grupo, arrastar qualquer item move todos juntos. Para mover **apenas 1 widget**:

- Segure a tecla **`Alt` enquanto arrasta** o widget desejado; ou
- Clique com o botão direito no widget na tela e desmarque **`Mover grupo inteiro junto (Alt inverte)`**.

---

## Meus atalhos de teclado não funcionam em um grupo

Verifique na barra lateral esquerda se aparece **`[Hotkeys OFF]`** ao lado do nome do grupo:
- Clique com o botão direito no grupo → **`Ativar hotkeys do grupo`** (ou marque **`Ativar hotkeys do grupo`** na aba `Grupo` do painel direito).
- Lembre-se de que **visibilidade na tela** e **hotkeys do grupo** funcionam de forma independente!

---

## A tecla do Gatilho do Teclado bloqueou minha digitação fora do jogo

Configure o campo **`Janela alvo`** no topo (ex.: `pxgme.exe`) e clique em **`OK`**:
- Com a Janela Alvo preenchida, o gatilho bloqueador (`$`) só atua dentro do jogo.
- Fora do jogo (navegador, chat, bloco de notas), a tecla funciona normalmente.
- Você também pode pausar tudo a qualquer momento com `Ctrl + Alt + P`.

---

## O botão PS do DualShock 3 abre a Game Bar do Windows

1. Abra as **Configurações do Windows** (`Win + I`).
2. Vá em **Jogos → Game Bar**.
3. Desative a opção **"Abrir a Game Bar usando este botão em um controle"**.

---

## Os atrasos (`ms`) da minha macro parecem rápidos demais ou lentos demais

- Na aba **`Macro / Passos`**, clique em **`Trocar Todos ms...`** para ajustar o atraso de todos os passos da macro de uma só vez.
- Verifique se o modo da macro está correto: **`Sequência 1 vez`** executa todos os passos seguidos com atraso; **`Uma ação por clique (Ciclo)`** executa apenas 1 passo por clique.

---

## Como atualizar sem perder minhas configurações e imagens?

Use o menu **`Atualizações → Verificar atualizações agora...`** dentro do próprio programa (ou o instalador oficial `JoystickPxg-Setup-vX.Y.Z.exe`). Ambos atualizam apenas o código do programa e **nunca sobrescrevem** `profiles/`, `assets/` ou `settings.json`.
