# Native iOS (SwiftUI)

The normal iOS release now builds `apps/ios`, using the existing API, database, Firebase accounts and bundle IDs. Website and Android behavior is unchanged. The old Capacitor `ios` directory remains for reference but is no longer the automatic iOS build target.

## Native screens and remaining migration

The native app now uses the website's Dashboard, Schedule, Messages and Account vocabulary. Dashboard project rows show real project thumbnails, status and service/location. Professional profiles show logos, ratings, identity-verification labels and portfolio photos. Missing photos have an explicit placeholder rather than invented imagery.

Native flows: email/Google sign-in and email registration; posting projects with the shared service questions and explicit phone-sharing consent; editing title/details/timing; changing phone-sharing preference; pause/resume/cancel for open customer projects; reading/accepting/declining estimates; browsing/saving professionals; starting project conversations; paginated text messaging; account name/email-alert settings; support requests/history; schedule listing; membership status and secure Stripe billing portal.

The authenticated GET /api/project-form endpoint exposes the same questionnaires used by the website and server validator. Deploy the matching API before installing this app revision (the normal release workflow already orders backend deployment before iOS). This needs no migration or new environment variables.

Still incomplete: native photo uploads and review submission/replies, submitting pro estimates, full business onboarding/editing and verification, membership enrollment/plan changes, scheduling/confirming/rescheduling/joining video calls, full project lifecycle controls, deletion/export and per-category notification settings. Schedule currently lists meetings only. Existing membership management opens Stripe for payment details; it does not redirect users to a duplicate Aplime page. Do not call this full feature parity. The UI no longer sends core screen navigation to the website, but removing those shortcuts does not mean these remaining features have been implemented.

There is no persistent offline send queue; push opens the app and refreshes authorized lists rather than routing to a specific notification.

## Push code and install the SwiftUI build

1. Keep `IOS_RELEASES_ENABLED=true` in the matching GitHub environment. Confirm `API_URL` and `SITE_URL` are HTTPS origins without paths, plus the existing Firebase plist and Apple signing secrets.
2. Commit/push to `development`, or promote normally to `stagging` / `main`. **Validate and deploy matching environment** now calls **Native iOS SwiftUI** after validation and Render deployment succeed. Every enabled release builds iOS, including native-only changes.
3. The native workflow validates environment/Firebase identity, generates the Xcode project, runs iPhone simulator XCTest, then archives/signs/uploads to TestFlight. Build or test failures prevent upload. There is no automatic fallback to the Capacitor app.
4. Wait for App Store Connect processing and add the build to an internal testing group if needed. On the iPhone, open **TestFlight → the matching Aplime app → Update**, then open Aplime. Pushing code or deploying Render does not replace an already-installed app binary.
5. Sign in again if needed. The app opens native SwiftUI screens. See the remaining migration list above for unavailable native actions.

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
- Finish website-linked flows, native account deletion and relevant store requirements before wider public distribution.

Windows local checks cannot verify Xcode compilation, Apple signing or iPhone behavior. No successful native build/device validation should be claimed until the macOS workflow and device checks have actually run.
