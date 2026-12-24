import { defineConfig } from 'vitepress'

export default defineConfig({
  base: '/JoystickPxg/',
  lang: 'pt-BR',
  title: 'JoystickPxg',
  description: 'Cookbook e Tutorial Interativo do JoystickPxg — Widgets HUD, Macros, Grupos, Cooldown e Controle',
  cleanUrls: true,
  srcExclude: ['superpowers/**'],

  head: [
    ['link', { rel: 'icon', type: 'image/svg+xml', href: '/JoystickPxg/logo.svg' }],
    ['link', { rel: 'alternate icon', href: '/JoystickPxg/favicon.ico' }]
  ],

  themeConfig: {
    logo: '/logo.svg',
    siteTitle: 'JoystickPxg Cookbook',

    nav: [
      { text: 'Início', link: '/' },
      { text: 'Download', link: '/download' },
      { text: 'Tutorial Prático', link: '/tutorial/' },
      { text: 'Interface', link: '/guia/interface' },
      { text: 'Widgets & HUD', link: '/widgets/grupos-e-organizacao' },
      { text: 'Macros & Controle', link: '/acoes/macros-e-rotacoes' },
      {
        text: 'v1.1.1',
        items: [
          { text: 'Download v1.1.1', link: '/download' },
          { text: 'Perfis & Exportação', link: '/sistema/perfis-e-janela-alvo' },
          { text: 'Atualizações & Instalador', link: '/sistema/atualizacoes-e-instalador' },
          { text: 'FAQ / Solução de Problemas', link: '/sistema/solucao-de-problemas' },
          { text: 'Repositório no GitHub', link: 'https://github.com/Jeypow/JoystickPxg' }
        ]
      }
    ],

    sidebar: [
      {
        text: 'Comece Aqui',
        collapsed: false,
        items: [
          { text: 'Download (v1.1.1)', link: '/download' },
          { text: 'Tutorial Prático (5 Lições)', link: '/tutorial/' },
          { text: 'Instalação e Primeiros Passos', link: '/guia/primeiros-passos' },
          { text: 'Mapa Interativo da Interface', link: '/guia/interface' }
        ]
      },
      {
        text: 'Manual de Widgets & HUD',
        collapsed: false,
        items: [
          { text: 'Grupos, Drag-and-Drop e Hotkeys', link: '/widgets/grupos-e-organizacao' },
          { text: 'Aparência, Formas, Cores e Fotos', link: '/widgets/aparencia-e-formas' },
          { text: 'Temporizador (Cooldown) e Fade', link: '/widgets/cooldown-e-fade' },
          { text: 'Grid Magnético, Trava e Layouts', link: '/widgets/grid-trava-e-layouts' }
        ]
      },
      {
        text: 'Manual de Ações & Entradas',
        collapsed: false,
        items: [
          { text: 'Tipos de Ação (Tecla, Combo, Mouse)', link: '/acoes/tipos-de-acao' },
          { text: 'Macros, Rotações e Overrides', link: '/acoes/macros-e-rotacoes' },
          { text: 'Controle, Teclado e Sincronização', link: '/acoes/controle-e-teclado' }
        ]
      },
      {
        text: 'Sistema & Distribuição',
        collapsed: false,
        items: [
          { text: 'Perfis, Posições e Exportar/Importar', link: '/sistema/perfis-e-janela-alvo' },
          { text: 'Atualizações Seguras e Instalador', link: '/sistema/atualizacoes-e-instalador' },
          { text: 'Solução de Problemas (FAQ)', link: '/sistema/solucao-de-problemas' }
        ]
      }
    ],

    search: {
      provider: 'local',
      options: {
        translations: {
          button: {
            buttonText: 'Buscar no Cookbook',
            buttonAriaLabel: 'Buscar no Cookbook'
          },
          modal: {
            noResultsText: 'Nenhum tópico encontrado para',
            resetButtonTitle: 'Limpar busca',
            footer: {
              selectText: 'abrir',
              navigateText: 'navegar',
              closeText: 'fechar'
            }
          }
        }
      }
    },

    outline: {
      level: [2, 3],
      label: 'Nesta página'
    },

    docFooter: {
      prev: 'Lição anterior',
      next: 'Próxima lição'
    },

    darkModeSwitchLabel: 'Tema',
    lightModeSwitchTitle: 'Mudar para modo claro',
    darkModeSwitchTitle: 'Mudar para modo escuro',
    sidebarMenuLabel: 'Sumário',
    returnToTopLabel: 'Voltar ao topo',

    socialLinks: [
      { icon: 'github', link: 'https://github.com/Jeypow/JoystickPxg' }
    ],

    footer: {
      message: 'JoystickPxg Cookbook v1.1.1 — Guia oficial e tutorial interativo.',
      copyright: 'Licença MIT — Jeypow'
    }
  }
})
