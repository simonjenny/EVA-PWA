<script setup>
import { useRoute } from 'vue-router'

const route = useRoute()

// Icons: statische, vertrauenswürdige SVG-Pfade (kein Nutzerinhalt)
const items = [
  {
    to: '/',
    label: 'Abfahrten',
    icon: `<rect x="2" y="3" width="20" height="18" rx="2.5" stroke="currentColor" stroke-width="1.6"/>
      <rect x="2" y="3" width="20" height="5.5" rx="2.5" stroke="currentColor" stroke-width="1.6"/>
      <rect x="4.5" y="10" width="4" height="3" rx="0.75" fill="currentColor" opacity="0.85"/>
      <rect x="10" y="10.75" width="7.5" height="1.5" rx="0.75" fill="currentColor" opacity="0.5"/>
      <rect x="4.5" y="15" width="4" height="3" rx="0.75" fill="currentColor" opacity="0.85"/>
      <rect x="10" y="15.75" width="5.5" height="1.5" rx="0.75" fill="currentColor" opacity="0.5"/>`
  },
  {
    to: '/assistant',
    label: 'ÖV-Assistent',
    icon: `<path d="M20 3H4C2.9 3 2 3.9 2 5v11c0 1.1.9 2 2 2h4l3 3 3-3h6c1.1 0 2-.9 2-2V5c0-1.1-.9-2-2-2z" stroke="currentColor" stroke-width="1.6" stroke-linejoin="round"/>
      <circle cx="8" cy="11" r="1.1" fill="currentColor"/>
      <circle cx="12" cy="11" r="1.1" fill="currentColor"/>
      <circle cx="16" cy="11" r="1.1" fill="currentColor"/>`
  },
  {
    to: '/trip',
    label: 'Reiseplaner',
    icon: `<circle cx="2.5" cy="18.5" r="1.75" stroke="currentColor" stroke-width="1.5"/>
      <path d="M4 18C5 14 2 10 6 8C10 6 10 11 14 9" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-dasharray="2.5 2"/>
      <rect x="13.5" y="4" width="8.5" height="7" rx="1.5" stroke="currentColor" stroke-width="1.5"/>
      <path d="M13.5 7.5h8.5" stroke="currentColor" stroke-width="1.5"/>
      <circle cx="15.5" cy="12" r="1.1" fill="currentColor"/>
      <circle cx="20" cy="12" r="1.1" fill="currentColor"/>
      <path d="M15.5 4V3M20 4V3" stroke="currentColor" stroke-width="1.3" stroke-linecap="round"/>`
  },
  {
    to: '/settings',
    label: 'Einstellungen',
    icon: `<path d="M4 6h16M4 12h16M4 18h16" stroke="currentColor" stroke-width="1.75" stroke-linecap="round"/>
      <circle cx="9" cy="6" r="2.25" stroke="currentColor" stroke-width="1.75"/>
      <circle cx="16" cy="12" r="2.25" stroke="currentColor" stroke-width="1.75"/>
      <circle cx="8" cy="18" r="2.25" stroke="currentColor" stroke-width="1.75"/>`
  }
]

// Unterseiten (z. B. /trip/detail) markieren ihren Haupt-Tab
function isActive(to) {
  return route.path === to || (to !== '/' && route.path.startsWith(to + '/'))
}
</script>

<template>
  <nav
    aria-label="Hauptnavigation"
    class="fixed bottom-0 inset-x-0 z-[100] pt-2 pb-safe bg-white dark:bg-ios-dark-card border-t border-ios-separator dark:border-ios-dark-separator"
  >
    <div class="flex">
      <router-link
        v-for="item in items"
        :key="item.to"
        :to="item.to"
        :aria-current="isActive(item.to) ? 'page' : undefined"
        class="flex flex-col items-center justify-center flex-1 min-h-[48px] gap-0.5 transition-colors"
        :class="isActive(item.to) ? 'text-ios-blue' : 'text-ios-secondary'"
      >
        <svg width="24" height="24" viewBox="0 0 24 24" fill="none" aria-hidden="true" v-html="item.icon"></svg>
        <span class="text-[12px] font-medium">{{ item.label }}</span>
      </router-link>
    </div>
  </nav>
</template>
