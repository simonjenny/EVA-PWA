<script setup>
import { formatDistance } from '../composables/useCountdown.js'
import DepartureRow from './DepartureRow.vue'
import SkeletonRows from './SkeletonRows.vue'
import ErrorBox from './ErrorBox.vue'

defineProps({
  stop: { type: Object, required: true },
  distanceKm: { type: Number, default: null },
  expanded: { type: Boolean, default: false },
  departures: { type: Array, default: () => [] },
  loading: { type: Boolean, default: false },
  error: { type: String, default: null },
  fetchedAt: { type: Number, default: null },
  onToggle: { type: Function, required: true }
})
</script>

<template>
  <div class="mb-4">
    <!-- Header Card -->
    <button
      type="button"
      :aria-expanded="expanded"
      @click="onToggle()"
      class="w-full text-left bg-ios-blue/10 dark:bg-ios-blue/20 border-2 border-ios-blue rounded-2xl px-4 py-3 flex items-center gap-3 cursor-pointer active:opacity-60 transition-all"
    >
      <svg
        width="18"
        height="18"
        viewBox="0 0 24 24"
        fill="none"
        aria-hidden="true"
        class="text-ios-blue flex-shrink-0 transition-transform duration-200"
        :class="{ 'rotate-90': expanded }"
      >
        <path d="M9 18l6-6-6-6" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"/>
      </svg>

      <svg
        width="20"
        height="20"
        viewBox="0 0 24 24"
        fill="currentColor"
        aria-hidden="true"
        class="text-ios-blue flex-shrink-0"
      >
        <path d="M12 2C8.13 2 5 5.13 5 9c0 5.25 7 13 7 13s7-7.75 7-13c0-3.87-3.13-7-7-7zm0 9.5c-1.38 0-2.5-1.12-2.5-2.5s1.12-2.5 2.5-2.5 2.5 1.12 2.5 2.5-1.12 2.5-2.5 2.5z"/>
      </svg>

      <span class="flex-1 min-w-0">
        <span class="block text-[11px] font-semibold text-ios-blue uppercase tracking-wide">In deiner Nähe</span>
        <span class="block font-bold text-ios-dark dark:text-white text-base leading-tight truncate">{{ stop.name }}</span>
      </span>

      <span v-if="formatDistance(distanceKm)"
        class="text-xs font-semibold text-ios-blue bg-ios-blue/10 dark:bg-ios-blue/20 px-2.5 py-1 rounded-full flex-shrink-0">
        {{ formatDistance(distanceKm) }}
      </span>
    </button>

    <!-- Expandierter Bereich -->
    <div v-if="expanded" class="mt-3 px-1">
      <SkeletonRows v-if="loading && departures.length === 0" :count="5" />

      <ErrorBox v-else-if="error">{{ error }}</ErrorBox>

      <div v-else-if="departures.length === 0" class="text-sm text-ios-secondary bg-gray-50 dark:bg-ios-dark-elevated px-3 py-2 rounded-xl">
        Keine Abfahrten gefunden
      </div>

      <div v-else class="flex flex-col gap-1.5">
        <DepartureRow
          v-for="dep in departures"
          :key="dep.servingLine?.symbol + dep.servingLine?.direction + dep.dateTime?.minute"
          :dep="dep"
          :fetched-at="fetchedAt"
          bordered
        />
      </div>
    </div>
  </div>
</template>
