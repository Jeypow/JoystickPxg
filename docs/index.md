---
layout: home

hero:
  name: JoystickPxg
  text: Cookbook & Tutorial Interativo
  tagline: Aprenda passo a passo como montar seu HUD transparente estilo WeakAuras, criar rotações com cooldown, sincronizar controle + teclado e compartilhar perfis completos.
  actions:
    - theme: brand
      text: Download v1.2.0
      link: /download
    - theme: alt
      text: Começar Tutorial Prático
      link: /tutorial/
    - theme: alt
      text: Explorar a Interface
      link: /guia/interface

features:
  - title: Tutorial Passo a Passo (Cookbook)
    details: Em 5 lições práticas você sai do zero e monta um grupo completo com fotos, rotação de skills, troca dinâmica de botão e exportação pronta para amigos.
    link: /tutorial/
    linkText: Abrir Tutorial de 5 Lições
  - title: Grupos Estilo WeakAuras
    details: Organize dezenas de widgets em pastas com drag-and-drop, escala do grupo (40%–200%), Alt+arrastar individual e hotkeys independentes da tela.
    link: /widgets/grupos-e-organizacao
    linkText: Dominar Grupos
  - title: Cooldown Inteligente & 3 Modos de Fade
    details: Acompanhe recargas em segundos ou minutos com contagem regressiva, ocultação automática até zerar ou retorno gradual em fade.
    link: /widgets/cooldown-e-fade
    linkText: Configurar Cooldowns
  - title: Rotações & Trocas Dinâmicas (Overrides)
    details: Avance 1 ação por clique destacando o símbolo ativo (+5px) enquanto muda automaticamente a função de outros botões do controle.
    link: /acoes/macros-e-rotacoes
    linkText: Criar Rotações
  - title: Controle + Teclado + Clique Sem Foco
    details: DualShock 3 (HID/RAWBIT), XInput (botão PS), gatilhos bloqueadores de teclado e cliques no HUD que nunca roubam o foco do jogo.
    link: /acoes/controle-e-teclado
    linkText: Conectar Entradas
  - title: Perfis Portáteis & Auto-Update Seguro
    details: Exporte perfis inteiros com posições exatas na tela e atualize o programa em 1 clique sem perder profiles/, assets/ ou settings.json.
    link: /sistema/perfis-e-janela-alvo
    linkText: Exportar & Atualizar
---

<div class="cookbook-banner">
  <h3>O JoystickPxg v1.2.0 real em funcionamento (Modo Escuro &amp; Modo Claro)</h3>
  <p>Interface moderna em <strong>WebView2</strong> inspirada no PokeXGames com alternância de <strong>Tema Escuro e Tema Claro acessível</strong>, menu de contexto nas pastas/widgets e <strong>widgets reais transparentes flutuando sobre o jogo</strong>:</p>
</div>

<div class="shot-showcase">
  <figure class="shot-card">
    <img src="/screenshots/01-grupo-geral.png" alt="Janela principal do JoystickPxg v1.2.0 em Modo Escuro" />
    <figcaption>Modo Escuro (padrão) — Grupos à esquerda, propriedades em tempo real à direita</figcaption>
  </figure>
  <figure class="shot-card">
    <img src="/screenshots/01-grupo-geral-claro.png" alt="Janela principal do JoystickPxg v1.2.0 em Modo Claro acessível" />
    <figcaption>Modo Claro (acessibilidade) — Alto contraste em 1 clique salvo automaticamente</figcaption>
  </figure>
</div>

<div class="shot-showcase">
  <figure class="shot-card">
    <img src="/screenshots/05-widget-macro-passos.png" alt="Aba Macro e Passos do JoystickPxg v1.2.0" />
    <figcaption>Editor de Macro / Rotações com estilo por passo, cooldown e trocas de botão</figcaption>
  </figure>
  <figure class="shot-card">
    <img src="/screenshots/13-hud-widgets-ao-vivo.png" alt="Widgets reais transparentes do JoystickPxg rodando sobre o jogo" />
    <figcaption>HUD real sobre o jogo: rotação ativa (+5px) + ícones com foto</figcaption>
  </figure>
</div>

<div class="cookbook-banner">
  <h3>Teste antes de instalar — Simulador ao vivo do HUD</h3>
  <p>Clique nos botões abaixo para ver na prática como o <strong>JoystickPxg</strong> troca formas geométricas, destaca o passo ativo (<strong>+5px</strong>), aplica <strong>Step Overrides</strong> e anima os <strong>3 modos de Cooldown/Fade</strong>:</p>
</div>

<HudPlayground />

## Trilha Recomendada (Estilo Cookbook)

Siga a sequência abaixo para aprender a ferramenta completa de forma rápida e prática:

<div class="cookbook-grid">
  <a class="cookbook-card" href="/JoystickPxg/guia/primeiros-passos">
    <span class="cookbook-step">Etapa 1</span>
    <h3>Instalação &amp; Preparação</h3>
    <p>Instale o AutoHotkey v2, escolha entre Instalador ou ZIP portátil e configure a execução como Administrador.</p>
  </a>

  <a class="cookbook-card" href="/JoystickPxg/guia/interface">
    <span class="cookbook-step">Etapa 2</span>
    <h3>Mapa Interativo da Interface</h3>
    <p>Clique em cada área da janela do JoystickPxg para descobrir exatamente onde fica cada controle.</p>
  </a>

  <a class="cookbook-card" href="/JoystickPxg/tutorial/">
    <span class="cookbook-step">Etapa 3</span>
    <h3>Tutorial Prático (5 Lições)</h3>
    <p>Construa do zero seu primeiro grupo de combate com fotos, rotação cíclica, cooldown em fade e exportação.</p>
  </a>

  <a class="cookbook-card" href="/JoystickPxg/sistema/perfis-e-janela-alvo">
    <span class="cookbook-step">Etapa 4</span>
    <h3>Perfis, Posições &amp; Compartilhamento</h3>
    <p>Exporte um único arquivo JSON com posições salvas na tela e compartilhe seu setup pronto com outra pessoa.</p>
  </a>
</div>
