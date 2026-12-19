<script setup>
import { ref } from 'vue'

const zones = [
  {
    id: 'menubar',
    label: '1. Barra de Menu',
    short: 'Widgets • Perfis • Atualizações',
    title: 'Barra de Menu Superior (Widgets, Perfis e Atualizações)',
    desc: 'Acesso rápido às operações globais do JoystickPxg sem poluir a tela de edição.',
    bullets: [
      'Widgets: abrir/fechar todos os widgets, alternar Pacotes de Widgets, Layouts salvos e alinhar tudo ao Grid.',
      'Perfis: Exportar perfil atual (com posições na tela e imagens relativas) ou Importar perfil recebido de outra pessoa.',
      'Atualizações: verificar manualmente novas versões no GitHub e ligar/desligar a checagem automática ao iniciar.'
    ]
  },
  {
    id: 'topbar',
    label: '2. Controles Rápidos',
    short: 'ATIVO • Pausar • Grid • Travado • Monitor HID',
    title: 'Barra de Operação em Tempo Real',
    desc: 'Controles usados durante o jogo para pausar, alinhar e travar o HUD em 1 clique.',
    bullets: [
      'Indicador ATIVO / PAUSADO: mostra se o modo é Global ou restrito a uma Janela Alvo e lembra o atalho Ctrl+Alt+P.',
      'Grid: liga a grade translúcida de 20px/100px em tela inteira com encaixe magnético automático.',
      'Destravado / Travado: quando Travado, impede arrastar ou abrir menus por acidente durante o combate.',
      'Monitor HID: abre o painel ao vivo de dispositivos conectados e leitura hexadecimal de botões.'
    ]
  },
  {
    id: 'quickbar',
    label: '3. Perfis & Janela Alvo',
    short: 'Perfil • Janela Alvo • Envio • DZ • Transparência',
    title: 'Configurações do Perfil e Janela Alvo',
    desc: 'Define qual perfil está ativo, em qual jogo as hotkeys funcionam e a transparência da janela.',
    bullets: [
      'Perfil: alterna entre perfis em profiles/*.json reabrindo automaticamente os widgets visíveis nas posições salvas.',
      'Janela alvo: digite ex. pxgme.exe e clique em OK para que gatilhos bloqueadores de teclado não atrapalhem fora do jogo.',
      'Envio: Event (Jogos) garante compatibilidade com a maioria dos jogos; Input (Rápido) é instantâneo.',
      'Transp. Tela (65%–100%): permite enxergar o jogo atrás enquanto ajusta o HUD.'
    ]
  },
  {
    id: 'sidebar',
    label: '4. Barra Lateral (Grupos)',
    short: 'Busca • + Grupo • + Widget • + Controle • Drag & Drop',
    title: 'Árvore Estilo WeakAuras (SidebarTree)',
    desc: 'Organize todos os seus widgets em pastas expansíveis com arrastar e soltar real.',
    bullets: [
      'Arraste qualquer widget para dentro de um grupo, entre grupos ou para Sem Grupo.',
      'Duplo clique alterna mostrar/ocultar na tela; clique direito abre ações rápidas (incluindo Hotkeys OFF e Trocar Ícone).',
      'Busca ao vivo filtra por nome do grupo, nome do widget ou tecla configurada.'
    ]
  },
  {
    id: 'inspector',
    label: '5. Painel Direito (Inspetor)',
    short: 'Abas contextuais de Grupo ou Widget',
    title: 'Editor Contextual em Tempo Real (InspectorPanel)',
    desc: 'Muda automaticamente conforme você seleciona um Grupo ou um Widget na árvore esquerda.',
    bullets: [
      'Modo Grupo: Exibir/Só Este Grupo, Ativar Hotkeys independentes, Arrastar Grupo Junto (Alt inverte), Escala 40%–200% e Grid.',
      'Modo Widget: 5 abas — Exibição (forma, W×H, opacidade, foto), Ação / Gatilho (controle + teclado), Macro / Passos (Trocar Todos ms + Overrides), Temporizador & Fade e Geral.'
    ]
  }
]

const selectedId = ref('sidebar')
const current = () => zones.find(z => z.id === selectedId.value) || zones[0]
</script>

<template>
  <div class="itour-wrap">
    <div class="itour-head">
      <span class="itour-tag">MAPA INTERATIVO DA INTERFACE</span>
      <p>Clique em qualquer área da janela abaixo para explorar o que cada botão faz:</p>
    </div>

    <div class="itour-window">
      <button
        :class="['itour-zone itour-menubar', { active: selectedId === 'menubar' }]"
        @click="selectedId = 'menubar'"
      >
        <span><strong>Widgets</strong></span>
        <span><strong>Perfis</strong></span>
        <span><strong>Atualizações</strong></span>
        <span class="itour-hint">① Menu</span>
      </button>

      <button
        :class="['itour-zone itour-topbar', { active: selectedId === 'topbar' }]"
        @click="selectedId = 'topbar'"
      >
        <span class="pill-green">● ATIVO — pxgme.exe | Ctrl+Alt+P</span>
        <span class="pill">Pausar</span>
        <span class="pill">Grid: ON</span>
        <span class="pill">Travado</span>
        <span class="pill">Monitor HID</span>
        <span class="itour-hint">② Controles</span>
      </button>

      <button
        :class="['itour-zone itour-quickbar', { active: selectedId === 'quickbar' }]"
        @click="selectedId = 'quickbar'"
      >
        <span>Perfil: [default ▾] [+]</span>
        <span>Janela alvo: [pxgme.exe] [OK]</span>
        <span>Envio: [Event ▾]</span>
        <span>Transp.: 88%</span>
        <span class="itour-hint">③ Perfil</span>
      </button>

      <div class="itour-body">
        <button
          :class="['itour-zone itour-sidebar', { active: selectedId === 'sidebar' }]"
          @click="selectedId = 'sidebar'"
        >
          <div class="fake-search">🔍 Buscar grupo ou widget...</div>
          <div class="fake-btns">[+ Grupo] [+ Widget] [+ Ctrl]</div>
          <div class="fake-tree">
            <div>▾ 📁 Combate</div>
            <div class="indent">⚪ Rotação Skills (L1)</div>
            <div class="indent">⚪ Poção Rápida (G)</div>
            <div>▾ 📁 Teleporte <span class="tag-off">[Hotkeys OFF]</span></div>
            <div class="indent">⚪ Cerulean</div>
          </div>
          <span class="itour-hint">④ Barra Lateral</span>
        </button>

        <button
          :class="['itour-zone itour-inspector', { active: selectedId === 'inspector' }]"
          @click="selectedId = 'inspector'"
        >
          <div class="fake-tabs">
            <span class="tab-on">Exibição</span>
            <span>Ação / Gatilho</span>
            <span>Macro / Passos</span>
            <span>Temporizador &amp; Fade</span>
            <span>Geral</span>
          </div>
          <div class="fake-fields">
            <div><strong>Forma:</strong> Hexágono &nbsp;|&nbsp; <strong>Tamanho:</strong> 64 × 64 px</div>
            <div><strong>Opacidade:</strong> 70% &nbsp;|&nbsp; <strong>Foto:</strong> assets\buttons\skills\fogo.png</div>
            <div><strong>Gatilho Teclado:</strong> Ctrl+Shift+G &nbsp;|&nbsp; <strong>Cooldown:</strong> 3 min (Fade carregando)</div>
          </div>
          <span class="itour-hint">⑤ Inspetor</span>
        </button>
      </div>
    </div>

    <div class="itour-detail">
      <h4>{{ current().title }}</h4>
      <p class="itour-desc">{{ current().desc }}</p>
      <ul>
        <li v-for="(b, i) in current().bullets" :key="i">{{ b }}</li>
      </ul>
    </div>
  </div>
</template>

<style scoped>
.itour-wrap {
  margin: 1.5rem 0;
  border: 1px solid var(--vp-c-divider);
  border-radius: 16px;
  overflow: hidden;
  background: var(--vp-c-bg-soft);
}

.itour-head {
  padding: 14px 20px 10px;
  background: var(--vp-c-bg);
  border-bottom: 1px solid var(--vp-c-divider);
}

.itour-head p {
  margin: 6px 0 0;
  font-size: 0.88rem;
  color: var(--vp-c-text-2);
}

.itour-tag {
  display: inline-block;
  font-size: 0.7rem;
  font-weight: 800;
  letter-spacing: 0.06em;
  padding: 2px 8px;
  border-radius: 999px;
  background: rgba(14, 165, 233, 0.14);
  color: #0284c7;
}

.dark .itour-tag {
  color: #38bdf8;
}

.itour-window {
  margin: 16px;
  border: 1px solid #cbd5e1;
  border-radius: 12px;
  overflow: hidden;
  background: #ffffff;
  color: #1e293b;
  box-shadow: 0 10px 25px rgba(15, 23, 42, 0.08);
}

.itour-zone {
  position: relative;
  width: 100%;
  text-align: left;
  border: 2px solid transparent;
  background: #ffffff;
  color: #1e293b;
  cursor: pointer;
  transition: background 0.15s ease, border-color 0.15s ease;
  font-size: 0.78rem;
}

.itour-zone:hover {
  background: #f0fdf4;
}

.itour-zone.active {
  background: #ecfdf5;
  border-color: #16a34a;
  z-index: 2;
}

.itour-hint {
  margin-left: auto;
  font-size: 0.68rem;
  font-weight: 800;
  padding: 2px 7px;
  border-radius: 999px;
  background: #e2e8f0;
  color: #334155;
}

.itour-zone.active .itour-hint {
  background: #16a34a;
  color: #fff;
}

.itour-menubar {
  display: flex;
  align-items: center;
  gap: 16px;
  padding: 8px 12px;
  background: #f8fafc;
  border-bottom: 1px solid #e2e8f0;
}

.itour-topbar {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 8px;
  padding: 8px 12px;
  border-bottom: 1px solid #e2e8f0;
}

.pill-green {
  padding: 3px 9px;
  border-radius: 6px;
  background: #f1f5f9;
  color: #16a34a;
  font-weight: 800;
  border: 1px solid #cbd5e1;
}

.pill {
  padding: 3px 8px;
  border-radius: 6px;
  background: #f1f5f9;
  border: 1px solid #cbd5e1;
  font-weight: 600;
}

.itour-quickbar {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 12px;
  padding: 8px 12px;
  background: #f8fafc;
  border-bottom: 1px solid #e2e8f0;
  color: #475569;
}

.itour-body {
  display: grid;
  grid-template-columns: 230px 1fr;
}

@media (max-width: 720px) {
  .itour-body {
    grid-template-columns: 1fr;
  }
}

.itour-sidebar {
  padding: 12px;
  border-right: 1px solid #e2e8f0;
  display: flex;
  flex-direction: column;
  gap: 8px;
}

.fake-search {
  padding: 5px 8px;
  border-radius: 6px;
  background: #f1f5f9;
  border: 1px solid #cbd5e1;
  color: #64748b;
}

.fake-btns {
  font-weight: 700;
  font-size: 0.72rem;
  color: #16a34a;
}

.fake-tree {
  display: flex;
  flex-direction: column;
  gap: 4px;
  line-height: 1.5;
}

.indent {
  padding-left: 14px;
  color: #475569;
}

.tag-off {
  color: #b45309;
  font-weight: 700;
  font-size: 0.68rem;
}

.itour-inspector {
  padding: 12px;
  display: flex;
  flex-direction: column;
  gap: 10px;
}

.fake-tabs {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
  border-bottom: 1px solid #e2e8f0;
  padding-bottom: 8px;
}

.fake-tabs span {
  padding: 3px 8px;
  border-radius: 6px;
  background: #f1f5f9;
  color: #475569;
  font-weight: 600;
}

.fake-tabs span.tab-on {
  background: #16a34a;
  color: #fff;
}

.fake-fields {
  display: flex;
  flex-direction: column;
  gap: 8px;
  color: #334155;
  line-height: 1.6;
}

.itour-detail {
  padding: 16px 20px 18px;
  background: var(--vp-c-bg);
  border-top: 1px solid var(--vp-c-divider);
}

.itour-detail h4 {
  margin: 0 0 6px;
  font-size: 1rem;
  font-weight: 700;
  color: var(--vp-c-brand-1);
}

.itour-desc {
  margin: 0 0 10px;
  font-size: 0.9rem;
  color: var(--vp-c-text-2);
}

.itour-detail ul {
  margin: 0;
  padding-left: 1.2rem;
  font-size: 0.88rem;
}

.itour-detail li {
  margin-bottom: 5px;
}
</style>
