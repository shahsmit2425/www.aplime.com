# iOS and website workflow parity

The two clients use the same accounts, API, database, service questions, permissions, quotas, project state machine and Stripe outcomes. SwiftUI controls presentation only. Do not duplicate business logic in an environment-specific app or grant permissions from local UI state.

## Implementation map

| Website workflow | Native screen / source | Shared API / rule |
|---|---|---|
| Sign-in, register, verify, reset, account setup | Views, MarketplaceViews, SessionStore | Firebase Auth; `/account`; verified-email and account-state middleware |
| Dashboard / leads / past projects | ProjectsView | `/workspace`; server filtering; active projects precede past projects |
| Guest start / post / save draft / direct pro request | PostProjectView | Public `/intake/form`, authenticated `/project-form`, `/locations/*`, `/project-draft`, `/projects`; stable client key and explicit contact consent |
| Project details / editing / activity | NativeProjectOverview, EditNativeProject | Shared questionnaire; `/projects/:id/actions` and `/activity`; optimistic version |
| Project photos | NativeProjectPhotos, ProjectPhotoView | Reservations, API content upload, completion; five-photo cap; versioned removal |
| Phone sharing / reveal | NativeProjectContactView, NativeContactSettings | Customer-only consent update; audited and rate-limited reveal only on tap |
| Lifecycle actions | ProjectManagement | `allowedActions` from shared `allowedTransition`; server validates every mutation |
| Estimates / revision / history | NativeQuoteEditor, NativeEstimates, NativeEstimateHistory | Shared amounts, assessment mode, expiry, revision and expected-version checks |
| Directory / saved / business display | ProfessionalsView, ProfessionalDetail | Authorized workspace, open/matched discovery, `/saved/:id` |
| Business details / review submission | NativeBusinessView, NativeBusinessEditor | `/business-form`, `/profile`, `/profile/submit-review` |
| Services / hours / radius | NativePreferences | `/profile/preferences`; server time-zone and availability validation |
| Logo / cover / work photos | NativeBusinessImages | `/profile/images`; same publication/review rules |
| Identity / membership | NativeIdentity, NativeSubscriptionView | Existing Stripe-backed endpoints; server/webhook-confirmed access |
| Reviews | NativeReviewEditor, NativeReviewsView | One per completed project, preview, five photos, immutable submission and one reply |
| Messages / history / project context | ConversationView | Pair discussions, history cursors, idempotent send, exact read acknowledgements |
| Safety / support | NativeSafetyActions, NativeSupportView, NativeSupportConversation | Block/unblock and support ownership, pagination, reply quotas and reopening |
| Schedule / site visits / calls | NativeCalls | Shared slots, two-party confirmation, expected versions and ten-minute join window; native Daily SDK |
| Notifications / push navigation | NativeNotifications, AplimeApp | Authorized workspace destinations; no push-provided arbitrary URL |
| Settings / privacy / security | NativeSettingsView, NativeAccountSecurity | Email categories, recent-auth export/deletion/revoke, Firebase password policy and re-verification |
| Anonymous feedback | NativeFeedback | Same public feedback endpoint, payload limits and anti-abuse controls |

The normal release deploys the matching API before building the native app. `/intake/form`, `/business-form` and workspace `allowedActions` are additive API changes. Public intake form metadata contains no account data; project creation and uploads remain authenticated. No database migration or new environment secret is needed. iOS is built by Xcode/Swift Package Manager; Android remains on Capacitor.

## Acceptance scenarios required before release

Run against development first with a customer and an eligible professional, then repeat environment isolation on stagging. These are a checklist, not recorded passing tests.

1. **Authentication:** email and Google, cancellation, registration, verification, reset, suspended/revoked account, switching users. Confirm no previous account's project, photo or notification is displayed.
2. **Intake:** begin signed out, sign in/verify/create a customer account at the end, and confirm photos/details resume; cancel sign-in or switch accounts and check draft isolation. Test every service questionnaire, Other answers, normal/urgent requests, invalid/non-NJ addresses, optional budgets and five photos. Save on web/resume on iOS and vice versa. Retry a timed-out publish without creating another project. Leave and return with an updated draft in another session; do not delete that newer draft.
3. **Contact privacy:** choose No, ensure pro preview/reveal cannot expose the number; choose Yes, reveal explicitly; revoke consent and test again. Exercise blocked, ineligible and rate-limited accounts.
4. **Estimates/lifecycle:** assessment-only and priced quotes; revise, withdraw, decline, accept; professional accepts/declines the award; start, pause/resume, appointment proposal/response, completion request/confirmation/rejection, cancellation request/response/withdrawal, disputes, archive/restore and allowed deletion. Submit a stale version from the other client and confirm rejection.
5. **Images/reviews:** real R2 images, zoom, upload/removal/replacement, interrupted upload/retry, invalid file. Finish two projects with the same pro and review each once. Preview five photos; after submission reject edits/deletion and a second professional reply through either client.
6. **Business:** new profile, public contact fields, portfolio, categories/radius, working hours/time zone, availability, identity return and listing review/changes requested. Discovery and response eligibility must match web.
7. **Billing:** new membership, abandoned checkout, pending webhook, active membership without duplicate checkout, plan change/cancellation, past-due state and portal. Compare status on website and app. Never infer payment success from returning to the app.
8. **Calls:** scheduled and instant video requests; other-party confirmation, proposal rejection and stale version; audio/video between website and iOS, camera/mic denial, camera switch, headset/speaker, interruption/background/foreground and enforced expiry. Test on two physical devices; simulator-only passing is insufficient.
9. **Messages/support:** unread badges, long history, pair/project context, retried message, block/unblock, report, paginated support history, replies and reopening. Foreground polling must stop when leaving the conversation.
10. **Account/push:** all email categories, permission allow/deny, token rotation, cold/warm push destinations, sign-out and recent-auth export/deletion/password change/session revocation. Confirm old account notifications stop after switching accounts. Test anonymous feedback and its rate limit.
11. **Presentation:** small/large iPhone, iPad portrait/landscape, dark mode, Dynamic Type, VoiceOver, slow connections, empty/error states and keyboard dismissal. Preserve familiar terminology and Aplime color treatment.

## Verification boundary

Windows checks cover TypeScript, backend tests, Python build configuration, Swift syntax parsing and web/admin builds. They do not typecheck SwiftUI or resolve the Daily/Firebase packages against Apple's SDK. The existing macOS workflow must compile and execute XCTest before archive/upload; it intentionally has no Capacitor fallback. The added native calls and all provider/device interactions still need the acceptance scenarios above. Do not label the release fully verified from source coverage alone.

The app requires connectivity for mutations. Pending uploads/message keys are retained while their screen is open, not in a persistent offline queue. Saved project draft details are account-backed; selected unuploaded photos do not survive leaving the editor. Stripe-hosted checkout, identity and billing management remain external secure provider flows, with native status refresh when returning.
