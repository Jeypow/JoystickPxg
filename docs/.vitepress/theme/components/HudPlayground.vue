<script setup>
import { ref, computed, onBeforeUnmount } from 'vue'

const props = defineProps({
  initialShape: { type: String, default: 'circle' },
  initialFadeMode: { type: String, default: 'always' },
  compact: { type: Boolean, default: false }
})

const shapes = [
  { id: 'circle', label: 'Círculo' },
  { id: 'square', label: 'Quadrado' },
  { id: 'rounded', label: 'Arredondado' },
  { id: 'triangle', label: 'Triângulo' },
  { id: 'diamond', label: 'Losango' },
  { id: 'hexagon', label: 'Hexágono' }
]

const fadeModes = [
  { id: 'always', label: '1. Sempre visível (contagem)' },
  { id: 'only_when_ready', label: '2. Só quando pronto' },
  { id: 'fade_in_during_cd', label: '3. Fade carregando' }
]

const selectedShape = ref(props.initialShape)
const fadeMode = ref(props.initialFadeMode)
const baseOpacity = ref(75)
const showGrid = ref(true)
const locked = ref(false)
const activeIdx = ref(0)
const lastEvent = ref('Clique em um widget ou aperte "Simular Botão do Controle" para testar a rotação.')

const slots = ref([
  { id: 1, title: 'FOGO', key: 'Ctrl+1', color: '#ef4444', cdTotal: 6, cdLeft: 0, overrideX: 'Combo Fogo (F1+F2)' },
  { id: 2, title: 'GELO', key: 'Ctrl+2', color: '#0ea5e9', cdTotal: 8, cdLeft: 0, overrideX: 'Combo Gelo (F3+F4)' },
  { id: 3, title: 'RAIO', key: 'Ctrl+3', color: '#eab308', cdTotal: 10, cdLeft: 0, overrideX: 'Rajada Elétrica (F5)' },
  { id: 4, title: 'CURA', key: 'Ctrl+4', color: '#a855f7', cdTotal: 5, cdLeft: 0, overrideX: 'Poção + Escudo (F6)' }
])

let tickTimer = null

function ensureTimer() {
  if (tickTimer) return
  tickTimer = setInterval(() => {
    let anyActive = false
    for (const s of slots.value) {
      if (s.cdLeft > 0) {
        s.cdLeft = Math.max(0, +(s.cdLeft - 0.1).toFixed(1))
        if (s.cdLeft > 0) anyActive = true
      }
    }
    if (!anyActive) {
      clearInterval(tickTimer)
      tickTimer = null
    }
  }, 100)
}

onBeforeUnmount(() => {
  if (tickTimer) clearInterval(tickTimer)
})

const currentOverride = computed(() => {
  return slots.value[activeIdx.value]?.overrideX || 'Ação padrão (F1)'
})

function triggerSlot(idx, source = 'Clique no Widget') {
  const s = slots.value[idx]
  if (s.cdLeft > 0) {
    lastEvent.value = `⏳ "${s.title}" ainda está em cooldown (${Math.ceil(s.cdLeft)}s) — clique bloqueado.`
    return
  }
  activeIdx.value = idx
  s.cdLeft = s.cdTotal
  ensureTimer()
  lastEvent.value = `✅ [${source}] Enviou ${s.key} (${s.title}) → +5px ativo, CD ${s.cdTotal}s iniciado, Botão X trocado para "${s.overrideX}".`
}

function triggerCycleNext() {
  const n = slots.value.length
  for (let offset = 1; offset <= n; offset++) {
    const candidate = (activeIdx.value + offset) % n
    if (slots.value[candidate].cdLeft <= 0) {
      triggerSlot(candidate, 'Botão do Controle / Ciclo')
      return
    }
  }
  lastEvent.value = '⏳ Todos os passos estão em cooldown — aguardando o primeiro ficar pronto.'
}

function resetCooldowns() {
  for (const s of slots.value) s.cdLeft = 0
  if (tickTimer) {
    clearInterval(tickTimer)
    tickTimer = null
  }
  lastEvent.value = '↺ Todos os cooldowns foram zerados — todos os widgets estão prontos!'
}

function computedOpacity(slot) {
  const base = baseOpacity.value / 100
  if (slot.cdLeft <= 0) return base
  if (fadeMode.value === 'only_when_ready') return 0.04
  if (fadeMode.value === 'fade_in_during_cd') {
    const progress = 1 - slot.cdLeft / slot.cdTotal
    return Math.max(0.08, +(base * progress).toFixed(2))
  }
  return base
}

function shapeClass(idx) {
  return [
    'hud-shape',
    `shape-${selectedShape.value}`,
    { 'is-active': activeIdx.value === idx, 'is-cd': slots.value[idx].cdLeft > 0 }
  ]
}
</script>

<template>
  <div class="jpxg-playground">
    <div class="pg-header">
      <div class="pg-title-wrap">
        <span class="pg-badge">SIMULADOR INTERATIVO</span>
        <h4>Experimente o HUD do JoystickPxg ao vivo</h4>
      </div>
      <div class="pg-actions">
        <button class="pg-btn pg-btn-primary" @click="triggerCycleNext">
          🎮 Próximo Passo (Ciclo)
        </button>
        <button class="pg-btn pg-btn-ghost" @click="resetCooldowns">
          ↺ Zerar CD
        </button>
      </div>
    </div>

    <div class="pg-controls">
      <div class="pg-group">
        <label>Forma Geométrica:</label>
        <div class="pg-pills">
          <button
            v-for="sh in shapes"
            :key="sh.id"
            :class="['pg-pill', { active: selectedShape === sh.id }]"
            @click="selectedShape = sh.id"
          >
            {{ sh.label }}
          </button>
        </div>
      </div>

      <div class="pg-row-split">
        <div class="pg-group">
          <label>Modo de Temporizador &amp; Fade:</label>
          <select v-model="fadeMode" class="pg-select">
            <option v-for="m in fadeModes" :key="m.id" :value="m.id">
              {{ m.label }}
            </option>
          </select>
        </div>

        <div class="pg-group">
          <label>Opacidade do Widget: <strong>{{ baseOpacity }}%</strong></label>
          <input v-model.number="baseOpacity" type="range" min="20" max="100" class="pg-slider" />
        </div>

        <div class="pg-group pg-toggles">
          <button :class="['pg-toggle', { on: showGrid }]" @click="showGrid = !showGrid">
            Grid: {{ showGrid ? 'ON' : 'OFF' }}
          </button>
          <button :class="['pg-toggle', { on: locked }]" @click="locked = !locked">
            {{ locked ? '🔒 Travado' : '🔓 Destravado' }}
          </button>
        </div>
      </div>
    </div>

    <div :class="['pg-canvas', { 'has-grid': showGrid }]">
      <div class="pg-canvas-topbar">
        <span class="pg-status-dot"></span>
        <span>Janela Alvo: <strong>pxgme.exe</strong></span>
        <span class="pg-sep">|</span>
        <span>Modo: <strong>{{ locked ? 'Travado (somente clique)' : 'Edição / Arrastável' }}</strong></span>
      </div>

      <div class="pg-widgets-row">
        <div
          v-for="(slot, idx) in slots"
          :key="slot.id"
          class="pg-slot-wrap"
        >
          <button
            :class="shapeClass(idx)"
            :style="{
              opacity: computedOpacity(slot),
              '--slot-color': slot.color
            }"
            @click="triggerSlot(idx, 'Clique no HUD')"
            :title="`Clique para acionar ${slot.title} (${slot.key})`"
          >
            <span class="hud-label">{{ slot.title }}</span>
            <span class="hud-key">{{ slot.key }}</span>
            <span v-if="slot.cdLeft > 0 && fadeMode !== 'only_when_ready'" class="hud-cd">
              {{ Math.ceil(slot.cdLeft) }}s
            </span>
          </button>
          <span v-if="activeIdx === idx" class="pg-active-tag">ATIVO +5px</span>
          <span v-else-if="slot.cdLeft > 0 && fadeMode === 'only_when_ready'" class="pg-hidden-tag">
            oculto ({{ Math.ceil(slot.cdLeft) }}s)
          </span>
        </div>
      </div>

      <div class="pg-override-bar">
        <span class="pg-override-icon">⚡</span>
        <span><strong>Troca Dinâmica (Step Override):</strong> enquanto <strong>{{ slots[activeIdx].title }}</strong> estiver ativo, o <strong>Botão X</strong> executa <code>{{ currentOverride }}</code></span>
      </div>
    </div>

    <div class="pg-log">{{ lastEvent }}</div>
  </div>
</template>

<style scoped>
.jpxg-playground {
  margin: 1.5rem 0;
  border: 1px solid var(--vp-c-divider);
  border-radius: 16px;
  overflow: hidden;
  background: var(--vp-c-bg-soft);
  box-shadow: 0 10px 30px rgba(15, 23, 42, 0.08);
}

.pg-header {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: center;
  gap: 12px;
  padding: 16px 20px;
  border-bottom: 1px solid var(--vp-c-divider);
  background: var(--vp-c-bg);
}

.pg-title-wrap h4 {
  margin: 4px 0 0;
  font-size: 1.05rem;
  font-weight: 700;
}

.pg-badge {
  display: inline-block;
  font-size: 0.7rem;
  font-weight: 800;
  letter-spacing: 0.06em;
  padding: 2px 8px;
  border-radius: 999px;
  background: rgba(22, 163, 74, 0.14);
  color: #16a34a;
}

.dark .pg-badge {
  color: #4ade80;
}

.pg-actions {
  display: flex;
  gap: 8px;
  flex-wrap: wrap;
}

.pg-btn {
  border: none;
  border-radius: 10px;
  padding: 8px 14px;
  font-size: 0.86rem;
  font-weight: 700;
  cursor: pointer;
  transition: transform 0.15s ease, opacity 0.15s ease;
}

.pg-btn:active {
  transform: scale(0.97);
}

.pg-btn-primary {
  background: #16a34a;
  color: #fff;
}

.pg-btn-primary:hover {
  background: #15803d;
}

.pg-btn-ghost {
  background: var(--vp-c-bg-soft);
  color: var(--vp-c-text-1);
  border: 1px solid var(--vp-c-divider);
}

.pg-controls {
  padding: 14px 20px;
  display: flex;
  flex-direction: column;
  gap: 12px;
  border-bottom: 1px solid var(--vp-c-divider);
}

.pg-group label {
  display: block;
  font-size: 0.78rem;
  font-weight: 600;
  color: var(--vp-c-text-2);
  margin-bottom: 6px;
}

.pg-pills {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
}

.pg-pill {
  padding: 5px 11px;
  border-radius: 999px;
  font-size: 0.8rem;
  font-weight: 600;
  border: 1px solid var(--vp-c-divider);
  background: var(--vp-c-bg);
  color: var(--vp-c-text-2);
  cursor: pointer;
}

.pg-pill.active {
  background: #16a34a;
  color: #fff;
  border-color: #16a34a;
}

.pg-row-split {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(180px, 1fr));
  gap: 14px;
  align-items: end;
}

.pg-select {
  width: 100%;
  padding: 6px 10px;
  border-radius: 8px;
  border: 1px solid var(--vp-c-divider);
  background: var(--vp-c-bg);
  color: var(--vp-c-text-1);
  font-size: 0.84rem;
}

.pg-slider {
  width: 100%;
  accent-color: #16a34a;
}

.pg-toggles {
  display: flex;
  gap: 8px;
}

.pg-toggle {
  flex: 1;
  padding: 6px 10px;
  border-radius: 8px;
  border: 1px solid var(--vp-c-divider);
  background: var(--vp-c-bg);
  color: var(--vp-c-text-2);
  font-size: 0.8rem;
  font-weight: 700;
  cursor: pointer;
}

.pg-toggle.on {
  border-color: #16a34a;
  color: #16a34a;
  background: rgba(22, 163, 74, 0.1);
}

.pg-canvas {
  position: relative;
  padding: 20px;
  background: radial-gradient(circle at top right, #1e293b 0%, #0b1220 75%);
  color: #f8fafc;
}

.pg-canvas.has-grid {
  background-image:
    linear-gradient(to right, rgba(56, 189, 248, 0.1) 1px, transparent 1px),
    linear-gradient(to bottom, rgba(56, 189, 248, 0.1) 1px, transparent 1px),
    radial-gradient(circle at top right, #1e293b 0%, #0b1220 75%);
  background-size: 24px 24px, 24px 24px, 100% 100%;
}

.pg-canvas-topbar {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 8px;
  font-size: 0.78rem;
  color: #cbd5e1;
  margin-bottom: 18px;
}

.pg-status-dot {
  width: 8px;
  height: 8px;
  border-radius: 50%;
  background: #22c55e;
  box-shadow: 0 0 8px #22c55e;
}

.pg-sep {
  opacity: 0.4;
}

.pg-widgets-row {
  display: flex;
  justify-content: center;
  align-items: center;
  flex-wrap: wrap;
  gap: 22px;
  min-height: 118px;
  padding: 8px 0;
}

.pg-slot-wrap {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 8px;
  min-width: 86px;
}

.hud-shape {
  position: relative;
  width: 74px;
  height: 74px;
  border: 2px solid rgba(255, 255, 255, 0.45);
  background: var(--slot-color);
  color: #fff;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  cursor: pointer;
  transition: transform 0.18s ease, opacity 0.18s ease, box-shadow 0.18s ease;
  box-shadow: 0 6px 18px rgba(0, 0, 0, 0.35);
}

.hud-shape.is-active {
  transform: scale(1.12);
  border-color: #86efac;
  box-shadow: 0 0 0 4px rgba(34, 197, 94, 0.38), 0 10px 24px rgba(0, 0, 0, 0.45);
}

.hud-shape.is-cd::after {
  content: '';
  position: absolute;
  inset: 0;
  background: rgba(2, 6, 23, 0.56);
  pointer-events: none;
}

.shape-circle {
  border-radius: 50%;
}

.shape-square {
  border-radius: 2px;
}

.shape-rounded {
  border-radius: 16px;
}

.shape-triangle {
  clip-path: polygon(50% 4%, 96% 94%, 4% 94%);
  border: none;
  padding-top: 18px;
}

.shape-diamond {
  clip-path: polygon(50% 0%, 100% 50%, 50% 100%, 0% 50%);
  border: none;
}

.shape-hexagon {
  clip-path: polygon(50% 2%, 95% 26%, 95% 74%, 50% 98%, 5% 74%, 5% 26%);
  border: none;
}

.hud-label {
  position: relative;
  z-index: 2;
  font-size: 0.78rem;
  font-weight: 800;
  text-shadow: 0 1px 4px rgba(0, 0, 0, 0.8);
}

.hud-key {
  position: relative;
  z-index: 2;
  font-size: 0.68rem;
  opacity: 0.9;
  font-family: monospace;
}

.hud-cd {
  position: absolute;
  z-index: 3;
  inset: 0;
  display: flex;
  align-items: center;
  justify-content: center;
  font-size: 1.05rem;
  font-weight: 900;
  color: #fde68a;
  text-shadow: 0 2px 6px rgba(0, 0, 0, 0.95);
}

.pg-active-tag {
  font-size: 0.68rem;
  font-weight: 800;
  padding: 2px 8px;
  border-radius: 999px;
  background: #22c55e;
  color: #052e16;
}

.pg-hidden-tag {
  font-size: 0.68rem;
  color: #94a3b8;
}

.pg-override-bar {
  margin-top: 16px;
  padding: 10px 14px;
  border-radius: 10px;
  background: rgba(15, 23, 42, 0.78);
  border: 1px solid rgba(245, 158, 11, 0.45);
  font-size: 0.82rem;
  display: flex;
  align-items: center;
  gap: 8px;
  color: #fef3c7;
}

.pg-override-bar code {
  background: rgba(245, 158, 11, 0.2);
  color: #fde68a;
  padding: 2px 6px;
  border-radius: 6px;
  font-weight: 700;
}

.pg-log {
  padding: 10px 20px;
  font-size: 0.82rem;
  color: var(--vp-c-text-2);
  background: var(--vp-c-bg);
}
</style>
