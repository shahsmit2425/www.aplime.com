# Aplime Design System

One visual language for the website, the Android (Capacitor) app, the native iOS app and the admin console.

## Sources of truth

| Platform | File | Notes |
| --- | --- | --- |
| Website and Android WebView | `src/shared/tokens.css` | CSS custom properties. Loaded first by `src/entry-client.tsx`. |
| Website component layer | `src/redesign.css` | Restyles existing class names; it adds no markup and changes no behavior. |
| Android / small-screen layer | `src/redesign-mobile.css` | Safe areas, touch targets, keyboard-safe inputs, bottom navigation. Loaded last. |
| Admin console | `apps/admin/redesign.css` | Imports `src/shared/tokens.css` and restyles admin class names. Loaded after the legacy admin CSS. |
| Native iOS | `apps/ios/Sources/NativeDesign.swift` | SwiftUI mirror of the same tokens (`AplimeColor`, `AplimeSpacing`, `AplimeRadius`, type styles). |

When a token changes, update `tokens.css` and `NativeDesign.swift` together. The review gallery (`design-preview/`) reads `tokens.css` directly, so it updates on its own.

## Principles

- **Calm and trustworthy.** Homeowners are inviting strangers into their homes, so the interface stays quiet: white surfaces, navy ink, one confident blue for primary actions.
- **One primary action per view.** Solid blue is reserved for the main action. Secondary actions are outlined or rendered as text.
- **Status is semantic.** Success, warning, danger and info each pair a soft background with a dark foreground that passes WCAG AA.
- **Density depends on the audience.** Public pages are generous, the workspace is moderate, and the admin console is dense.

## Color

Raw palette (`--ap-*`) feeds semantic roles (`--color-*`). Components use semantic roles only.

| Role | Token | Value |
| --- | --- | --- |
| Page background | `--color-bg` | `#f7f8fa` |
| Surface | `--color-surface` | `#ffffff` |
| Muted surface | `--color-surface-muted` | `#f1f3f7` |
| Heading ink | `--color-ink` | `#0a1530` |
| Body text | `--color-text` | `#2b3756` |
| Muted text | `--color-text-muted` | `#4a5570` |
| Subtle text | `--color-text-subtle` | `#646e86` |
| Border | `--color-border` / `--color-border-strong` | `#e6e9ef` / `#d5dae3` |
| Primary | `--color-primary` (hover `-hover`, pressed `-pressed`) | `#1f4fe0` / `#1940bd` / `#143396` |
| Primary soft | `--color-primary-soft` | `#eef3ff` |
| Secondary (navy) | `--color-secondary` | `#111d3d` |
| Focus | `--color-focus`, `--ring-focus` | `#3a64f0`, 3px ring at 32% |
| Success | `--color-success` / `-soft` | `#0d7349` / `#e7f5ee` |
| Warning | `--color-warning` / `-soft` | `#8f5300` / `#fdf3e2` |
| Danger | `--color-danger` / `-soft` | `#bf2a1f` / `#fdeceb` |

The brand mark keeps its existing teal and blue logo artwork; teal isn't used as a UI color.

## Typography

One sans-serif family (`--font-sans`) for everything, plus `--font-mono` for codes and IDs. The Georgia serif headings the admin console used before are retired.

| Token | Size | Use |
| --- | --- | --- |
| `--text-display` | fluid 36–60px | Marketing hero headings |
| `--text-3xl` | 38px | Page titles |
| `--text-2xl` | 30px | Section titles |
| `--text-xl` | 24px | Card / panel titles |
| `--text-lg` | 20px | Sub-headings |
| `--text-md` | 18px | Lead paragraphs |
| `--text-base` | 16px | Body, all form inputs |
| `--text-sm` | 14px | Secondary text, table cells |
| `--text-xs` | 13px | Admin table rows, metadata |
| `--text-2xs` | 12px | Badges, captions, eyebrow labels |

Line height is `--leading-body` (1.55) for body text, `--leading-snug` (1.3) for sub-headings and `--leading-tight` (1.15) for display. Display headings use `--tracking-display`; uppercase eyebrows use `--tracking-caps`.

## Spacing, sizing and shape

- Spacing is a 4px scale: `--space-1` (4px) through `--space-20` (80px).
- Page gutter is `--page-gutter` (fluid 16–40px). Content widths are `--page-max` (1240px) and `--content-max` (760px).
- Control heights: `--control-sm` 36px, `--control-md` 44px (minimum touch target), `--control-lg` 52px.
- Radius: `--radius-xs` 6, `-sm` 8, `-md` 10 (controls), `-lg` 14 (cards), `-xl` 20 (hero media), `-pill`.
- Elevation: `--shadow-xs` through `--shadow-lg`. Cards use `xs`/`sm`; only overlays use `lg`.
- Icons: 16 / 20 / 24px (`--icon-sm|md|lg`).
- Motion: `--duration-fast` 140ms for hover and press, `--duration-base` 200ms for state changes, standard easing. All motion is disabled under `prefers-reduced-motion`.
- Layering: `--z-sticky` < `--z-header` < `--z-dropdown` < `--z-overlay` < `--z-modal` < `--z-toast`.

## Components

| Component | Rules |
| --- | --- |
| Button | Primary (blue fill), secondary (white with strong border), dark (navy), text, destructive. 44px minimum height, `--radius-md`, visible focus ring. Disabled at 50% opacity. |
| Input / select / textarea | 16px text (prevents iOS zoom), 44px height, strong border; focus switches the border to `--color-focus` and adds `--ring-focus`. Errors use a danger border plus a helper line linked with `aria-describedby`. |
| Card | White surface, 1px border, `--radius-lg`, `--shadow-xs`. No colored left-border stripes. |
| Badge | Pill, 12px semibold, semantic soft background with dark foreground. |
| Alert | Soft semantic background, `role="status"` or `role="alert"`. |
| Header | White, 1px bottom border, sticky. Active nav item has a 2px primary underline. |
| Auth layout | Navy brand panel and white form panel on desktop. On phones the brand panel collapses into a compact band. |
| Admin table | 13px rows, uppercase 12px headers on a muted surface, hairline row dividers. |
| Mobile bottom nav | Safe-area padding, 56px rows, primary indicator on the active tab. |
| iOS | Same roles via `AplimeColor`. Native `NavigationStack`, `TabView`, sheets and lists are kept; only colors, spacing, radii and type are aligned. |

## Accessibility

- Text and interactive colors meet WCAG 2.1 AA contrast on their intended surfaces.
- Every interactive element shows a focus indicator (`:focus-visible` plus `--ring-focus`).
- Touch targets are at least 44 × 44px.
- Inputs are at least 16px, and focused inputs scroll clear of the on-screen keyboard (`scroll-margin`).
- Motion respects `prefers-reduced-motion`.
- Existing ARIA attributes, labels and roles in the components are unchanged.
