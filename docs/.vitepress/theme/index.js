import DefaultTheme from 'vitepress/theme'
import HudPlayground from './components/HudPlayground.vue'
import InterfaceTour from './components/InterfaceTour.vue'
import './custom.css'

export default {
  extends: DefaultTheme,
  enhanceApp({ app }) {
    app.component('HudPlayground', HudPlayground)
    app.component('InterfaceTour', InterfaceTour)
  }
}
