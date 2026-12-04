# Aplime Universal Redesign — Report

Branch: `redesign/universal-design-system`, based on `development`. Nothing has been merged or deployed.

## Approach

The redesign is a **presentation layer**. It restyles the existing class names and React/SwiftUI components rather than rewriting them, so routing, data flow, SSR, authentication and integrations keep running through the same code paths.

- `src/shared/tokens.css` defines one token set (color roles, type scale, spacing, radius, elevation, motion, layering).
- `src/redesign.css` (website) and `apps/admin/redesign.css` (admin) restyle the existing components with those tokens. Each loads after the legacy CSS, which stays in place so any selector not yet covered still renders.
- `src/redesign-mobile.css` adds the phone and Android-WebView layer.
- `apps/ios/Sources/NativeDesign.swift` mirrors the same tokens for SwiftUI.

See `docs/DESIGN_SYSTEM.md` for the full specification.

## Discovered screens

**Public website:** `/`, `/services` and per-service pages, `/how-it-works`, `/for-professionals`, `/professionals/:id`, `/professionals/:id/reviews`, `/about`, `/contact`, `/faq`, `/support`, `/trust-and-safety`, `/privacy`, `/terms`, 404.

**Workspace (authenticated web, also Android):** `/app/login` (sign in, register, password recovery), `/app/dashboard`, `/app/projects/new` (post a project), `/app/help`, `/app/verification/return`, plus the workspace views behind the project and profile APIs: project list and detail, messages and discussions, call, schedule and records, estimates and checkout, reviews and review photos, profile, identity, connect, images and preferences, support conversations.

**Admin:** sign-in (four-step: sign in, verify email, owner approval, authenticator), console with tabs for account, profile, identity, membership, projects, conversations, calls, interactions, files, review, details and timeline, plus email alerts and listing-change moderation.

**Native iOS (SwiftUI):** sign in, dashboard, project detail, post project, find professionals, professional profile, schedule, messages, conversation, account, settings, empty and error states, native sheets.

## Redesigned screens

| Area | Status |
| --- | --- |
| All public website pages above | Redesigned and visually verified at 1280px and 390px |
| Workspace sign-in / register | Redesigned and visually verified at desktop and phone widths |
| Authenticated workspace views | Restyled through shared component selectors; **not visually verified** (needs a signed-in session, see limitations) |
| Android | Inherits the web screens; native-only layer added in `redesign-mobile.css` |
| Admin sign-in | Redesigned and visually verified |
| Admin console and moderation | Restyled through admin selectors; **not visually verified** (needs the admin API) |
| iOS | Token mirror updated in `NativeDesign.swift`; interactive visual reference in `design-preview/ios/` |

## Changed source files

| File | Change |
| --- | --- |
| `src/shared/tokens.css` | New universal tokens |
| `src/redesign.css` | New website component layer |
| `src/redesign-mobile.css` | New phone / Android layer |
| `src/entry-client.tsx` | Imports the three stylesheets (CSS imports only) |
| `src/public-page-home.tsx` | Hero search gains a labelled service selector (submits `category` with the ZIP to the existing `/app/projects/new` GET form); ZIP field gets a visible label; the decorative "on a video call" checklist and its now-unused icon import were removed |
| `apps/admin/redesign.css` | New admin layer; imports the shared tokens |
| `apps/admin/main.tsx` | Imports `redesign.css` (CSS import only) |
| `apps/ios/Sources/NativeDesign.swift` | Colors, spacing, radii and type aligned with the shared tokens; existing type and member names preserved |
| `docs/DESIGN_SYSTEM.md`, `docs/REDESIGN_REPORT.md` | Documentation |
| `design-preview/**` | Isolated review gallery (see below) |

**Not modified:** backend and API contracts, database schema and migrations, authentication and authorization, business logic, Firebase, Cloudflare R2, Daily, Stripe, Sentry, Render configuration, environment variables, the SSR architecture, routing and Capacitor configuration. No new dependencies were added.

## Review gallery

- `design-preview/index.html`: desktop website, mobile website, Android, native iOS, admin, shared components, design system and before/after, with sidebar navigation.
- `design-preview/ios/index.html`: interactive iOS mock with 14 screens and fictional data.
- View it locally with `node design-preview/serve.mjs`, then open `http://localhost:5180/design-preview/`. The server serves only `design-preview/` and the token file; every other path returns 404.
- The gallery isn't part of any build: `vite build` uses its own entries, the admin build uses `apps/admin`, and the production server returns its 404 page for `/design-preview/` (verified).

## Build and test results

| Check | Result |
| --- | --- |
| `npm run typecheck` (`tsc --noEmit`) | Pass |
| `npm test` (unit suite) | 266 / 266 pass |
| `npm run build:web` (client + SSR) | Pass |
| `npm run build:admin` | Pass |
| Lint | No lint script is configured in this repository |
| `npm run test:integration` | Not run; needs a database |
| Android build (`npx cap sync android`, Android Studio) | **Not run**; no Android SDK in this workspace |
| iOS build and simulator tests (Xcode) | **Not run**; no macOS or Xcode in this workspace |

## Functionality tested

- Public navigation, header, footer and Feedback button render on every public page tested.
- Homepage search form markup submits to the existing `/app/projects/new` route.
- The workspace sign-in page renders its existing "sign-in is not configured" state, showing that the auth wiring is untouched and the redesign surfaces the error correctly.
- The admin sign-in renders its existing "API URL not configured" state and four-step indicator.
- The 266 unit tests cover auth, admin access, uploads, identity, membership webhooks, email outbox, WebSockets and rate limits; all pass unchanged.
- **Not exercised end to end here:** Firebase sign-in, Stripe checkout and Identity, Daily calls, R2 uploads, Sentry reporting. Their code is unchanged, but the credentials aren't available in this workspace.

## Outstanding limitations

1. Authenticated workspace and admin console screens need a signed-in session and a configured API to capture. Review them on a staging deployment of this branch.
2. Android and iOS were not built or run natively. Before release, run `npm run mobile:sync`, then test in Android Studio and on an Xcode simulator.
3. The legacy stylesheets remain loaded under the redesign layers. Once every screen has been reviewed, the overridden legacy rules can be deleted to reduce CSS size.
4. Dark mode isn't part of this redesign; the app keeps its light theme.

## Screens needing more implementation

- iOS: `NativeDesign.swift` provides the tokens, but individual SwiftUI views that hard-code colors or paddings should be switched to `AplimeColor` / `AplimeSpacing` one by one and checked in Xcode previews.
- Authenticated workspace and admin console: review on staging and fix any selectors the layers don't yet cover.
