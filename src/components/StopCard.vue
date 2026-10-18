<script setup>
import { computed } from 'vue'
import { formatDistance } from '../composables/useCountdown.js'
import DepartureRow from './DepartureRow.vue'
import SkeletonRows from './SkeletonRows.vue'

const props = defineProps({
  stop: { type: Object, required: true },
  departures: { type: Array, default: () => [] },
  fetchedAt: { type: Number, default: null },
  loading: { type: Boolean, default: false },
  error: { type: String, default: null },
  distanceKm: { type: Number, default: null },
  expanded: { type: Boolean, default: false },
  allDepartures: { type: Array, default: () => [] },
  allDeparturesLoading: { type: Boolean, default: false },
  allDeparturesFetchedAt: { type: Number, default: null },
  onToggle: { type: Function, default: () => {} }
})

function lineName(dep) {
  return dep.servingLine?.number || dep.servingLine?.symbol || '?'
}

function direction(dep) {
  return dep.servingLine?.direction || ''
}

// Zwei Richtungen gelten als gleich, wenn ihr erster Namensteil übereinstimmt
// (z. B. "Weil am Rhein Bahnhof" ≈ "Weil am Rhein Zentrum")
function isSameDirection(dir1, dir2) {
  if (!dir1 || !dir2) return dir1 === dir2
  if (dir1 === dir2) return true
  const seg = s => s.split(',')[0].trim().split(' ')[0].toLowerCase()
  const s1 = seg(dir1), s2 = seg(dir2)
  return s1.length > 3 && s1 === s2
}

// Pro Linie max. 2 Abfahrten, ähnliche Richtungen in einer Zeile zusammenfassen
const groupedDepartures = computed(() => {
  const lineGroups = new Map()
  for (const dep of props.departures) {
    const line = lineName(dep)
    if (!lineGroups.has(line)) lineGroups.set(line, [])
    lineGroups.get(line).push(dep)
  }

  const result = []
  for (const deps of lineGroups.values()) {
    const next2 = deps.slice(0, 2)
    const subGroups = []
    for (const dep of next2) {
      const existing = subGroups.find(g => isSameDirection(direction(g.dep), direction(dep)))
      if (existing) existing.times.push(dep)
      else subGroups.push({ dep, times: [dep] })
    }
    result.push(...subGroups)
  }
  return result
})
</script>

<template>
  <div class="bg-white dark:bg-ios-dark-card rounded-2xl shadow-card">

    <!-- Header (klickbar) -->
    <h2>
      <button
        type="button"
        :aria-expanded="expanded"
        @click="onToggle()"
        class="w-full min-h-[44px] px-4 pt-4 pb-3 flex items-center gap-3 text-left cursor-pointer active:opacity-60 transition-opacity rounded-2xl"
      >
        <svg
          width="16"
          height="16"
          viewBox="0 0 24 24"
          fill="none"
          aria-hidden="true"
          class="text-ios-secondary flex-shrink-0 transition-transform duration-200"
          :class="{ 'rotate-90': expanded }"
        >
          <path d="M9 18l6-6-6-6" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>
        </svg>
        <span class="font-bold text-ios-dark dark:text-white text-base leading-tight flex-1 min-w-0 truncate">{{ stop.stopName }}</span>
        <span v-if="formatDistance(distanceKm)"
          class="text-[11px] font-medium text-ios-secondary flex-shrink-0">
          {{ formatDistance(distanceKm) }}
        </span>
      </button>
    </h2>

    <!-- Fehler -->
    <div v-if="error && !expanded" class="px-4 pb-4 text-sm text-red-600 dark:text-red-400" role="alert">{{ error }}</div>

    <!-- Skeleton -->
    <SkeletonRows v-else-if="loading && departures.length === 0 && !expanded" class="px-3 pb-3" :count="2" />

    <!-- Keine Abfahrten -->
    <div v-else-if="departures.length === 0 && !expanded" class="px-4 pb-4 text-sm text-ios-secondary">
      Keine passenden Abfahrten gefunden
    </div>

    <!-- Gruppierte Abfahrten (gefiltert) -->
    <div v-if="!expanded && departures.length > 0" class="px-3 pb-3 flex flex-col gap-1.5">
      <DepartureRow
        v-for="(group, idx) in groupedDepartures"
        :key="idx"
        :dep="group.dep"
        :times="group.times"
        :fetched-at="fetchedAt"
      />
    </div>

    <!-- Expandierter Bereich (alle Abfahrten) -->
    <div v-if="expanded" class="px-4 pb-4">
      <SkeletonRows v-if="allDeparturesLoading && allDepartures.length === 0" :count="5" />

      <div v-else-if="allDepartures.length === 0" class="text-sm text-ios-secondary">
        Keine Abfahrten gefunden
      </div>

      <div v-else class="flex flex-col gap-1.5">
        <DepartureRow
          v-for="dep in allDepartures"
          :key="dep.servingLine?.symbol + dep.servingLine?.direction + dep.dateTime?.minute"
          :dep="dep"
          :fetched-at="fetchedAt"
        />
      </div>
    </div>

  </div>
</template>
