# Native iOS (SwiftUI)

The normal iOS release now builds `apps/ios`, using the existing API, database, Firebase accounts and bundle IDs. Website and Android behavior is unchanged. The old Capacitor `ios` directory remains for reference but is no longer the automatic iOS build target.

## Native workflow coverage

SwiftUI supplies the interface; the existing API supplies authentication, authorization, matching, pricing, lifecycle transitions, quotas and persistence. The navigation remains Home (previously labelled Dashboard), Schedule, Messages and Account, with Aplime blue accents and real project/business images. There are no website shortcuts for the core screens listed below.

Implemented native flows:

- Email/Google authentication, verification, registration, account setup and password reset.
- Guest project drafting with sign-in before publishing, then customer intake using shared service questions, address selection, budgets, explicit phone-sharing choice, optional photos, account drafts and retry-safe publishing.
- Project editing, protected photo upload/removal, activity, phone privacy, audited contact reveal, estimates and all shared lifecycle actions. Optimistic versions and estimate revisions remain enforced by the API.
- Professional discovery/saved profiles, public business details, portfolio images, ratings and reviews. Discovery follows the server's open/matched visibility rules.
- Business setup/details, logo/cover/work images, services, radius, availability, weekly hours/time zone, identity verification and marketplace-review submission.
- Estimate submission/revision/withdrawal, labor/material totals, expiry, assessment-first estimates, customer acceptance/decline and estimate history.
- One immutable review per completed project, preview before submission, at most five photos, and one immutable professional reply.
- Project conversations with history, context selection, retry deduplication, blocking/reporting; paginated two-way support with foreground polling.
- Schedule with site visits, call slots, instant video requests, confirmations/rescheduling/cancellation/completion, and native Daily audio/video with mute, camera/switch-camera, audio routing and enforced meeting expiry.
- Membership enrollment, status, period changes, cancellation of scheduled changes and Stripe billing management. Stripe-hosted checkout/identity/portal are provider flows; access is granted only by server-confirmed outcomes.
- Notification inbox and authorized push destinations, per-category email choices, account export/deletion, password changes, sign-out across devices and anonymous rate-limited feedback.

Public `/api/intake/form` and authenticated `/api/project-form` expose the same service questions. `/api/business-form` exposes shared business fields. Guest address searches use the existing quota-protected public lookup endpoints. Guest drafts/photos are retained in memory through authentication and bound to the first signed-in account; only verified customers can publish. `/api/workspace` adds `allowedActions` computed from the website's shared lifecycle function. These are presentation hints, not an authorization bypass; mutation endpoints still validate identity, membership, state and expected versions. API additions are backward-compatible. Deploy the matching API before the app (the normal release workflow already orders this).

See [IOS_PARITY.md](IOS_PARITY.md) for the screen/endpoint map and acceptance scenarios. This is implementation coverage, **not a claim that Xcode or device acceptance has passed**. This Windows workstation cannot run SwiftUI, simulator XCTest or signing. The macOS CI and two-device checklist remain release gates.

There is no offline send queue. Failed submissions retain retry information while their screen is open; account draft details persist on the server, while not-yet-uploaded photos remain in memory until leaving the editor. Users must reconnect to submit changes.

## Native call configuration

The iOS target pins Daily 0.41.0 in `project.yml`. The generated Info.plist declares camera/microphone usage descriptions and audio background mode. Photo selection uses Apple's system Photos picker; no broad photo-library permission is requested. Video turns off when backgrounded; background audio, headset routing, interruptions and returning to the foreground require real-device acceptance testing.

No Daily API key belongs in the mobile app. The existing authenticated call endpoint obtains a short-lived meeting token from the matching environment's backend. No new Render variables, database migrations, Firebase projects or Apple bundle IDs are introduced. The native Swift package is independent of Capacitor, so it is resolved by Xcode rather than `cap sync`.

## Push code and install the SwiftUI build

1. Keep `IOS_RELEASES_ENABLED=true` in the matching GitHub environment. Confirm `API_URL` and `SITE_URL` are HTTPS origins without paths, plus the existing Firebase plist and Apple signing secrets.
2. Commit/push to `development`, or promote normally to `stagging` / `main`. **Validate and deploy matching environment** now calls **Native iOS SwiftUI** after validation and Render deployment succeed. Every enabled release builds iOS, including native-only changes.
3. The native workflow validates environment/Firebase identity, generates the Xcode project, runs iPhone simulator XCTest, then archives/signs/uploads to TestFlight. Build or test failures prevent upload. There is no automatic fallback to the Capacitor app.
4. Wait for App Store Connect processing and add the build to an internal testing group if needed. On the iPhone, open **TestFlight → the matching Aplime app → Update**, then open Aplime. Pushing code or deploying Render does not replace an already-installed app binary.
5. Sign in again if needed. The app opens native SwiftUI screens. Use the acceptance checklist below to verify each native workflow against the website.

Because the bundle ID is unchanged, the native build replaces that environment's existing Capacitor app on the phone. Development and stagging remain separate installations. Do not delete or recreate Apple/Firebase app records.

## Version and build numbers

Native iOS uses marketing version `1.0`, matching the existing iOS release train. It is independent of the website npm package version. New beta iterations keep this version and increase the build number. The earlier native `0.2.0` uploads remain in TestFlight history; install the latest corrected `1.0` build. The single source for the native marketing version is `MARKETING_VERSION` in `apps/ios/prepare.py`. Once a version is publicly released, choose a newer marketing version for subsequent App Store updates.

## Environment and credentials

| Branch / GitHub environment | iOS bundle ID |
|---|---|
| development / development | com.aplime.app.dev |
| stagging / stagging | com.aplime.app.stagging |
| main / production | com.servicetones.app |

`config/environments.json` remains the source of truth. `prepare.py` verifies exact Firebase `BUNDLE_ID`, `PROJECT_ID`, Google `CLIENT_ID` and `REVERSED_CLIENT_ID` against this mapping and the selected API configuration. Generated configuration is ignored by Git.

Existing GitHub secrets are reused: `GOOGLE_SERVICE_INFO_PLIST_BASE64`, `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_BASE64`, `IOS_CERTIFICATE_BASE64`, `IOS_CERTIFICATE_PASSWORD`, `IOS_PROFILE_BASE64`, `IOS_PROFILE_NAME` and `KEYCHAIN_PASSWORD`. No new Render variables, start commands, database migrations or Firebase projects are required. TestFlight notifications require production APNs configured in the matching Firebase project. Never embed backend service-account credentials in the app.

Automatic iOS build numbering retains the parent release counter (`GITHUB_RUN_NUMBER * 100 + GITHUB_RUN_ATTEMPT`). The standalone **Native iOS SwiftUI** manual workflow remains available for simulator-only diagnostics with upload unchecked. For a standalone manual upload, override `build_number` with an unused number higher than the latest uploaded `1.0` build; that standalone workflow has a separate run counter. Prefer the normal release workflow for uploads.

`IOS_RELEASES_ENABLED` controls automatic native releases. The standalone manual native workflow uses its upload checkbox. The reusable native workflow does not itself deploy Render or run Capacitor. Native-only paths are excluded from Render/Android affected selection, while the parent release independently runs enabled iOS builds. Pull requests run credential-free configuration tests; the authenticated simulator build runs during enabled releases or manual diagnostics.

## Structure and local macOS development

```text
apps/ios/
  Sources/              SwiftUI screens, Firebase session, API client, models
  Tests/                XCTest API-contract/message-history tests
  project.yml           XcodeGen target and pinned Swift packages
  prepare.py            Environment validation and configuration generation
  test_prepare.py       Credential-free configuration tests
  Aplime.entitlements   APNs signing entitlement
  fastlane/Fastfile     Native archive and TestFlight lane
  Generated/            Ignored generated plist/config/icon files
.github/workflows/ios-native.yml   Reusable build and manual diagnostics
```

On a Mac with Xcode 26+ and XcodeGen, securely set `IOS_BRANCH`, `API_URL`, `SITE_URL`, `GOOGLE_SERVICE_INFO_PLIST_BASE64`, `APPLE_TEAM_ID` and optionally `BUILD_NUMBER`. From the repository root:

```sh
python3 apps/ios/prepare.py
xcodegen generate --spec apps/ios/project.yml
open apps/ios/AplimeNative.xcodeproj
```

Choose AplimeNative and an iPhone simulator, then Build/Test. Edit source and `project.yml`, not the generated Xcode project. This target does not need `npx cap sync`. React UI changes do not update SwiftUI screens; deployed backend changes are shared, so maintain API compatibility with installed app versions.

## Required device checks

- Compile/test and archive/sign on macOS, then verify TestFlight processing and installation.
- Test customer/pro sign-in, unverified email, Google cancellation, password reset, suspended/revoked accounts and sign-out.
- Compare projects with the website and verify real R2 photos and denied access.
- Send/retry messages, switch project contexts, load older history, and test background/foreground and poor connectivity.
- Test push permission denial, token rotation and switching users. Push registration cleanup must finish before sign-out succeeds; network errors can require reconnecting.
- Check small iPhones, iPad, large accessibility text, VoiceOver and dark mode.
- Execute the customer/pro lifecycle, photos/reviews, membership/identity, calls and account security scenarios in IOS_PARITY.md before wider distribution.

Windows local checks cannot verify Xcode compilation, Apple signing or iPhone behavior. No successful native build/device validation should be claimed until the macOS workflow and device checks have actually run.
