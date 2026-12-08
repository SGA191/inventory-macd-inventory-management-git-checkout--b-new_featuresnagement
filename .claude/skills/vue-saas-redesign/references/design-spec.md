# Design spec

The target look is the calm, dense-but-airy style of modern B2B SaaS products: neutral surfaces,
one accent colour, thin borders instead of heavy shadows, and generous but consistent spacing.
Polish comes from consistency, not decoration. Every rule below exists to remove the small
inconsistencies (13px here, 18px there, three different greys) that make an interface feel amateur.

## Layout

| Part | Rule |
|---|---|
| Sidebar | 256px wide, 72px collapsed. Sticky, full height, same surface as the top bar, 1px right border |
| Top bar | 60px tall, sticky, holds only global controls (language, profile, theme toggle, menu button on mobile) |
| Toolbar row | Optional strip under the top bar for global filters. Same surface, 1px bottom border |
| Content | Centered, max 1440px, 24px side padding (16px on mobile), 48px bottom padding |
| Page header | Title (`--text-2xl`, bold) + one line of description (`--text-sm`, `--text-3`), 24px below |
| Breakpoint | Under 900px the sidebar becomes a slide-in drawer opened from the top bar's menu button |

The navigation moves to the sidebar, so the top bar no longer needs links. Do not leave nav links
in both places.

## Spacing

Use only the `--space-*` scale (4, 8, 12, 16, 20, 24, 32, 40, 48 px).

- Inside a card: 20px (`--space-5`). Between cards and sections: 24px (`--space-6`).
- Between a label and its value or a title and its text: 4 to 8px.
- Gap in grids of stat cards: 20px. Gap between buttons or inline controls: 8 to 12px.
- Table cells: 12px vertical, 16px horizontal. Dense tables may use 8px vertical.
- If a value is not on the scale, round to the nearest step. Do not invent new ones.

## Typography

One family (`--font-sans`). Sizes from the scale only.

| Use | Token | Weight |
|---|---|---|
| Page title | `--text-2xl` | bold |
| Card title | `--text-lg` | semibold |
| Big stat number | `--text-3xl` | bold, `letter-spacing: -0.02em` |
| Body, form values | `--text-base` / `--text-sm` | regular / medium |
| Table header, badge, caption | `--text-xs` | semibold, uppercase headers with `letter-spacing: 0.04em` |

Primary text `--text`, secondary `--text-2`, tertiary `--text-3`. Never go lighter than `--text-3`
for anything people must read.

## Colour

- Neutrals do 90% of the work. Accent (`--accent`) is for the primary button, active nav item,
  links, focus, and the key data series. Do not colour whole cards in the accent.
- Status colours carry meaning only: success = good/complete, warning = needs attention,
  danger = failed/blocked, info = neutral news. Use the soft `*-bg`/`*-fg` pair for badges and the
  strong colour for icons and numbers.
- Never write a hex or `rgb()` in a component. If a needed colour is missing, add a token.
  Hard-coded colours are the one thing that silently breaks dark mode.

## Shape and elevation

Radius: 6px badges, 8px buttons/inputs/nav items, 12px cards and modals. Cards are white with a
1px `--border` and at most `--shadow-sm`. Use `--shadow-md` for hover or menus and `--shadow-lg`
only for modals and the mobile drawer.

## Motion

Transitions of 150ms on colour, background and border changes. Nothing bounces, nothing is longer
than 200ms. `tokens.css` already disables motion for users who ask for reduced motion.

## Accessibility (non-negotiable, and part of looking professional)

- Text contrast at least 4.5:1 in both themes (3:1 for large text and icons).
- Every interactive element has a visible `:focus-visible` ring (the global one in `tokens.css`).
- Icon-only buttons have an `aria-label`. Decorative icons are `aria-hidden`.
- Everything reachable and operable by keyboard, including the drawer (Escape closes it).
- Colour is never the only signal: badges keep their text, trends keep their label.
