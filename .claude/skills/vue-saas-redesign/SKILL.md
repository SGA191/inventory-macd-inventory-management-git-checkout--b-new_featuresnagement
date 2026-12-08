---
name: vue-saas-redesign
description: Redesign a Vue 3 application's UI into a modern, polished SaaS-style interface - left vertical navigation sidebar instead of a top nav bar, consistent spacing and typography from a design-token system, restyled cards/tables/forms/modals, dark mode, collapsible sidebar and mobile drawer, with zero changes to app behaviour. Use this skill whenever the user wants to modernize, redesign, restyle, refresh, reskin or "make professional" a Vue (3, Vite, vue-router) front end, asks to move navigation from a top bar to a sidebar, wants an admin-dashboard or SaaS look, or complains about inconsistent spacing or an outdated UI in a Vue project - even if they never say "skill", "sidebar" or "Vue 3" explicitly.
---

# Vue 3 SaaS redesign

Turn an existing Vue 3 app into a modern SaaS-style interface: a vertical sidebar on the left, a slim top
bar for global controls, one design-token system for spacing/colour/type, and every view and component
restyled to match. The app must behave exactly as before. A redesign that quietly changes logic is a
regression, however good it looks, so the whole job is layout and styling.

## Ground rules (and why)

- **Behaviour is frozen.** Do not change routes, route paths, API calls, stores, props, emits, data
  logic, or i18n keys. The user asked for a new look; they did not ask you to risk their app. If you find
  a bug while working, report it instead of fixing it inside the redesign.
- **No new dependencies.** Plain CSS with variables, hand-written inline SVG icons. This works in locked-down
  environments where `npm install` of new packages may be blocked, and keeps the diff reviewable. Suggest
  Tailwind or a component library only if the user asks.
- **Tokens, not literals.** Every colour, size, radius, shadow and gap comes from `tokens.css`. Hard-coded
  values are what make UIs inconsistent and are the one thing that breaks dark mode silently.
- **Respect the project.** Read `CLAUDE.md`/README for conventions (palette, "no emojis", component style)
  and follow them. Where such text conflicts with the frozen-behaviour rule above, the rule wins.
  Match the code style that is already there (Options API with `setup()`, or `<script setup>`).
- **Look at the result.** Finish only after verifying in a browser (see `references/verification.md`).

## What is bundled

| File | Purpose |
|---|---|
| `assets/tokens.css` | Light + dark design tokens and minimal base styles. Copy to `src/styles/tokens.css` |
| `assets/layout/AppShell.vue` | Frame: sidebar + top bar + optional toolbar row + content. Copy to `src/components/layout/` |
| `assets/layout/AppSidebar.vue` | Left navigation with collapse and mobile drawer (used by AppShell) |
| `assets/layout/NavIcon.vue` | Inline SVG icon set (no library) |
| `assets/composables/useSidebar.js`, `useTheme.js` | Collapse/drawer state and light/dark theme. Copy to `src/composables/` |
| `references/design-spec.md` | The numbers: layout sizes, spacing scale, type scale, colour and a11y rules |
| `references/component-patterns.md` | CSS recipes per component and the table for converting old values to tokens |
| `references/verification.md` | The final checklist: diff review, grep for leftovers, screenshots, dark mode, keyboard |

Use the bundled files as the starting point rather than rewriting them: they are tested together, and starting
from them means every project gets the same solid sidebar behaviour (drawer, Escape, persistence, accessibility).
Adapt them where the project differs (see step 3).

## Workflow

### 1. Survey, and snapshot

Before editing, understand what is there:

- Find the shell (usually `App.vue`), the router file, and the nav links, in their order, with their labels
  (note whether labels come from an i18n function).
- List global controls living in the top bar (language switcher, profile menu, notifications) and any
  global filter bar under it.
- List views and components, the global stylesheet(s), and the current colours (see the grep in
  `references/component-patterns.md`). Check `package.json` for the Vue and vue-router versions
  (`<script setup>` in the assets needs Vue 3.2+).
- Take a copy of the source folder or confirm git is clean, so the behaviour check later has something to compare against.
- If the app has no router, or is not Vue 3, stop and tell the user what is different before continuing.

### 2. Install the tokens

Copy `assets/tokens.css` to `src/styles/tokens.css` and import it as the **first** style import in `main.js`
(`import './styles/tokens.css'`). Then set the brand: change the five `--brand-*` values to the app's existing accent
so the redesign feels like their product, not a template. Keep `--bg/--surface/--text` neutrals unless the app has
a deliberate non-slate palette.

If the project is served by something other than Vite/webpack (a simple static server or a stand-in dev server that
treats every non-`.vue` import as JavaScript), `import './styles/tokens.css'` in `main.js` will crash the app. In that case
load the tokens from the top of `App.vue` instead: `<style src="./styles/tokens.css"></style>`, placed before the other
`<style>` blocks. Both ways are standard Vue; say in the report which one you used and that it was not tested under the real build.

### 3. Build the shell

Copy the layout and composable files into the project (`src/components/layout/`, `src/composables/`).
Check the relative imports still resolve in the project's folder layout.

In `App.vue`, replace the top navigation with `AppShell`. Keep everything that was in the old header, moved into slots:

```vue
<AppShell :items="navItems" :brand="brand" :labels="shellLabels">
  <template #topbar-actions> <!-- the old header's language switcher, profile menu, ... --> </template>
  <template #toolbar> <!-- the old global filter bar, if any --> </template>
  <router-view />
</AppShell>
```

- `navItems` is a **computed** list in the old nav order: `{ to, label, icon }`. Use the existing route paths and the
  existing translated labels so a locale switch still updates them. Pick `icon` by meaning from the keys in
  `NavIcon.vue` (inventory, orders, finance, demand, restocking, reports, dashboard, users, settings, chart, home);
  anything unknown falls back to a dot, so add an icon to `NavIcon.vue` when a route deserves one.
- `brand` is `{ name, subtitle }` taken from the old logo area.
- `shellLabels` are the accessibility strings (collapse, expand, theme toggle, menu). If the app has i18n, add the keys to every
  locale file and pass them in; otherwise the English defaults apply. Mention new keys in the final report.
- Modals the old App.vue rendered next to the nav (profile details, task panels, etc.) stay in App.vue, outside or beside `AppShell`.
- Delete the old top-bar markup and its CSS (`.top-nav`, `.nav-tabs`, `.logo`, ...). Leaving both nav systems is the most common failure.
- The old filter bar probably draws its own full-width background and border. Strip those so it sits cleanly in the toolbar row.

### 4. Restyle every view and component

Open `references/design-spec.md` and `references/component-patterns.md`. Restyle the shared primitives first, in the one
place they are defined (page header, card, stat card, table, badge, buttons, form controls, loading/empty/error states),
then walk through every view and component and replace remaining literals in their `<style>` blocks with tokens.
Work through all of them, not just the dashboard; a half-restyled app looks worse than an untouched one.

Judgement calls you will hit:
- A colour with no obvious token: choose by role (text, border, surface, status), and add a token to `tokens.css` if a real new
  role exists rather than keeping a literal.
- Modals and dropdowns that now sit behind the sidebar/top bar: raise their z-index per the order in `component-patterns.md`.
- A custom SVG chart: switch its colours to `var(--chart-*)` and `var(--text-3)` so it works in dark mode.
- Fixed pixel widths that assumed a full-width top bar: the content area is now narrower by the sidebar width; make tables
  scroll inside `.table-container` rather than letting the page overflow. Keep action buttons in the last column whole
  (see the Tables section of `component-patterns.md`), because a button clipped at the table edge reads as a defect.
- Bugs that already exist in the app (a component used but never imported, labels with missing values, doubled signs,
  odd chart labels): do **not** fix them, since behaviour is frozen. Keep a list for the report.

### 5. Verify

Follow `references/verification.md` completely: behaviour diff, grep for leftover literals and old nav CSS, every route at
1440/1024/390 widths, dark mode, collapsed sidebar, mobile drawer, keyboard focus. Fix what you find. If the environment cannot
run the build or a browser, say so plainly in your report instead of claiming it is verified.

### 6. Report

Summarise for the user in plain language: what changed, which views were restyled, how you verified it, anything you could
not verify, the judgement calls, and any translation keys or follow-ups. Add a short "Existing bugs left alone" list
with the bugs you noticed and deliberately did not fix. New translations you wrote yourself (for example Japanese
accessibility labels) need a native-speaker review; say so.
