<script setup>
import { computed } from 'vue'
import { getLineStyle } from '../utils/lineColors.js'
import { useCountdown } from '../composables/useCountdown.js'

const props = defineProps({
  dep: { type: Object, required: true },
  // Weitere Abfahrten derselben Linie/Richtung (erste = dep)
  times: { type: Array, default: null },
  fetchedAt: { type: Number, default: null },
  bordered: { type: Boolean, default: false }
})

const { formatCountdown, pillClass } = useCountdown(() => props.fetchedAt)

const lineName = computed(() => props.dep.servingLine?.number || props.dep.servingLine?.symbol || '?')
const direction = computed(() => props.dep.servingLine?.direction || '')
const pills = computed(() => (props.times ?? [props.dep]).slice(0, 2))
const lineStyle = computed(() => getLineStyle(props.dep.servingLine))
</script>

<template>
  <div
    class="flex items-center px-2 py-2.5 gap-3 rounded-xl"
    :class="bordered
      ? 'bg-white dark:bg-ios-dark-elevated border border-gray-100 dark:border-ios-dark-separator'
      : 'bg-gray-50 dark:bg-ios-dark-elevated'"
  >
    <span
      class="text-sm font-bold px-3 py-1.5 rounded-xl min-w-[3.25rem] text-center flex-shrink-0 leading-none"
      :style="{ backgroundColor: lineStyle.bg, color: lineStyle.text }"
    >
      {{ lineName }}
    </span>
    <span class="flex-1 text-[13px] text-ios-secondary dark:text-gray-400 truncate">{{ direction }}</span>
    <div class="flex items-center gap-1.5 flex-shrink-0">
      <span
        v-for="(d, i) in pills"
        :key="i"
        class="text-[13px] font-bold tabular-nums px-2.5 py-1 rounded-full leading-none"
        :class="pillClass(d, i > 0)"
      >
        {{ formatCountdown(d) }}
      </span>
    </div>
  </div>
</template>
