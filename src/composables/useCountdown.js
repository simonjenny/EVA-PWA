import { ref, onMounted, onUnmounted } from 'vue'
import { getCountdownMinutes } from '../services/efa.js'

// Gemeinsamer Ticker: ein Intervall für alle Abfahrtszeilen
const tick = ref(Date.now())
let users = 0
let timer = null

export function formatDistance(km) {
  if (km === null || km === undefined) return null
  if (km < 1) return `${Math.round(km * 1000)} m`
  return `${km.toFixed(1)} km`
}

/** @param {() => number|null} getFetchedAt */
export function useCountdown(getFetchedAt) {
  onMounted(() => {
    if (users++ === 0) timer = setInterval(() => { tick.value = Date.now() }, 15000)
  })
  onUnmounted(() => {
    if (--users === 0) clearInterval(timer)
  })

  function countdown(dep) {
    void tick.value
    return getCountdownMinutes(dep, getFetchedAt())
  }

  function formatCountdown(dep) {
    const min = countdown(dep)
    if (min === null) return '—'
    if (min <= 0) return 'Jetzt'
    if (min === 1) return '1 min'
    return `${min} min`
  }

  function pillClass(dep, secondary = false) {
    const muted = 'bg-gray-100 dark:bg-ios-dark-elevated text-ios-secondary'
    if (secondary) return muted
    const min = countdown(dep)
    if (min === null) return muted
    if (min <= 1) return 'bg-red-50 dark:bg-red-950/40 text-red-600 dark:text-red-400'
    if (min <= 4) return 'bg-orange-50 dark:bg-orange-950/40 text-orange-700 dark:text-orange-400'
    return 'bg-blue-50 dark:bg-blue-950/40 text-ios-blue'
  }

  return { formatCountdown, pillClass }
}
