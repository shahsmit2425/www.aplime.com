# Aplime design instructions

These instructions govern every redesign task for the website, the native iOS app, the Android app and the admin panel. Read them before changing any screen, and load the `frontend-design` skill in `.github/skills/frontend-design/` for the design process itself. Where this file and the skill disagree, this file wins.

Environment, preview and screenshot instructions are in [docs/DESIGN_ENVIRONMENT.md](docs/DESIGN_ENVIRONMENT.md).

## What Aplime is

Aplime is a home-services marketplace. A customer describes a project, receives estimates from verified local professionals, talks to them by message or video call, and awards the work. A professional manages a business listing, responds to projects, and keeps a schedule.

Both sides arrive with a job to finish. The design succeeds when a first-time customer can post a project and compare estimates without instruction, and a professional can triage new work in under a minute on a phone.

## Goal of the redesign

The redesign must substantially improve the whole experience. Changing colors, radii and fonts on the existing layouts does not meet the goal. Each screen is reconsidered from the user's task outward:

1. Name the one thing the user came to this screen to do.
2. Make that the most prominent element, and reachable without scrolling on a phone.
3. Remove or demote everything that does not serve it.
4. Then apply the visual system below.

Quality references are Airbnb (listing cards, search, trust signals), Uber (one primary action per screen, clear status), WhatsApp (dense, legible conversation lists and threads) and Apple's own apps (native navigation, typography, restraint). Borrow their discipline, not their branding.

## Principles

- **Premium, distinctive and professional.** The product should look like an established marketplace that people trust with their home and their money.
- **Simplicity first.** Fewer elements, each with a clear purpose. When in doubt, remove.
- **Clear visual hierarchy.** One primary action per view. Size, weight and position carry hierarchy before color does.
- **Minimal buttons.** Secondary actions go into a menu, a row tap, or a detail view. A card never carries more than one filled button.
- **Compact, meaningful cards.** A card exists because it represents one object the user can act on: a project, a professional, an estimate, a meeting. Do not wrap headings, paragraphs or whole page sections in cards.
- **Real content only.** Never add seeded users, fabricated ratings, sample transactions or placeholder statistics. Design empty states instead.
- **Accessible by default.** Accessibility is part of the design, not a later pass.
- **One identity on every platform.** The same palette, tone, iconography and vocabulary on web, iOS, Android and admin, expressed through each platform's native conventions.

## What to avoid

- Generic AI-generated design. The `frontend-design` skill lists the usual tells; check work against that list.
- Heavy gradients. A gradient is never used as a background, button fill or decoration.
- Excessive shadows. Separation comes from spacing and hairline borders.
- Excessive rounded corners and pill-shaped everything.
- Decorative illustrations, blobs, glows, glass effects and ornamental icons.
- All-caps eyebrow labels above headings, a single accent-colored word in a headline, and arrows appended to button text.
- Entrance animations on every section and hover effects on every card.
- Rows of equally weighted buttons, and actions repeated in several places on one screen.
- Marketing copy inside the signed-in product.

## Color

The palette is bright white and subtle light gray, dark navy text, royal blue for primary actions, and a restrained cyan accent. These values continue the brand colors already in the codebase (`--ink`, `--blue`, `--teal`), with neutral backgrounds replacing the current blue-tinted canvas.

| Role | Value | Use |
| --- | --- | --- |
| Surface | `#ffffff` | Page background, cards, sheets, inputs |
| Surface subtle | `#f5f6f8` | Grouped backgrounds, app canvas behind cards, table headers |
| Border | `#e2e6ee` | Hairline dividers and card outlines |
| Ink | `#090f42` | Headings and body text |
| Ink secondary | `#455477` | Supporting text, metadata, placeholders |
| Primary | `#064bff` | Primary buttons, links, selected state, focus ring |
| Primary pressed | `#0038cc` | Hover and pressed state of primary |
| Primary subtle | `#eef3ff` | Selected rows, informational banners |
| Accent | `#0e7490` | Cyan accent when used as text or icon |
| Accent subtle | `#e6f7fb` | Cyan tint for verified and live indicators |
| Success | `#067647` | Completed, verified, paid |
| Warning | `#93370d` | Needs attention |
| Danger | `#b42318` | Destructive actions and errors |

Rules:

- Royal blue is reserved for things the user can act on. Never use it for decoration or for large filled areas.
- Cyan is an accent, used sparingly: verification marks, live or online status, and small highlights. It is never a second button color.
- Status colors always appear with an icon or a text label, never as color alone.
- White text on Primary measures 6.07:1; Ink on white 18.13:1; Ink secondary on white 7.53:1; Accent on white 5.36:1. Any new pairing must reach 4.5:1 for text and 3:1 for interface boundaries and icons.
- The existing per-category colors in `src/brand-refresh.css` are retired in favor of one neutral treatment with a distinguishing icon.
- Dark mode: iOS follows the system appearance using semantic system colors. The website and admin stay light until a dark theme is specified in this file.

## Typography

- One sans-serif family per platform. iOS uses San Francisco through SwiftUI text styles. The website, Android and admin share one family.
- The stylesheets currently name Inter but no font file is shipped, so browsers fall back to a system font. The first redesign task chooses the web family deliberately. The site's Content Security Policy only allows same-origin fonts, so any web font must be self-hosted under `public/`; do not add a third-party font host.
- Use a fixed scale and do not invent sizes between steps:

| Step | Size / line height | Weight | Use |
| --- | --- | --- | --- |
| Display | 40 / 44 | 700 | Public page hero only |
| Title 1 | 28 / 34 | 700 | Page title |
| Title 2 | 22 / 28 | 600 | Section title |
| Title 3 | 18 / 24 | 600 | Card title, dialog title |
| Body | 16 / 24 | 400 | Default text |
| Small | 14 / 20 | 400 or 500 | Metadata, helper text, table cells |
| Caption | 12 / 16 | 500 | Timestamps, badges |

- Body text is never smaller than 16px on the website and Android. Inputs are 16px so iOS Safari does not zoom.
- Sentence case everywhere. No all-caps labels. Bold is for hierarchy, not emphasis within a sentence.
- Keep line length under 75 characters for running text. Numbers in tables and prices use tabular figures.

## Spacing and layout

- Spacing uses a 4px base: 4, 8, 12, 16, 24, 32, 48, 64. No other values.
- Related items sit 8 to 12 apart; groups 24 apart; page sections 48 to 64 apart on desktop and 32 on mobile.
- Content width: 1200px maximum for marketplace and workspace views, 720px for reading and forms.
- Breakpoints: mobile below 768px, tablet 768 to 1099px, desktop 1100px and above. Design mobile first.
- Left-align text and forms. Center alignment is reserved for empty states and short confirmations.

## Shape and elevation

- Corner radius: 8px for buttons, inputs and small controls; 12px for cards, dialogs and sheets. Nothing larger. Fully rounded shapes are reserved for avatars and status dots.
- Borders: 1px in the Border color.
- Shadows: none on resting cards. One soft shadow is allowed for elements that float above the page: menus, popovers, dialogs and the mobile bottom sheet.
- Icons: `lucide-react` on web, Android and admin at 1.5px stroke, 20px default; SF Symbols on iOS. Icons accompany a label unless the meaning is universal (close, search, back).

## Components

- **Buttons.** Three kinds: primary (filled royal blue), secondary (white with border), and text. One primary per view. Destructive actions use the text or secondary style in the Danger color and ask for confirmation. Minimum height 44px on touch devices. Labels say what happens: "Send estimate", not "Submit".
- **Cards.** White, 1px border, 12px radius, 16px padding. Title, one line of key metadata, at most one status, at most one action. The whole card is the tap target when it leads to a detail view.
- **Lists.** Prefer rows separated by hairlines over stacks of separate cards for homogeneous data such as messages, notifications and estimates.
- **Forms.** Label above the field, helper text below, error text replaces helper text and states how to fix the problem. Group long forms into short steps. Never rely on placeholder text as a label.
- **Navigation.** Website public pages: one top bar with at most five destinations and one primary action. Signed-in workspace: left sidebar on desktop, bottom bar with at most five items on mobile. Admin: persistent left sidebar. The current location is always visible.
- **Status.** Use the shared badge with a fixed vocabulary taken from the server's lifecycle states. Do not invent new status wording in the interface.
- **Empty states.** One sentence that explains what will appear here and one action that makes it appear. No illustrations.
- **Loading and errors.** Skeletons that match the final layout for content; inline messages for errors with a retry action. Never a blank screen.
- **Dialogs and sheets.** Dialogs on desktop, bottom sheets on mobile. Use them for short, focused tasks only.
- **Motion.** 150 to 200ms, ease-out, and only in response to a user action. Respect `prefers-reduced-motion` and the iOS Reduce Motion setting.

## Accessibility

- WCAG 2.2 AA is the minimum on every platform.
- Every interactive element is reachable and operable by keyboard with a visible 2px focus ring in Primary.
- Touch targets are at least 44 by 44 points on iOS and touch web, 48dp on Android.
- Semantic HTML first: real headings in order, `button` for actions, `a` for navigation, labels bound to inputs, landmarks for navigation and main content.
- Images that carry meaning have alternative text; decorative ones are hidden from assistive technology.
- iOS supports Dynamic Type through the largest accessibility sizes, VoiceOver labels, and both appearances.
- Text can be zoomed to 200% on the website without loss of content or horizontal scrolling.

## Platform guidance

### Website (`src/client`, `src/public-page*.tsx`, `src/*.css`)

- Public pages are server-rendered and must stay that way, with truthful metadata and unchanged URLs, headings structure suitable for search, and structured data. Private and non-production pages remain `noindex`.
- Plain CSS only. Consolidate the design tokens into one source of truth and remove overrides rather than adding another override layer; the current stylesheets total about 15,000 lines across ten files with several competing `:root` definitions.
- Excellent usability at 390px, 820px and 1440px widths is required for every screen.

### iOS (`apps/ios`)

- Native SwiftUI following the Apple Human Interface Guidelines. It must feel like an iOS app, not a wrapped website.
- Use `NavigationStack`, `TabView`, `List`, `Form`, sheets, system materials, SF Symbols and semantic text styles. Prefer system components over custom ones.
- Large titles on top-level tabs, inline titles on detail views. Standard back navigation and swipe gestures must work everywhere.
- Shared styling lives in `apps/ios/Sources/NativeDesign.swift`. Extend it instead of styling views individually. Brand color is applied through tint and the primary button style.
- Honor safe areas, Dynamic Type, dark appearance, and iPad layouts (the target supports iPhone and iPad).

### Android (Capacitor)

- Android ships the shared web client from `src/client` and `src/styles.css`, so it inherits the website's mobile design. Do not fork screens for Android.
- Check the mobile layouts with Android in mind: system back behavior, 48dp targets, safe-area and keyboard insets, and no reliance on hover.

### Admin (`apps/admin`)

- Same palette, type and components as the website, tuned for density: 14px table text, compact rows, persistent filters.
- Admin screens stay inside `apps/admin` and are never imported into the customer bundle.
- Clarity over polish: tables, clear status, obvious destructive-action confirmation. No marketing styling.

## Guardrails

Redesign work changes presentation and interaction only. It must not modify:

- Backend APIs, the PostgreSQL schema or migrations, or server business logic.
- Authentication, authorization, Firebase, Stripe, Daily, Cloudflare R2 or Sentry integrations.
- Render configuration or the development, staging and production environments.
- The server-side rendering and SEO architecture.
- Existing functionality. Every action available before a redesign remains available after it, even if it moves.

It must not introduce Next.js, Tailwind CSS, React Native, Supabase, replacement frameworks, unnecessary dependencies or paid services, and must not use production data or credentials.

Redesign branches start from `design` and are merged into `design` by pull request. Nothing is merged into `development`, `stagging` or `main`, and nothing is deployed, as part of redesign tasks.

## Working method for each redesign task

1. Capture "before" screenshots of the affected screens at 390 by 844, 820 by 1180 and 1440 by 900.
2. Write a short plan: the screen's primary task, what is removed, the layout, and how it follows this file.
3. Implement, reusing shared tokens and components.
4. Capture "after" screenshots at the same sizes and review them critically against this file. Iterate until they hold up.
5. Check keyboard navigation, focus visibility and contrast.
6. Run `npm run typecheck`, `npm test` and `npm run build`.
7. Attach before and after screenshots to the pull request and record anything not verified in `docs/VALIDATION.md`.
