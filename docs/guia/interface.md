# Conhecendo a Interface

A janela principal do **JoystickPxg** segue um layout **split-view inspirado no WeakAuras**, pensado para gerenciar dezenas de widgets e grupos sem abrir várias janelas extras.

<InterfaceTour />

### Tela Real do JoystickPxg v1.1.0

![Janela Principal do JoystickPxg v1.1.0](/screenshots/01-grupo-geral.png)

## Visão Geral das 4 Áreas da Tela

```text
┌─────────────────────────────────────────────────────────────────────────┐
│ Menu:  [ Widgets ]   [ Perfis ]   [ Atualizações ]                      │
├─────────────────────────────────────────────────────────────────────────┤
│ Linha 1: [● ATIVO — Global | Ctrl+Alt+P] [Pausar] [Grid] [Destravado]   │
│          [Monitor HID] [Ocultar Bandeja]                                │
│ Linha 2: Perfil [default ▾] [+][Excluir] Janela alvo [____][OK]         │
│          Envio [Event ▾] DZ [35] Transp. Tela [━━━●━━] 88%              │
├───────────────────────────┬─────────────────────────────────────────────┤
│ BARRA LATERAL (Esquerda)  │ PAINEL INSPETOR (Direita)                   │
│ [ Buscar...            ]  │                                             │
│ [+ Grupo][+ Widget][+Ctrl]│  • Se um GRUPO estiver selecionado:         │
│                           │    Abas: [ Grupo | Posição & Grid ]         │
│ ▾ 📁 Teleporte            │                                             │
│     ⚪ Cerulean           │  • Se um WIDGET estiver selecionado:        │
│     ⚪ Saffron            │    Abas: [ Exibição | Ação / Gatilho |      │
│ ▾ 📁 Combos [Hotkeys OFF] │            Macro / Passos |                 │
│     ⚪ Rotação Ataque     │            Temporizador & Fade | Geral ]    │
│ ▾ 📁 Sem Grupo            │                                             │
│     ⚪ Poção              │                                             │
├───────────────────────────┴─────────────────────────────────────────────┤
│ Barra de status: dispositivos conectados, perfil ativo e avisos         │
└─────────────────────────────────────────────────────────────────────────┘
```

---

## 1. Barra de Menu Superior

- **`Widgets`:** acesso rápido para criar novos widgets, abrir/fechar **Pacotes de Widgets** em 1 clique, abrir todos os widgets, alinhar todos ao grid ou travar/destravar.
- **`Perfis`:** **Exportar perfil atual...** (com posições na tela e caminhos portáteis de `assets/`), **Importar perfil...** (para restaurar em outro PC ou compartilhar com outra pessoa), criar ou excluir perfis.
- **`Atualizações`:** verificar manualmente se há nova versão no GitHub, ativar/desativar a verificação automática ao iniciar e consultar a versão instalada.

---

## 2. Barra Superior de Controles Rápidos

### Linha 1 — Operação em Tempo Real

| Botão / Indicador | O que faz |
| :--- | :--- |
| **`● ATIVO / PAUSADO`** | Mostra o estado atual, se há filtro de janela alvo ativo e lembra o atalho global `Ctrl+Alt+P`. |
| **`Pausar` / `Retomar`** | Suspende ou reativa imediatamente todos os gatilhos de controle e teclado. |
| **`Grid: OFF / ON`** | Exibe a grade de alinhamento translúcida em tela inteira e ativa o encaixe magnético ao arrastar widgets. |
| **`Destravado` / `Travado`** | Quando **Travado**, desativa arraste e menus de clique direito nos widgets da tela para evitar acidentes durante o jogo. |
| **`Monitor HID`** | Abre o monitor ao vivo de controles conectados, botões pressionados e pacotes HID brutos. |
| **`Ocultar Bandeja`** | Esconde a janela principal na bandeja do sistema mantendo os widgets e atalhos ativos. |

### Linha 2 — Perfil e Ajustes Globais

| Controle | O que faz |
| :--- | :--- |
| **`Perfil` + `+` / `Excluir`** | Troca entre perfis salvos em `profiles/*.json`, cria novos perfis ou exclui o perfil atual. |
| **`Janela alvo` + `OK`** | Restringe o funcionamento dos atalhos a um jogo ou programa específico (ex.: `pxgme.exe`). Deixe em branco para funcionar em modo **Global**. |
| **`Envio`** | Escolhe entre **`Event (Jogos)`** (recomendado — maior compatibilidade com jogos) e **`Input (Rápido)`**. |
| **`DZ`** | Deadzone (zona morta) em `%` para analógicos do controle (padrão `35%`). |
| **`Transp. Tela`** | Ajusta a opacidade da janela principal entre `65%` e `100%` (padrão `88%`), útil para configurar enxergando o jogo atrás. |

---

## 3. Barra Lateral Esquerda (`SidebarTree`)

- **Busca em tempo real:** digite qualquer parte do nome do grupo, do widget ou da tecla configurada para filtrar a árvore instantaneamente.
- **Botões rápidos:**
  - **`+ Grupo`**: cria uma nova pasta para organizar widgets.
  - **`+ Widget`**: cria um widget livre (acionável por clique na tela e/ou tecla do teclado).
  - **`+ Controle`**: abre o assistente de detecção para vincular um botão físico do controle.
- **Interações rápidas na árvore:**
  - **Clique simples:** abre as opções daquele grupo ou widget no painel direito.
  - **Duplo clique:** alterna mostrar/ocultar na tela.
  - **Arrastar e soltar:** mova qualquer widget para dentro de um grupo, entre grupos ou para `Sem Grupo`.
  - **Clique direito:** menu de contexto com atalhos rápidos (exibir/ocultar, ativar/desativar hotkeys do grupo, trocar ícone, duplicar, excluir).

---

## 4. Painel Direito Contextual (`InspectorPanel`)

O painel direito muda automaticamente conforme o que você selecionou na árvore:

- **Grupo selecionado:** mostra as abas **`Grupo`** e **`Posição & Grid`**.
- **Widget selecionado:** mostra as abas **`Exibição`**, **`Ação / Gatilho`**, **`Macro / Passos`**, **`Temporizador & Fade`** e **`Geral`**.

Todas as alterações aplicadas no painel atualizam os widgets abertos na tela **em tempo real**.

![Aba Geral do Widget no Painel Inspetor](/screenshots/07-widget-geral.png)
