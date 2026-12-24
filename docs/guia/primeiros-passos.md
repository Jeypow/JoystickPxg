# Primeiros Passos

Este guia mostra como instalar e abrir o **JoystickPxg** pela primeira vez no Windows.

## Pré-requisitos

- **Sistema Operacional:** Windows 10 ou Windows 11.
- **AutoHotkey v2.0+:** obrigatório para executar o programa. Baixe gratuitamente no [site oficial do AutoHotkey](https://www.autohotkey.com/).

::: tip Sem dependências extras
O JoystickPxg é desenvolvido em AutoHotkey v2 puro usando APIs nativas do Windows (GDI+, Raw Input HID, XInput e WinMM). Você não precisa instalar runtimes pesados nem frameworks externos.
:::

## Formas de Instalação

Você pode usar o JoystickPxg de duas formas:

### Opção 1 — Instalador do Windows (Recomendado)

1. Acesse a aba **[Download](/download)** e baixe o instalador `JoystickPxg-Setup-v1.1.1.exe`.
2. Execute o instalador — ele instala automaticamente em `%LOCALAPPDATA%\JoystickPxg` **sem precisar de senha de administrador**.
3. Nas futuras versões, rodar o novo instalador atualiza apenas o motor do programa e **mantém seus perfis, imagens e configurações intactos**.

### Opção 2 — Versão Portátil (ZIP / GitHub)

1. Baixe o pacote portátil (`JoystickPxg-v1.1.1-portable.zip`) na aba **[Download](/download)** e extraia em um local de fácil acesso (ex.: `Documentos\JoystickPxg`).
2. Dê duplo clique em `JoystickPxg.ahk` para abrir o aplicativo.

## Executando com Jogos em Modo Administrador

Muitos jogos online rodam com privilégios elevados (Administrador). Quando isso acontece, o Windows impede que programas comuns enviem teclas para o jogo por segurança.

::: warning Se o jogo ignorar as teclas ou macros
Feche o JoystickPxg, clique com o botão direito em `JoystickPxg.ahk` (ou no atalho do programa) e escolha **Executar como administrador**.
:::

## Seu Primeiro Fluxo em 5 Passos

1. **Abra o JoystickPxg** — a janela principal abre com a barra lateral esquerda (grupos/widgets) e o painel de edição à direita.
2. **Defina a Janela Alvo (opcional)** — no topo, em **Janela alvo**, digite o executável do jogo (ex.: `pxgme.exe`) para que seus atalhos só funcionem dentro do jogo.
3. **Crie seu primeiro grupo ou widget:**
   - Clique em **`+ Grupo`** para criar uma pasta (ex.: *Skills*, *Teleporte*).
   - Clique em **`+ Widget`** para criar um botão de tela/teclado (não exige controle).
   - Ou clique em **`+ Controle`** para detectar um botão do seu controle USB/Bluetooth.
4. **Personalize no painel direito** — escolha tecla/macro, forma geométrica, foto, tamanho, transparência e temporizador.
5. **Alinhe e Trave** — ligue **`Grid`** para alinhar na tela com precisão e clique em **`Travado`** quando for jogar para impedir arrastes acidentais.

## Atalho Global de Pausa e Bandeja

| Ação | Como usar |
| :--- | :--- |
| **Pausar / Retomar tudo** | Pressione `Ctrl + Alt + P` em qualquer janela, ou clique em **`Pausar`** no topo. |
| **Minimizar para a bandeja** | Clique em **`Ocultar Bandeja`**; o ícone continua ao lado do relógio do Windows. |
| **Reabrir pela bandeja** | Clique no ícone do JoystickPxg na bandeja do sistema ou use o menu de clique direito. |
| **Verificar atualizações** | Menu superior **`Atualizações → Verificar atualizações agora...`** (ou pela bandeja). |
