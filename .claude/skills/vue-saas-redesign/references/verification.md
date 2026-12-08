# Verification

A redesign is only done when it has been looked at, not when the CSS is written. Work through this
list and fix what it finds before reporting back.

## 1. Nothing functional changed

- The diff should contain only: new layout/style files, `main.js` (one CSS import), `App.vue`
  (shell swap), template wrapper/class changes, and `<style>` blocks. If a `<script>` block changed
  beyond the shell's nav items, or a route, API call, prop, emit, store, or translation key changed,
  undo it.
- In a git repo, `git diff --stat` and `git diff -- '*.js'` make this quick to check. Without git,
  compare against a copy taken before you started (take one in step 1 of the workflow).
- Run the project's own checks if they work: `npm run build` (catches template and import errors),
  lint, and unit tests. If the environment cannot run them, say so in the report instead of skipping silently.

## 2. No hard-coded values left

Zero hits expected outside `tokens.css` (search the app's source folder):

```
grep -rnE "#[0-9a-fA-F]{3,8}\b|rgba?\(" src --include=*.vue --include=*.css --include=*.js | grep -v tokens.css
grep -rnE "font-size:\s*[0-9.]+(px|rem)" src --include=*.vue --include=*.css | grep -v tokens.css
```

SVG icons/logos that must keep a brand colour are the only acceptable exceptions; note them in the report.
Check old top-bar CSS was removed: `grep -rn "top-nav\|nav-tabs\|nav-container" src`.

## 3. Look at it

Open every route. Use whatever browser automation exists (a Playwright MCP, or the project's own tooling).
Without any, headless Edge or Chrome can screenshot each page:

```
msedge --headless=new --disable-gpu --virtual-time-budget=20000 --window-size=1440,1000 --screenshot=out.png http://localhost:3000/route
```

Check each route at these widths: 1440 (desktop), 1024, and 390 (phone). For each, look for:

- Sidebar: active item highlighted for the current route, icons aligned, collapse works and remembers its state.
- At 390px: sidebar hidden, menu button visible, drawer opens, closes on link click / scrim / Escape.
- No horizontal scrolling of the page (tables may scroll inside their container).
- Consistent gaps between header, stat cards, cards. Same card padding everywhere. No cramped or floating elements.
- Modals and dropdown menus appear above the sidebar and top bar, with correct background in both themes.

Then repeat in dark mode (toggle in the top bar, or set `data-theme="dark"` on `<html>`):

- No white boxes, no unreadable dark-on-dark text, charts and badges still legible, focus ring visible.

## 4. Keyboard and screen reader basics

Tab through the sidebar and top bar: focus ring visible on every stop, order makes sense, the icon-only
buttons have labels (inspect `aria-label`), the collapse button reports `aria-expanded`.

## 5. Report

Tell the user, in plain language: what changed (shell, tokens, which views restyled), what was verified
and how, what could not be verified and why, and any judgement calls (colour mapping, z-index fixes,
places where a hard-coded colour had to stay). If a translated app got new labels (theme toggle, collapse),
list the keys or props that need translating.
