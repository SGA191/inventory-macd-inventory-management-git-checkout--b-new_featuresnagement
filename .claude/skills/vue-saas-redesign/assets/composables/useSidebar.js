// Sidebar state shared between the sidebar and the top bar's menu button.
//  - collapsed: desktop only, shrinks the sidebar to icons; remembered across visits
//  - mobileOpen: below the drawer breakpoint the sidebar is a slide-in drawer; not remembered
import { ref } from 'vue'

const STORAGE_KEY = 'ui-sidebar-collapsed'

const collapsed = ref(localStorage.getItem(STORAGE_KEY) === 'true')
const mobileOpen = ref(false)

export function useSidebar() {
  const toggleCollapsed = () => {
    collapsed.value = !collapsed.value
    localStorage.setItem(STORAGE_KEY, String(collapsed.value))
  }
  const openMobile = () => { mobileOpen.value = true }
  const closeMobile = () => { mobileOpen.value = false }

  return { collapsed, mobileOpen, toggleCollapsed, openMobile, closeMobile }
}
