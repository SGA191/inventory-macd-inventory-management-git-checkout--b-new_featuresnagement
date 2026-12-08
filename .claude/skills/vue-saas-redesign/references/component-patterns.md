# Component patterns

How to restyle what is already in the app. Keep each component's template structure, class names,
props, emits and logic. Change CSS, and only add wrapper markup where the pattern needs it.

Contents: converting existing values, page header, cards, stat cards, tables, badges, buttons,
form controls, modals and menus, loading/empty/error states, charts, scoped vs global CSS.

## Converting existing values to tokens

Find the app's current literals first (`grep -rhoE "#[0-9a-fA-F]{3,8}" client/src | sort | uniq -c | sort -rn`),
then map each to the nearest token. The mapping below covers the common slate/Tailwind palette;
for anything else pick by role, not by closeness of hue.

| Existing value (typical) | Becomes |
|---|---|
| `#f8fafc` page background | `var(--bg)` |
| `#fff` / `white` card background | `var(--surface)` |
| `#f1f5f9` hover, table head, inset | `var(--surface-2)` |
| `#e2e8f0` borders | `var(--border)` (`#cbd5e1` becomes `var(--border-strong)`) |
| `#0f172a` / `#1e293b` headings | `var(--text)` |
| `#334155` / `#475569` body, labels | `var(--text-2)` |
| `#64748b` / `#94a3b8` muted | `var(--text-3)` |
| `#2563eb` / `#3b82f6` accent | `var(--accent)` (hover `var(--accent-hover)`, text-on-light `var(--accent-text)`) |
| `#eff6ff` selected/active tint | `var(--accent-soft)` |
| green `#059669`/`#10b981`, soft `#d1fae5`, text `#065f46` | `--success`, `--success-bg`, `--success-fg` |
| orange/amber `#ea580c`/`#d97706`, soft `#fed7aa`/`#fef3c7`, text `#92400e` | `--warning`, `--warning-bg`, `--warning-fg` |
| red `#dc2626`/`#ef4444`, soft `#fecaca`, text `#991b1b` | `--danger`, `--danger-bg`, `--danger-fg` |
| blue badge `#dbeafe` / `#1e40af` | `--info-bg` / `--info-fg` |
| indigo/violet decorations | `--chart-3` or `--accent-soft`, by role |
| `box-shadow: 0 4px 12px rgba(...)` | `var(--shadow-md)` (hover/menus) or `var(--shadow-sm)` (resting) |
| `border-radius: 4/6/8/10/12px` | `--radius-sm/md/lg` by element (see design-spec) |
| `padding/margin/gap` in px/rem | nearest `--space-*` |
| `font-size: 0.813rem`, `0.938rem`, `1.375rem`... | nearest `--text-*` |

## Page header

```css
.page-header { margin-bottom: var(--space-6); }
.page-header h2 { font-size: var(--text-2xl); font-weight: var(--weight-bold); color: var(--text); letter-spacing: -0.02em; }
.page-header p  { margin-top: var(--space-1); font-size: var(--text-sm); color: var(--text-3); }
```

## Cards

```css
.card { background: var(--surface); border: 1px solid var(--border); border-radius: var(--radius-lg);
        padding: var(--space-5); margin-bottom: var(--space-6); box-shadow: var(--shadow-sm); }
.card-header { display: flex; align-items: center; justify-content: space-between; gap: var(--space-4);
               margin-bottom: var(--space-4); padding-bottom: var(--space-4); border-bottom: 1px solid var(--border); }
.card-title { font-size: var(--text-lg); font-weight: var(--weight-semibold); color: var(--text); }
```

## Stat cards

A small uppercase label, one big number, optional coloured number by status.

```css
.stats-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: var(--space-5); margin-bottom: var(--space-6); }
.stat-card { background: var(--surface); border: 1px solid var(--border); border-radius: var(--radius-lg); padding: var(--space-5); box-shadow: var(--shadow-sm); }
.stat-label { font-size: var(--text-xs); font-weight: var(--weight-semibold); letter-spacing: 0.04em; text-transform: uppercase; color: var(--text-3); margin-bottom: var(--space-2); }
.stat-value { font-size: var(--text-3xl); font-weight: var(--weight-bold); letter-spacing: -0.02em; color: var(--text); }
.stat-card.success .stat-value { color: var(--success); }
.stat-card.warning .stat-value { color: var(--warning); }
.stat-card.danger  .stat-value { color: var(--danger); }
.stat-card.info    .stat-value { color: var(--info); }
```

## Tables

Header row quiet (small caps on `--surface-2`), rows separated by hairlines, numbers right-aligned,
hover highlight. No zebra stripes, no vertical borders.

```css
.table-container { overflow-x: auto; }
table { width: 100%; border-collapse: collapse; }
th { padding: var(--space-3) var(--space-4); background: var(--surface-2); color: var(--text-3); text-align: left;
     font-size: var(--text-xs); font-weight: var(--weight-semibold); letter-spacing: 0.04em; text-transform: uppercase;
     border-bottom: 1px solid var(--border); white-space: nowrap; }
td { padding: var(--space-3) var(--space-4); color: var(--text-2); font-size: var(--text-sm); border-bottom: 1px solid var(--border); }
tbody tr:last-child td { border-bottom: 0; }
tbody tr:hover { background: var(--surface-2); }
```
Numeric columns: `text-align: right; font-variant-numeric: tabular-nums;`.

The sidebar makes the content area narrower, so wide tables often scroll sideways. The last column (usually an action
button such as "Create PO") then gets cut off at the right edge, and it looks like a bug. Prevent it:
```css
td.actions, th.actions { white-space: nowrap; width: 1%; }   /* keep the button whole, don't let it shrink */
.table-container table { min-width: max-content; }            /* scroll instead of squeezing columns */
```
Where a long name column wraps to three lines, give it a `min-width` (about 12rem) instead of letting buttons shrink.
Check the right edge of every table in the 1440px and 1024px screenshots.

## Badges

```css
.badge { display: inline-flex; align-items: center; padding: 2px var(--space-2); border-radius: var(--radius-sm);
         font-size: var(--text-xs); font-weight: var(--weight-semibold); letter-spacing: 0.02em; text-transform: uppercase; }
.badge.success { background: var(--success-bg); color: var(--success-fg); }
.badge.warning { background: var(--warning-bg); color: var(--warning-fg); }
.badge.danger  { background: var(--danger-bg);  color: var(--danger-fg); }
.badge.info    { background: var(--info-bg);    color: var(--info-fg); }
```
App-specific variants (e.g. `increasing`, `high`) map onto these four by meaning.

## Buttons

Three kinds only: primary (one per view, the main action), secondary (bordered), ghost/icon.

```css
.btn { display: inline-flex; align-items: center; justify-content: center; gap: var(--space-2); height: 36px;
       padding: 0 var(--space-4); border: 1px solid var(--border-strong); border-radius: var(--radius-md);
       background: var(--surface); color: var(--text); font: inherit; font-size: var(--text-sm); font-weight: var(--weight-medium); cursor: pointer; }
.btn:hover { background: var(--surface-2); }
.btn-primary { background: var(--accent); border-color: var(--accent); color: var(--on-accent); }
.btn-primary:hover:not(:disabled) { background: var(--accent-hover); border-color: var(--accent-hover); }
.btn:disabled { opacity: 0.5; cursor: not-allowed; }
```
Keep existing button class names (e.g. `primary-btn`) and give them these rules rather than renaming.

## Form controls

Selects, text inputs and search boxes: 36px tall, `--radius-md`, 1px `--border-strong`, `--surface`
background, `--text` colour, focus handled by the global ring (also set `border-color: var(--accent)`).
Range sliders: `accent-color: var(--accent)`. Labels: `--text-xs`, semibold, `--text-3`.
Always set `color-scheme` via the tokens (already done) so native controls match the theme.

## Modals and menus

```css
.modal-overlay { background: var(--overlay); }
.modal { background: var(--surface); border: 1px solid var(--border); border-radius: var(--radius-lg); box-shadow: var(--shadow-lg); }
.menu  { background: var(--surface); border: 1px solid var(--border); border-radius: var(--radius-md); box-shadow: var(--shadow-md); }
```
Z-index order: content < topbar (30) < sidebar (40) < scrim (50) < drawer (60) < menus and modals (70+).
Raise existing modal/menu z-indexes to 70+ if they sit below the topbar or sidebar.

## Loading, empty and error states

Centered, `--text-3`, padded `--space-8`. Errors use `--danger-bg` background, `--danger-fg` text and a
1px border in `--danger`. Success banners mirror that with the success pair.

## Charts and inline SVG

Hand-built SVG charts keep their structure. Replace colour attributes with tokens so they follow the theme:
`fill="#64748b"` becomes `style="fill: var(--chart-1)"` (or `class` + CSS), gridlines use `var(--chart-grid)`,
axis text `var(--text-3)`. A chart library with its own palette needs its colours read from
`getComputedStyle(document.documentElement)` and re-read when the theme changes.

## Scoped vs global CSS

Shared primitives (`.card`, `.badge`, `table`...) usually live in one global `<style>` block (often App.vue).
Restyle them there once and every view inherits it. Then walk each view and component and replace remaining
literals in their `<style scoped>` blocks. Do not move styles between files unless something is genuinely
duplicated; moving code is a behaviour risk for no visual gain.

The old top-bar styles (`.top-nav`, `.nav-container`, `.nav-tabs`, `.logo`) become dead code once the
shell is in: delete them from App.vue so they cannot confuse later work.
