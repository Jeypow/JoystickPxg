# Aparência, Formas, Cores e Fotos

Cada widget no JoystickPxg é renderizado com **transparência real por pixel** (`UpdateLayeredWindow` + GDI+ PARGB): o fundo da janela é 100% invisível e *click-through*, sem caixa escura, sem barra de título e sem borda indesejada.

## Tipos de Widget na Tela

1. **Widget de Ação Única (1 símbolo):** criado a partir de *Tecla Simples*, *Combinação de Teclas* ou *Mouse*. Exibe 1 ícone clicável na tela.
2. **Widget de Sequência Cíclica (N símbolos):** criado a partir de *Macro / Sequência → Uma ação por clique (Ciclo / Rotação)*. Exibe automaticamente **1 símbolo por ação** (2, 3, 6, 10+ símbolos). O passo ativo cresce `+5px` e assume a cor/foto de destaque.

---

## Aba `Exibição` — Propriedades do Widget

<div class="shot-showcase">
  <figure class="shot-card">
    <img src="/screenshots/03-widget-exibicao.png" alt="Aba Exibição — Modo Escuro" />
    <figcaption>Aba Exibição — Modo Escuro</figcaption>
  </figure>
  <figure class="shot-card">
    <img src="/screenshots/03-widget-exibicao-claro.png" alt="Aba Exibição — Modo Claro" />
    <figcaption>Aba Exibição — Modo Claro</figcaption>
  </figure>
</div>

Ao selecionar um widget na barra lateral e abrir a aba **`Exibição`**:

| Controle | Descrição |
| :--- | :--- |
| **Exibir como Widget na tela** | Ativa/desativa o widget flutuante no HUD. |
| **Forma Geométrica** | Escolhe entre 6 formas: **Círculo**, **Quadrado**, **Quadrado Arredondado**, **Triângulo**, **Losango** e **Hexágono**. |
| **Largura (`W`) e Altura (`H`)** | Ajustáveis de `22px` até `240px` de forma independente. Marque **`Manter proporção (W = H)`** para manter formas perfeitamente simétricas. |
| **Transparência / Opacidade** | De `10%` a `100%` (padrão `50%`), permitindo deixar o HUD discreto sobre o jogo. |
| **Orientação** *(macros cíclicas)* | Exibe os símbolos em linha **Horizontal** ou coluna **Vertical**. |
| **Estilo (Cor / Texto / Foto)** | Abre o editor visual detalhado do símbolo (ou de cada passo individualmente nas macros cíclicas). |

::: tip Forma individual por passo
Em widgets de rotação (vários símbolos), você pode definir uma forma padrão no widget inteiro e ainda escolher uma **forma geométrica diferente** para um símbolo específico dentro de `Estilo do Passo`.
:::

---

## Cores e Textos Personalizados

![Editor de Estilo do Widget — Paleta Rápida, Cores, Foto, Cooldown e Forma](/screenshots/08-estilo-do-widget.png)

No editor de estilo (**`Estilo do Widget`** ou **`Estilo do Passo`**):

- **Texto no Símbolo:** substitua o rótulo automático da tecla (ex.: `Ctrl+1`) por um texto curto (ex.: `Fogo`, `Cura`, `TP`). Se o widget tiver uma **foto** e o texto ficar vazio, o texto automático é ocultado para deixar a imagem limpa; se você digitar um texto personalizado, ele aparece por cima da foto.
- **Cor Inativa, Cor Ativa e Cor do Texto:** use a paleta rápida ou clique no seletor nativo de cores do Windows (`#RRGGBB`). Se a cor do texto ficar no automático, o JoystickPxg calcula a luminância da cor de fundo e escolhe texto claro ou escuro automaticamente para manter boa leitura.

---

## Fotos nos Botões e Estrutura da Pasta `assets/`

O JoystickPxg já traz uma pasta `assets/` organizada para você guardar suas imagens sem bagunçar o projeto — e **ela é preservada automaticamente** em todas as atualizações:

```text
assets/
├── buttons/
│   ├── skills/      # Imagens de skills, ataques e combos
│   ├── items/       # Poções, buffs e itens rápidos
│   ├── teleports/   # Cidades, teleportes e utilidades
│   └── custom/      # Outras imagens gerais para botões
└── icons/
    ├── groups/      # Ícones dos grupos na barra lateral
    └── widgets/     # Ícones dos widgets na barra lateral
```

### Formatos e Modos de Recorte

- **Formatos aceitos:** `PNG` (recomendado, com fundo transparente), `JPG/JPEG`, `BMP`, `GIF` e `TIFF`.
- **Modo `Cover` (Preencher):** amplia proporcionalmente para preencher toda a forma geométrica sem sobras (ideal para ícones quadrados/fotos).
- **Modo `Contain` (Caber inteiro):** exibe a imagem inteira dentro dos limites da forma sem cortar bordas (ideal para PNGs transparentes com silhueta).

::: info Arquivos nunca ficam travados no disco
Todas as fotos são carregadas para um cache em memória RAM — você pode editar ou substituir uma imagem em `assets/` a qualquer momento sem o Windows reclamar que o arquivo está em uso.
:::

### Resultado Real sobre o Jogo

![Widgets reais com transparência, destaque ativo verde e fotos de poções sobre o jogo](/screenshots/13-hud-widgets-ao-vivo.png)
