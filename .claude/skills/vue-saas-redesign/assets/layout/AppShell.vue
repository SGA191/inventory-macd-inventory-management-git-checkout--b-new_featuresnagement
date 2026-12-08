<script setup>
// The app frame: left sidebar + slim top bar + optional toolbar row + page content.
//
//   <AppShell :items="navItems" :brand="brand" :labels="shellLabels">
//     <template #topbar-actions> language switcher, profile menu, ... </template>
//     <template #toolbar> global filter bar (optional) </template>
//     <router-view />
//   </AppShell>
//
//  items:  [{ to, label, icon }]  label must already be translated (pass a computed so it follows the locale)
//  brand:  { name, subtitle }
//  labels: optional overrides for the accessibility strings below (translate them when the app has i18n)
import { computed, watch, onMounted, onBeforeUnmount } from 'vue'
import { useRoute } from 'vue-router'
import AppSidebar from './AppSidebar.vue'
import NavIcon from './NavIcon.vue'
import { useSidebar } from '../../composables/useSidebar'
import { useTheme } from '../../composables/useTheme'

const props = defineProps({
  items: { type: Array, required: true },
  brand: { type: Object, default: () => ({ name: '', subtitle: '' }) },
  labels: { type: Object, default: () => ({}) }
})

const DEFAULT_LABELS = {
  navigation: 'Main navigation',
  openMenu: 'Open menu',
  closeMenu: 'Close menu',
  collapse: 'Collapse sidebar',
  expand: 'Expand sidebar',
  switchToDark: 'Switch to dark theme',
  switchToLight: 'Switch to light theme'
}
const text = computed(() => ({ ...DEFAULT_LABELS, ...props.labels }))

const { collapsed, mobileOpen, openMobile, closeMobile } = useSidebar()
const { theme, toggleTheme } = useTheme()

// On small screens the drawer must close after navigating, and on Escape
const route = useRoute()
watch(() => route.fullPath, closeMobile)
const onKeydown = (event) => {
  if (event.key === 'Escape') closeMobile()
}
onMounted(() => window.addEventListener('keydown', onKeydown))
onBeforeUnmount(() => window.removeEventListener('keydown', onKeydown))
</script>

<template>
  <div class="shell" :class="{ 'is-collapsed': collapsed }">
    <AppSidebar :items="items" :brand="brand" :labels="text" />
    <div v-if="mobileOpen" class="scrim" aria-hidden="true" @click="closeMobile"></div>

    <div class="shell-main">
      <header class="topbar">
        <button
          class="icon-btn menu-btn"
          type="button"
          aria-controls="app-sidebar"
          :aria-expanded="mobileOpen"
          :aria-label="text.openMenu"
          @click="openMobile"
        >
          <NavIcon name="menu" />
        </button>
        <div class="topbar-start"><slot name="topbar-start" /></div>
        <div class="topbar-actions">
          <slot name="topbar-actions" />
          <button
            class="icon-btn"
            type="button"
            :aria-label="theme === 'dark' ? text.switchToLight : text.switchToDark"
            @click="toggleTheme"
          >
            <NavIcon :name="theme === 'dark' ? 'sun' : 'moon'" />
          </button>
        </div>
      </header>

      <div v-if="$slots.toolbar" class="toolbar"><slot name="toolbar" /></div>

      <main class="content"><slot /></main>
    </div>
  </div>
</template>

<!-- Global on purpose: the sidebar and the app's own components reuse .icon-btn -->
<style>
.icon-btn {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 36px;
  height: 36px;
  border: 1px solid transparent;
  border-radius: var(--radius-md);
  background: transparent;
  color: var(--text-2);
  cursor: pointer;
  transition: background var(--dur) var(--ease), color var(--dur) var(--ease);
}

.icon-btn:hover {
  background: var(--surface-2);
  color: var(--text);
}
</style>

<style scoped>
.shell {
  display: flex;
  min-height: 100vh;
  background: var(--bg);
}

.shell-main {
  display: flex;
  flex: 1;
  flex-direction: column;
  min-width: 0; /* lets wide tables scroll inside the page instead of stretching it */
}

.topbar {
  position: sticky;
  top: 0;
  z-index: 30;
  display: flex;
  align-items: center;
  gap: var(--space-3);
  height: var(--topbar-h);
  padding: 0 var(--space-6);
  background: var(--surface);
  border-bottom: 1px solid var(--border);
}

.menu-btn {
  display: none;
}

.topbar-start {
  flex: 1;
  min-width: 0;
}

.topbar-actions {
  display: flex;
  align-items: center;
  gap: var(--space-3);
}

.toolbar {
  padding: var(--space-3) var(--space-6);
  background: var(--surface);
  border-bottom: 1px solid var(--border);
}

.content {
  width: 100%;
  max-width: var(--content-max);
  margin: 0 auto;
  padding: var(--space-6) var(--space-6) var(--space-12);
}

.scrim {
  display: none;
}

/* Keep in sync with --breakpoint-drawer in tokens.css and the media query in AppSidebar.vue */
@media (max-width: 900px) {
  .menu-btn {
    display: inline-flex;
  }

  .topbar,
  .toolbar {
    padding-right: var(--space-4);
    padding-left: var(--space-4);
  }

  .content {
    padding: var(--space-4) var(--space-4) var(--space-10);
  }

  .scrim {
    position: fixed;
    inset: 0;
    z-index: 50;
    display: block;
    background: var(--overlay);
  }
}
</style>
