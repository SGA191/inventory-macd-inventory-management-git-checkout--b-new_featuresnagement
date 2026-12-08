<script setup>
// Left vertical navigation. Rendered by AppShell.vue; you normally do not use it directly.
//  items:  [{ to: '/orders', label: 'Orders', icon: 'orders' }]   labels must already be translated
//  brand:  { name, subtitle }
//  labels: aria/tooltip strings (see AppShell.vue for the full list)
import { computed } from 'vue'
import NavIcon from './NavIcon.vue'
import { useSidebar } from '../../composables/useSidebar'

const props = defineProps({
  items: { type: Array, required: true },
  brand: { type: Object, default: () => ({ name: '', subtitle: '' }) },
  labels: { type: Object, required: true }
})

const { collapsed, mobileOpen, toggleCollapsed, closeMobile } = useSidebar()
const brandInitial = computed(() => (props.brand.name || '').trim().charAt(0).toUpperCase())
</script>

<template>
  <aside
    id="app-sidebar"
    class="sidebar"
    :class="{ 'is-collapsed': collapsed, 'is-open': mobileOpen }"
    :aria-label="labels.navigation"
  >
    <div class="sidebar-header">
      <div class="brand-mark" aria-hidden="true">{{ brandInitial }}</div>
      <div class="brand-text">
        <span class="brand-name">{{ brand.name }}</span>
        <span v-if="brand.subtitle" class="brand-subtitle">{{ brand.subtitle }}</span>
      </div>
      <button class="icon-btn drawer-close" type="button" :aria-label="labels.closeMenu" @click="closeMobile">
        <NavIcon name="close" />
      </button>
    </div>

    <nav class="sidebar-nav">
      <!-- router-link adds .router-link-active for the current section, which drives the active style -->
      <router-link
        v-for="item in items"
        :key="item.to"
        :to="item.to"
        class="nav-item"
        :title="collapsed ? item.label : null"
        @click="closeMobile"
      >
        <NavIcon :name="item.icon" />
        <span class="nav-label">{{ item.label }}</span>
      </router-link>
    </nav>

    <div class="sidebar-footer">
      <button
        class="nav-item collapse-btn"
        type="button"
        :aria-expanded="!collapsed"
        :title="collapsed ? labels.expand : null"
        @click="toggleCollapsed"
      >
        <NavIcon :name="collapsed ? 'chevrons-right' : 'chevrons-left'" />
        <span class="nav-label">{{ collapsed ? labels.expand : labels.collapse }}</span>
      </button>
    </div>
  </aside>
</template>

<style scoped>
.sidebar {
  position: sticky;
  top: 0;
  z-index: 40;
  display: flex;
  flex: none;
  flex-direction: column;
  width: var(--sidebar-w);
  height: 100vh;
  overflow: hidden;
  background: var(--sidebar-bg);
  border-right: 1px solid var(--sidebar-border);
  transition: width var(--dur) var(--ease);
}

.sidebar.is-collapsed {
  width: var(--sidebar-w-collapsed);
}

.sidebar-header {
  display: flex;
  align-items: center;
  gap: var(--space-3);
  height: var(--topbar-h);
  padding: 0 var(--space-4);
  border-bottom: 1px solid var(--sidebar-border);
}

.brand-mark {
  display: grid;
  flex: none;
  place-items: center;
  width: 36px;
  height: 36px;
  border-radius: var(--radius-md);
  background: var(--accent);
  color: var(--on-accent);
  font-size: var(--text-base);
  font-weight: var(--weight-bold);
}

.brand-text {
  display: flex;
  flex-direction: column;
  min-width: 0;
  line-height: var(--leading-tight);
}

.brand-name {
  overflow: hidden;
  color: var(--text);
  font-size: var(--text-sm);
  font-weight: var(--weight-semibold);
  text-overflow: ellipsis;
  white-space: nowrap;
}

.brand-subtitle {
  overflow: hidden;
  color: var(--text-3);
  font-size: var(--text-xs);
  text-overflow: ellipsis;
  white-space: nowrap;
}

.drawer-close {
  display: none;
  margin-left: auto;
}

.sidebar-nav {
  display: flex;
  flex: 1;
  flex-direction: column;
  gap: var(--space-1);
  padding: var(--space-3);
  overflow-y: auto;
}

.sidebar-footer {
  padding: var(--space-3);
  border-top: 1px solid var(--sidebar-border);
}

/* Fixed horizontal padding keeps each icon in the same spot whether the sidebar is open or collapsed */
.nav-item {
  display: flex;
  align-items: center;
  gap: var(--space-3);
  width: 100%;
  height: 40px;
  padding: 0 14px;
  border: 0;
  border-radius: var(--radius-md);
  background: transparent;
  color: var(--sidebar-text);
  font-family: inherit;
  font-size: var(--text-sm);
  font-weight: var(--weight-medium);
  text-align: left;
  text-decoration: none;
  cursor: pointer;
  transition: background var(--dur) var(--ease), color var(--dur) var(--ease);
}

.nav-item:hover {
  background: var(--sidebar-item-hover);
  color: var(--text);
}

.nav-item.router-link-active {
  background: var(--sidebar-item-active);
  color: var(--sidebar-text-active);
  font-weight: var(--weight-semibold);
}

.nav-label {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.sidebar.is-collapsed .nav-label,
.sidebar.is-collapsed .brand-text {
  display: none;
}

.sidebar.is-collapsed .sidebar-header {
  justify-content: center;
  padding: 0;
}

/* Below this width (keep in sync with --breakpoint-drawer) the sidebar becomes a slide-in drawer */
@media (max-width: 900px) {
  .sidebar {
    position: fixed;
    inset: 0 auto 0 0;
    z-index: 60;
    width: min(var(--sidebar-w), 85vw);
    transform: translateX(-100%);
    transition: transform var(--dur) var(--ease);
  }

  .sidebar.is-open {
    transform: none;
    box-shadow: var(--shadow-lg);
  }

  /* The drawer always shows labels, whatever the desktop collapse setting is */
  .sidebar.is-collapsed {
    width: min(var(--sidebar-w), 85vw);
  }

  .sidebar.is-collapsed .nav-label,
  .sidebar.is-collapsed .brand-text {
    display: inline;
  }

  .sidebar.is-collapsed .brand-text {
    display: flex;
  }

  .sidebar.is-collapsed .sidebar-header {
    justify-content: flex-start;
    padding: 0 var(--space-4);
  }

  .drawer-close {
    display: inline-flex;
  }

  .collapse-btn {
    display: none;
  }
}
</style>
