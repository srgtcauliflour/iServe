# iServe — UI Redesign Handoff

Last updated: 2026-12-18

## Goal
Deliver a professional, prestigious, accessible SwiftUI interface while preserving the project's existing secure, foreground-only server architecture and workflows.

## Implemented on `design/premium-dashboard-2026`
- Replaced the conventional top-of-list overview with a premium dark gradient status hero.
- Added an immediately recognisable online/offline state indicator, with a distinct starting state.
- Elevated Start/Stop Server into full-width primary actions; disabled start remains tied to coordinator readiness.
- Added two compact live metric cards (request count and transferred bytes), rendered only for running sessions.
- Reorganised the dashboard into status → controls → live metrics → shared folder → connections → additional mounts → activity/diagnostics.
- Added consistent section icons, letterspaced eyebrow headings, midnight/navy palette, mint accents and compact toolbar status.
- Retained folder import/recovery, additional mounts, security/profile/PHP controls, address copy, in-app preview, Bonjour, QR, logs and diagnostics unchanged.
- Refined the embedded site-preview sheet with an explicit local endpoint strip and coordinated dark tint.
- Added a scannable white quiet-zone presentation around QR codes without changing QR encoding or generation.
- Kept SwiftUI-generated decoration rather than embedding generated marketing mockups into a functioning interface.

## Higgsfield art direction
A portrait visual concept was generated on 2026-12-18 with Higgsfield (Seedream 5.5). Reference image: https://d8j0ntlcm91z4.cloudfront.net/user_3NdD6QSstcJMm9NeoVBlWFQu7F8/hf_20261218_052527_1aaabc43-23c9-4b6f-b026-5cb5ca08a689.png . This is a design reference only, **not** a bundled production asset. Production assets must be licensed, optimised, shipped locally, and verified in Xcode.

## GitHub Actions tester build
- `.github/workflows/ios.yml` now includes an `unsigned-ipa` job on pull requests, gated behind the iPhone/iPad test job. It compiles the iPhoneOS Release app with code signing disabled and packages `Payload/iServe.app` as `iServe-unsigned-testing.ipa`.
- When CI succeeds, download the `iServe-unsigned-testing-ipa` artifact from the Actions run, unzip the workflow artifact, then sign/install the IPA with a compatible iOS signing tool and your own credentials. The unsigned IPA cannot be installed without signing.
- The existing manual signed-IPA workflow remains unchanged and still requires GitHub secrets for a distribution certificate and provisioning profile. Do not publish the unsigned artifact as a signed release.
- The workflow is committed but success and artifact availability must be verified from the run, not assumed.

## Validation
- Code was committed via GitHub's connected repository API.
- No local macOS/Xcode toolchain is available in this environment, so build and actual iPhone/iPad visual acceptance remain unverified until GitHub Actions reports.
- Test portrait and landscape on an iPhone and iPad, Dynamic Type accessibility sizes, VoiceOver navigation, running vs stopped state, and both regular/PHP targets.
- Check `.listSectionSpacing` and toolbar APIs against the deployment floor (iOS 17), plus colour contrast and copy behavior.

## Next visual milestones
1. Build/CI feedback; fix SwiftUI/compiler or packaging issues; download the unsigned IPA artifact.
2. Audit real-device screenshots for scroll density, accessible contrast, iPad width and small-screen truncation.
3. Custom iServe icon and cohesive visual assets. Higgsfield concept artwork is exploratory, not included in the app target.
4. Refine connection QR/preview surfaces and request activity as polished native sheets.
5. Update outdated README milestone claims after verifying what is shipped, independently from this UI-only PR.

## Non-goals
No server protocol, PHP runtime, security, filesystem resolver or lifecycle changes in this visual-only iteration.
