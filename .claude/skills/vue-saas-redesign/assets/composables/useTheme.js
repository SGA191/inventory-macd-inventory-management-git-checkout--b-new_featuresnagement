// Light/dark theme. Sets data-theme="light|dark" on <html>; tokens.css does the rest.
// Order of preference: the user's saved choice, otherwise the operating-system setting
// (and it keeps following the OS until the user picks a theme explicitly).
import { ref } from 'vue'

const STORAGE_KEY = 'ui-theme'
const media = window.matchMedia ? window.matchMedia('(prefers-color-scheme: dark)') : null

const saved = localStorage.getItem(STORAGE_KEY)
const theme = ref(saved || (media && media.matches ? 'dark' : 'light'))

const apply = () => {
  document.documentElement.setAttribute('data-theme', theme.value)
}

// Applied at import time, i.e. before the app mounts, to avoid a flash of the wrong theme
apply()

if (media) {
  media.addEventListener('change', (event) => {
    if (localStorage.getItem(STORAGE_KEY)) return // an explicit choice wins over the OS
    theme.value = event.matches ? 'dark' : 'light'
    apply()
  })
}

export function useTheme() {
  const toggleTheme = () => {
    theme.value = theme.value === 'dark' ? 'light' : 'dark'
    localStorage.setItem(STORAGE_KEY, theme.value)
    apply()
  }

  return { theme, toggleTheme }
}
