# Tipos de Ação (Tecla, Combinação e Mouse)

Cada widget ou botão mapeado pode executar um entre quatro tipos de ação configuráveis na aba **`Ação / Gatilho`** (ou na aba **`Macro / Passos`** para sequências).

## 1. Tecla Simples

![Aba Ação e Gatilho — Tecla Simples, Captura, Modo de Disparo e Intervalo Turbo](/screenshots/04b-widget-acao-tecla.png)

Envia uma única tecla do teclado (ex.: `F1`, `Space`, `1`, `E`, `Tab`). Possui **4 modos de disparo**:

| Modo | Como funciona | Melhor uso |
| :--- | :--- | :--- |
| **`Segurar`** (`hold`) | Mantém a tecla pressionada enquanto você segura o botão e solta ao soltar. | Movimentação (`W/A/S/D`), correr (`Shift`), habilidades canalizadas. |
| **`Toque`** (`tap`) | Envia um único toque rápido (`down` + `up`) mesmo se você segurar o botão. | Skills instantâneas, abrir inventário, poções. |
| **`Alternar`** (`toggle`) | 1º aperto segura a tecla continuamente; 2º aperto solta a tecla. | Correr automático, mira segurada, agachar. |
| **`Turbo`** (`turbo`) | Repete toques automaticamente no intervalo configurado em `ms` enquanto o botão estiver pressionado. | Coletar loot rápido, spam de habilidade básica. |

---

## 2. Combinação de Teclas (Combo)

Envia uma tecla acompanhada de modificadores: **`Ctrl`**, **`Shift`**, **`Alt`** e/ou **`Win`** (ex.: `Ctrl+1`, `Shift+F2`, `Alt+Q`).

- Também suporta os modos **`Segurar`**, **`Toque`**, **`Alternar`** e **`Turbo`**.
- **Integração com teclado físico:** quando um widget usa uma combinação como `Ctrl+1`, apertar `Ctrl+1` diretamente no seu teclado sincroniza o destaque visual e o cooldown do widget na tela automaticamente.

---

## 3. Ações de Mouse

Permite mapear comandos do mouse para um botão do controle, tecla do teclado ou widget:

- **Clique Esquerdo**, **Clique Direito** e **Clique do Meio** (nos modos *Segurar*, *Toque*, *Alternar* ou *Auto-Click / Turbo*).
- **Duplo Clique Esquerdo**.
- **Roda do Mouse (Scroll Cima / Scroll Baixo)**.

---

## 4. Macro / Sequência

Para encadear múltiplas teclas com atrasos personalizados em milissegundos, criar rotações de **1 ação por clique** ou **trocar dinamicamente outros botões**, veja o guia completo em **[Macros, Rotações e Overrides](/acoes/macros-e-rotacoes)**.
