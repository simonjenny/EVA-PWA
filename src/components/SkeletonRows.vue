<script setup>
defineProps({ count: { type: Number, default: 2 } })
</script>

<template>
  <div class="flex flex-col gap-2" role="status" aria-label="Lädt …">
    <div
      v-for="i in count"
      :key="i"
      class="flex items-center px-2 py-2.5 gap-3 animate-pulse rounded-xl bg-gray-50 dark:bg-ios-dark-elevated"
    >
      <div class="h-7 w-12 rounded-xl bg-gray-200 dark:bg-ios-dark-separator flex-shrink-0"></div>
      <div class="flex-1 h-4 rounded-lg bg-gray-200 dark:bg-ios-dark-separator" :style="{ maxWidth: i % 2 === 0 ? '55%' : '40%' }"></div>
      <div class="h-7 w-14 rounded-full bg-gray-200 dark:bg-ios-dark-separator"></div>
    </div>
  </div>
</template>
