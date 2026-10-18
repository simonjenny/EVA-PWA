<script setup>
defineProps({
  retryable: { type: Boolean, default: false },
  retryLabel: { type: String, default: 'Erneut versuchen' }
})
const emit = defineEmits(['retry'])
</script>

<template>
  <div
    role="alert"
    class="flex items-center gap-3 text-sm text-red-600 dark:text-red-400 bg-red-50 dark:bg-red-950/30 border border-red-200 dark:border-red-900/50 px-3 py-2.5 rounded-xl"
  >
    <span class="flex-1 min-w-0"><slot /></span>
    <button
      v-if="retryable"
      type="button"
      class="shrink-0 min-h-[44px] px-2 font-semibold underline active:opacity-60"
      @click="emit('retry')"
    >
      {{ retryLabel }}
    </button>
  </div>
</template>
