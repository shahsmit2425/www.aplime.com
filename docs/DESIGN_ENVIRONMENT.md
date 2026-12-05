# Design and visual testing environment

Setup report for the UI/UX redesign, prepared on 2026-12-05 on a branch from `design`. Design rules are in [DESIGN.md](../DESIGN.md). No application screens, server code, workflows or configuration were changed.

## Status at a glance

| Area | Status |
| --- | --- |
| `frontend-design` skill | Installed. Not loadable in the session that installed it; loading in a new session is unverified. |
| DESIGN.md | Created. |
| Playwright browser tools | Available and verified: navigate, resize, screenshot, visual inspection. |
| Website preview in the cloud agent | Not verified. Dependency installation was not permitted in the setup session. |
| Web screenshot tests in the repository | None exist. |
| iOS simulator build and unit tests | Exist, but only for `development`, `stagging` and `main`. |
| iOS screenshot automation | Does not exist. Needs new configuration and two decisions from the owner. |
| macOS workflow runs started | None. |

## Frontend architecture findings

The stack matches the description: React 19.2.6, TypeScript 5.9.3, Vite 8, Express 5 server-side rendering, plain CSS, custom routing, Capacitor 7, and a separate SwiftUI app. There is no router library, CSS framework or component library. Icons come from `lucide-react`.

### Website

- Entry points: `apps/web/server.ts` (Express, Vite middleware in development), `src/entry-server.tsx` (SSR), `src/entry-client.tsx` (hydration and the signed-in app).
- Public, server-rendered pages (`src/public-page.tsx`, `src/public-page-home.tsx`, `src/public-page-pricing.tsx`): `/`, `/services`, `/services/:slug`, `/professionals/:id`, `/about`, `/how-it-works`, `/for-professionals`, `/trust-and-safety`, `/faq`, `/contact`, `/privacy`, `/terms`, and a not-found page. Routing is a chain of path comparisons.
- Signed-in workspace under `/app` (`src/client/workspace.tsx`, lazy loaded, client rendered, `noindex`). `readRoute` splits the path into `page` and `id`; Capacitor uses the URL hash instead. Pages in `src/client/pages.tsx`: dashboard, discover, saved, pro, projects, leads, project, quotes, schedule, messages, payments, earnings, subscription, reviews, availability, verification, profile, onboarding, notifications, settings, help, plus sign-in, registration and recovery.
- Navigation: public top bar; workspace sidebar and primary navigation on desktop; `mobile-bottom-nav` on small screens; notification dropdown; a floating feedback control mounted in its own React root.
- Shared primitives in `src/client/ui.tsx`: `Brand`, `ServiceIcon`, `Empty`, `Badge`, `Head`, `Panel`, `Field`, `Form`, `LinkButton`.
- Feature components (68 files in `src/client`): marketplace cards (`ProjectCard`, `ProfessionalCard`), project intake, project detail and controls, estimates, discussions and messages, call scheduling and the Daily call room, reviews, business profile, media and portfolio, subscription and membership, identity verification, settings, preferences, support chat.
- Largest files: `workspace.tsx` (1,427 lines), `pages.tsx` (1,173), `project-intake.tsx` (1,006).

### Styles

- Ten global stylesheets imported in order by `src/entry-client.tsx`, about 15,300 lines: `styles.css` (3,226), `design-system.css` (4,315), `mobile-workspace.css`, `professional-listings.css`, `brand-refresh.css` (3,319), `reviews.css`, `moments.css`, `business-account.css`, `account-settings.css`, `landing.css` (1,450). `src/shared/typography.css` holds four text-size variables.
- Color tokens are defined in `:root` in three files with different values (for example `--ink` is `#142a2e` in one and `#090f42` in another); the later import wins. There are 48 `!important` declarations in the web styles.
- Current brand values: ink `#090f42`, blue `#064bff`, teal `#008b98`, canvas `#f8faff`. `brand-refresh.css` adds thirteen per-category color sets.
- `Inter` is named in the font stacks but no font file or font host is referenced, so the site renders in the system fallback. The Content Security Policy only allows same-origin fonts.
- `scripts/affected.mjs` does not list `src/brand-refresh.css` or `src/professional-listings.css` in its web pattern. A change limited to those files would not be classed as a web change. Not modified here; it should be fixed when the stylesheets are consolidated.

### Admin (`apps/admin`)

- Separate Vite application (`npm run dev:admin`, port 5174) with its own `index.html`, `main.tsx`, `styles.css` (916 lines) and `design-system.css` (660 lines).
- `console.tsx` (about 2,400 lines) holds the whole console: overview with trend chart, collections with tables and pagination, user, project and payment detail, platform controls, system health, support inbox, updates, and website feedback. `email-alerts.tsx` and `listing-changes.tsx` are separate.
- Local primitives: `Card`, `Table`, `Pager`, `Status`, `Facts`, `Timeline`. They are not shared with the website. Every screen requires an approved administrator with recent TOTP authentication.

### iOS (`apps/ios`)

- SwiftUI, iOS 17 minimum, iPhone and iPad. 20 source files, about 3,300 lines, 57 views. The Xcode project is not committed; XcodeGen generates `AplimeNative.xcodeproj` from `project.yml`. One scheme, `AplimeNative`, with the unit-test target `AplimeNativeTests`.
- Navigation: `RootView` chooses sign-in, verification, account setup or `MainTabs`. `MainTabs` is a `TabView` with Dashboard, Schedule, Messages and Account, each in a `NavigationStack`; secondary flows open as sheets.
- Shared styling in `Sources/NativeDesign.swift`: `NativePalette`, `AplimeList`, `AplimeForm`, `NativePrimaryButton`, `NativeBadge`, `NativeHero`, `NativeMetric`. Corner radii of 16 and 18 are used throughout.
- Swift packages: Daily, Firebase (Auth, Messaging), GoogleSignIn.

### Android

- Capacitor 7 project in `android/` wrapping the web build in `dist/client`. It has no screens of its own; redesigning the website's mobile layouts redesigns Android. The legacy Capacitor `ios/` directory is retained but is not the release target.

## Design skill installation

- Source: `anthropics/skills`, `skills/frontend-design`, at commit `c82f95bc9d46711013adb11f692bcd915f559ce0`. Upstream consists of exactly two files, both copied unmodified: `SKILL.md` and `LICENSE.txt` (Apache 2.0).
- Location: `.github/skills/frontend-design/`. The front matter (`name`, `description`, `license`) is intact.
- Verification: invoking the skill in the installing session returned "not found", because the skill list is built when a session starts and the files did not exist yet. Loading in a later session is expected but has not been observed. Confirm at the start of the first redesign task; if it is not listed, read `SKILL.md` directly, which gives the same guidance.

## Website preview and screenshots

### Commands

| Purpose | Command |
| --- | --- |
| Install | `npm ci` (Node 22.13 or later, below 23, per `package.json`) |
| Website and API together | `npm run dev` (web on 5173, API on 3001) |
| Website only | `npm run dev:web` |
| API only | `npm run dev:api` |
| Admin | `npm run dev:admin` (5174) |
| Build | `npm run build` (typecheck, client, SSR, admin) |
| Tests | `npm test` (53 files under `tests/`, Node test runner through `tsx`) |
| All checks | `npm run check` |

### Starting the site in the cloud agent

- Public pages need no configuration. `apps/web/server.ts` defaults to `APP_ENV=development` and `SITE_URL=http://127.0.0.1:5173`, and when the API is unreachable it logs a warning and renders public pages with authentication disabled. `npm run dev:web` followed by opening `http://127.0.0.1:5173/` is therefore expected to be enough for the home, services, information, legal and not-found pages. `/professionals/:id` needs the API.
- This was read from the code, not run. `npm ci` was refused by the session's permission system during setup, so the site was never started, and typecheck, tests and build were not run. This change set is documentation only.
- The setup environment had Node 26, outside the range declared in `package.json`. Whether install and the dev server work on it is unknown.
- Signed-in screens need the API, which needs PostgreSQL (`compose.yaml` provides Postgres 17 and Docker is available; `DATABASE_URL`, then `npm run db:migrate`) and a Firebase project for sign-in (`FIREBASE_*` values in `.env.example`). The repository rules forbid seeded users and authentication bypass, so there is currently no way to render signed-in web screens in the agent without real development-environment credentials. See "Decisions needed".

### Browser tooling

- GitHub Copilot's built-in Playwright MCP tools are available: navigate, resize, snapshot, screenshot (viewport, full page or element), click, type, fill form, hover, press key, evaluate, console messages, network requests, and video recording.
- Verified in the setup session against an inline test page: the viewport was set to 390 by 844, the page reported that size, and the screenshot was returned as an image that the agent could inspect. Tablet and desktop use the same resize call. The Aplime site itself was not captured.
- Standard sizes for redesign work: 390 by 844 (phone), 820 by 1180 (tablet), 1440 by 900 (desktop).
- The repository has no Playwright dependency, configuration or tests, and no visual regression tests. None were added: the built-in tools cover agent-driven review without a new dependency. Add committed Playwright tests only if repeatable regression checks in CI are wanted.
- Screenshots can be attached to pull requests with the agent's `github-pr-media` skill.

## Native iOS build and screenshots

### What exists

- `.github/workflows/ios-native.yml` ("Native iOS SwiftUI"), triggered by `workflow_call` (from `release.yml`), `workflow_dispatch`, and pull requests touching `apps/ios/**`, `config/environments.json` or the workflow file.
- `configuration-tests` job on `ubuntu-latest`: Python unit tests for `apps/ios/prepare.py`. This is the only job that runs on pull requests.
- `native-ios` job on `macos-15`, 60-minute limit, skipped on pull requests. It selects the latest stable Xcode, runs `prepare.py`, installs XcodeGen, generates the project, picks the first available iPhone simulator, and runs `xcodebuild test` with code signing disabled. TestFlight upload through fastlane is optional.
- Artifacts: `native-ios-<run>-<attempt>` containing `simulator.log` and `Tests.xcresult`, kept 7 days.
- Tests: `apps/ios/Tests/ContractTests.swift`, 12 unit tests of decoding and configuration. No UI tests.

### What is missing for visual testing

- No XCUITest target, no screenshot capture (`XCTAttachment`, `simctl io screenshot`), no snapshot-testing library, and no SwiftUI previews used for capture.
- The macOS job refuses any branch other than `development`, `stagging` or `main`, and resolves its GitHub Environment from the branch name. It cannot run for `design` or its working branches.
- `prepare.py` requires `SITE_URL`, `API_URL` and `GOOGLE_SERVICE_INFO_PLIST_BASE64`, and fetches `/api/config` from a live API. Those values live in GitHub Environments that the `design` branch has no mapping for.
- Every screen beyond sign-in requires a Firebase session, so a UI test cannot reach the tabs without credentials or a debug-only preview mode.

### Required additional configuration

A separate screenshot workflow is recommended rather than changing the release workflow, which `tests/ios-release.test.ts` asserts on:

1. A manual-only (`workflow_dispatch`) workflow on `macos-15` that reuses the existing steps: `prepare.py`, XcodeGen, simulator selection.
2. A screenshot source: either an `AplimeNativeUITests` XCUITest target in `project.yml` that launches the app, walks the screens and saves screenshots, or a simulator script using `xcrun simctl io booted screenshot`. Pin named devices (one iPhone, one iPad) in light and dark appearance instead of "first available".
3. Export PNG files and upload them with `actions/upload-artifact`.
4. Access to configuration for the `design` branch: either allow `design` to use the `development` GitHub Environment or pass the environment as an input.

### Agent access to iOS screenshots

- The agent can list runs and artifacts and read job logs through the GitHub tools, and can download an artifact with `gh run download` when the session token has Actions read access. Downloaded PNG files can then be viewed and assessed like web screenshots. This path has not been exercised because no screenshot artifact exists yet.
- The agent has a tool that can trigger workflow runs. No macOS run was started, and none will be without explicit approval. The repository is currently public, where standard GitHub-hosted runners are not charged; macOS minutes are billed at a multiple of Linux minutes if it becomes private. Each run resolves and builds the Firebase, Google Sign-In and Daily packages, so expect long runs either way.
- The cloud agent runs on Linux. It cannot build or run SwiftUI itself, so iOS feedback always goes through a workflow run. iOS iteration will be slower and costlier than web iteration.

## Existing testing infrastructure

- `npm test`: 53 test files run with the Node test runner. They cover domain logic, API access, SEO output, admin, configuration and deployment scripts. Several assert on workflow files, CSS and Swift source text (`ios-release`, `native-parity`, `marketplace-cards`, `seo`), so redesign changes may require matching test updates.
- `.github/workflows/release.yml` validates and deploys only for `development`, `stagging` and `main`, on pushes and on pull requests targeting them. Pull requests targeting `design` get no automated typecheck, test or build. The agent must run `npm run check` itself in each redesign task. Nothing deploys from `design`.
- No browser, end-to-end, accessibility or visual tests exist for web. No UI tests exist for iOS. Android has no automated UI checks.
- There is no `.github/workflows/copilot-setup-steps.yml`, so the agent environment is not pre-provisioned.

## Technical limitations and blockers

1. Dependencies could not be installed in the setup session, so the website preview is unverified end to end. This is the first thing to confirm in the next task.
2. Signed-in web and admin screens cannot be rendered without real development credentials. The repository rules exclude seeded users and authentication bypass.
3. iOS screenshots require new workflow configuration, access to an environment from `design`, and a macOS run per iteration.
4. No continuous integration runs on pull requests into `design`.
5. Skill loading is unverified until a new session starts.
6. Android emulator screenshots are not available; Android is assessed through the shared web client at phone width.
7. Reading `.npmrc` was not permitted, so any registry settings it contains were not reviewed.

## Decisions needed from the owner

1. **Signed-in previews.** Options: provide a dedicated development Firebase test account and development API URL as agent secrets; or approve a development-only fixture mode for design review that never ships in production builds. The second needs careful review against the "no bypass authentication" rule.
2. **iOS environment.** Whether the `design` branch may use the `development` GitHub Environment's variables and Firebase plist for simulator-only screenshot runs.
3. **macOS budget.** Approval to add the manual screenshot workflow, and how many runs per redesign task are acceptable.
4. **Web typeface.** Self-hosted family for web, Android and admin, or stay on the system stack.

## Recommended next steps

1. Merge this pull request into `design`.
2. Start a new agent session on `design` and confirm: the `frontend-design` skill is listed, `npm ci` succeeds, `npm run dev:web` serves the public pages, and Playwright captures the home page at the three standard sizes. Record the result in `docs/VALIDATION.md`.
3. Add `.github/workflows/copilot-setup-steps.yml` with Node 22 and `npm ci` so every agent session starts ready. GitHub only reads this file from the default branch (`development`), so it needs its own pull request there; it does not deploy anything.
4. Resolve the four decisions above.
5. First redesign task: consolidate design tokens into one stylesheet for web and admin and mirror them in `NativeDesign.swift`, with no layout changes, and capture baseline screenshots of every public page.
6. Then redesign in this order, one pull request per area into `design`: public pages, sign-in and registration, customer workspace, professional workspace, messaging and calls, admin, then iOS screen by screen.
