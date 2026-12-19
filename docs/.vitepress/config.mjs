import { defineConfig } from 'vitepress'

export default defineConfig({
  base: '/JoystickPxg/',
  lang: 'pt-BR',
  title: 'JoystickPxg',
  description: 'Tutorial completo e guia de referência do JoystickPxg — Widgets HUD, Macros, Grupos e Controle',
  cleanUrls: true,
  srcExclude: ['superpowers/**'],

  themeConfig: {
    siteTitle: 'JoystickPxg Docs',

    nav: [
      { text: 'Início', link: '/' },
      { text: 'Primeiros Passos', link: '/guia/primeiros-passos' },
      { text: 'Widgets & Visual', link: '/widgets/grupos-e-organizacao' },
      { text: 'Ações & Macros', link: '/acoes/tipos-de-acao' },
      { text: 'Sistema & Updates', link: '/sistema/atualizacoes-e-instalador' }
    ],

    sidebar: [
      {
        text: 'Começando',
        items: [
          { text: 'Primeiros Passos', link: '/guia/primeiros-passos' },
          { text: 'Conhecendo a Interface', link: '/guia/interface' }
        ]
      },
      {
        text: 'Widgets, Grupos e HUD',
        items: [
          { text: 'Grupos, Drag-and-Drop e Hotkeys', link: '/widgets/grupos-e-organizacao' },
          { text: 'Aparência, Formas, Cores e Fotos', link: '/widgets/aparencia-e-formas' },
          { text: 'Temporizador (Cooldown) e Fade', link: '/widgets/cooldown-e-fade' },
          { text: 'Grid Magnético, Trava e Layouts', link: '/widgets/grid-trava-e-layouts' }
        ]
      },
      {
        text: 'Ações, Macros e Entradas',
        items: [
          { text: 'Tipos de Ação (Tecla, Combo, Mouse)', link: '/acoes/tipos-de-acao' },
          { text: 'Macros, Rotações e Trocas (Overrides)', link: '/acoes/macros-e-rotacoes' },
          { text: 'Controle, Teclado e Sincronização', link: '/acoes/controle-e-teclado' }
        ]
      },
      {
        text: 'Sistema e Manutenção',
        items: [
          { text: 'Perfis e Janela Alvo', link: '/sistema/perfis-e-janela-alvo' },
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
            buttonText: 'Buscar no tutorial',
            buttonAriaLabel: 'Buscar no tutorial'
          },
          modal: {
            noResultsText: 'Nenhum resultado encontrado para',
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
      prev: 'Página anterior',
      next: 'Próxima página'
    },

    darkModeSwitchLabel: 'Tema',
    lightModeSwitchTitle: 'Mudar para modo claro',
    darkModeSwitchTitle: 'Mudar para modo escuro',
    sidebarMenuLabel: 'Menu',
    returnToTopLabel: 'Voltar ao topo',

    socialLinks: [
      { icon: 'github', link: 'https://github.com/Jeypow/JoystickPxg' }
    ],

    footer: {
      message: 'Documentação oficial do JoystickPxg (AutoHotkey v2).',
      copyright: 'Licença MIT — Jeypow'
    }
  }
})
