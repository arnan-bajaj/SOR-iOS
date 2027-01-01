# SOR Team Board for iPhone

**Wrapped is hidden until it's released (1.2.0):** the two owners pick Off, So far or Overall for each season on You › Release Wrapped (`Views/ReleaseWrappedView.swift` and `Services/AppModel+WrappedRelease.swift`). It's saved in `settings/wrapped`, which the website and both apps share, so a change reaches everyone without an update. Badges count released seasons only.

**Where things stand (2026-11-25):** 1.0 was rejected under 2.1 (Information Needed: screen recording + six answers). Resubmit as 1.0.1 with the recording and the Notes in `AppStore/metadata.md`; the `reports` Firestore rule must be published first. Release is set to manual. Still to do after approval: Apple's reply to the unlisted request, then **Release This Version**, then share the link (apps.apple.com/app/id<Apple ID>) on Slack / the website. App Review signs in with **Other sign-in** (a Firebase Email/Password account approved as Viewer); keep that account until review is done for each version. Listing text, review notes and privacy/age-rating answers: `AppStore/metadata.md`. **1.0.1** (build 202611251159 or newer: report and block, Community Rules at sign-in, You › Reports for admins; Analytics bars no longer cover the names; board columns always show their tasks (paging scroll view instead of a page TabView); theme matches the iPhone by default; Create is a real tab (no glass bounce); My Work no longer shows an empty Grants column; the helper's Gemini permission card fits the half-height sheet; all-day events like competitions show on their real day, not the day before) is uploaded; submit it as a new version after 1.0 is approved.

**1.1 (2026-12-03):** You › Wrapped, native (the user asked for it in the app, not the website): Badges (`Views/BadgesView.swift`) and one Wrapped story per season (`Views/WrappedView.swift`). The numbers, the 21 badges and their bronze/silver/gold levels are a port of `mod-wrapped` in index.html (`Model/Wrapped.swift`); change both together. Tapping a badge opens its trading card, which tilts with the phone (Core Motion attitude, relative to how it was held when opened, ±30° to the edge) or a finger, on the website's spring; Reduce Motion keeps it still. Past seasons' attendance is read once per visit. You › Appearance › Look switches between Glass (default) and Liquid metal, the website's BayWay look (`Look` in `Views/Theme.swift`: pearl/graphite, solid cards with a chrome edge, the website's accent, and moving liquid metal (`LiquidMetalFill`, gradients, no shader) on the main actions (Check in, I'm here, Continue with Google), as rings round avatars, the helper and the Tasks + button, the edge of the meeting happening now, and the Home stat numbers). Switching brings a curtain up from the bottom in the new look; the screens rebuild under it, and it slides down to show You where you were (the tab and the picker kept).

**Milestones (2026-12-28):** what the Timeline's goals are made of (a step, in the code) is a milestone: `tasks/{id}.milestone`, or, on older cards, part of a goal with a start and a due date (`AppModel.isMilestone`). Goals and milestones have a project manager instead of an owner (still `assigneeUids`, so Slack and notifications reach them), are kept out of a board's columns, and sit in its first tab, Milestones (`BoardMilestones` in `Views/TimelineView.swift`). The website and SOR-Android follow the same rule; change all three together.

**Design system (2026-12-27, `Views/Theme.swift`):** spacing is an 8-point grid (`Space`), text is one scale (`.type(.display)` … `.type(.eyebrow)`: 34, 28, 22, 17, 15, 13, 12, built on the system styles so it follows the phone's text size; symbols in fixed buttons use `.glyph`), and glass has three depths (`.glass(level:)`: `sunken` inside a card, `base`, and at most one `raised` per screen). **All five tabs open the same way (1.3.0, `Views/Hero.swift`):** a full-bleed hero with the page's one headline, all in the same quiet blue light (`Brand.dusk`), then a raised card over its edge; Home's hero is a render of the robot (`RobotHero.swift`, `tools/robot-render`). The gaps are the same on every tab too: 24 between cards, 32 above a section title and 12 below it, cards in a list 8 apart, 16 inside a card, list rows 56 high. They are measured to what you see (`.optical` takes off the empty space a font keeps above and below its letters), and nothing inside a card sits further apart than the cards do. Lists look like the ones in Settings: small grey titles in line with the rows, dividers from the words. Use `HeroPage`, `TabHero`, `PageSection`, `StatStrip`, `RowGroup` and `EmptyNote` rather than a new header, list or "Nothing here" text on one page. `-bottom` (debug) opens a tab scrolled to its end, for screenshots. And `AppBackground` lights each page in the same way, with still gradients. The Android app has the same tokens in `ui/Theme.kt`; change both together.

Rules learned the hard way:
- The liquid metal ring (`LiquidMetalPill`) is the only thing that animates on its own: gradients, 30 fps, paused for Reduce Motion, only on a screen's main action. No Metal shader: this Mac has no Metal toolchain, and release builds would need it.
- Never animate or blur full-screen backgrounds (`AppBackground` in `Views/Theme.swift`): it ran the iPhone's display server out of memory (screen flash + spinner).
- Native screens don't change when the website does. A website feature change needs the matching change here and a new build.
- `WebLink` and anything used in release code must not be `#if DEBUG`-only (a TestFlight upload failed on that).
- The grant tracker was removed (Business is a normal board); don't re-add without asking.

A native SwiftUI app for the FRC 6059 team board. It reads and writes the same Firestore database as the website (https://team.systemoverload.org) and is governed by the same `firestore.rules`. Every write mirrors the website's document shapes, so the website, the Slack bot and the app stay in step.

- `project.yml`: the XcodeGen spec. Run `xcodegen generate` after adding or removing files; don't hand-edit `SOR.xcodeproj`
- `Config.xcconfig`: settings for the team account (Google URL scheme, Apple team ID)
- `SOR/Services/AppModel.swift`: sign-in, live listeners, permissions (`can.*`) and every write
- `SOR/Model/TeamCalendar.swift`: a port of the website's ICS reader. Meeting ids must match `mod-calendar` and the bot's `lib/calendar.mjs`
- `SOR/Services/DemoData.swift`: demo mode, with invented people only
- `PRIVACY.md`: the draft privacy policy

## Run it

```sh
brew install xcodegen   # once
xcodegen generate
open SOR.xcodeproj
```

- **Demo mode:** in Xcode, open Product › Scheme › Edit Scheme › Run › Arguments and add `-demo`. It uses invented data and never touches the database.
- **Without `-demo`:** the app runs on the **live** database, like localhost:5173.

## One-time setup

1. **Register the iOS app in Firebase.** In the Firebase console for project `frc6059-9e793`, go to Project settings › Add app › iOS, with bundle ID `org.systemoverload.team`. Download `GoogleService-Info.plist` into `SOR/`. It holds public client config, not a secret. If the file has no `CLIENT_ID`, check that Google is enabled under Authentication › Sign-in method, then download the file again.
2. **Set up Google sign-in.** Copy the plist's `REVERSED_CLIENT_ID` into `GOOGLE_REVERSED_CLIENT_ID` in `Config.xcconfig`.
3. **Signing.** Set `DEVELOPMENT_TEAM` in `Config.xcconfig` to the team ID of the account that will publish the app. The account owner adds you in App Store Connect › Users and Access (App Manager or Admin).
4. Run `xcodegen generate` again, then build.

## Test installs and releases

- `./dev-install.sh`: a 7-day test copy on your plugged-in iPhone, signed with your free Personal Team (bundle `org.systemoverload.team.dev`; no push, universal links or live widget).
- `./release.sh`: archive, cloud-sign with the App Store Connect API key (`~/.appstoreconnect/private_keys/`, never in the repo) and upload to TestFlight. The Apple account is an Individual membership, so this is the only way builds get signed from this Mac.
- `tools/testflight.rb`: lists the TestFlight builds and expires a version's (GitHub › Actions › TestFlight builds › Run workflow).
- `tools/design-audit.py`: lists any gap off the 8-point grid and any text off the type scale. Run it after changing a screen.
- `tools/plan-test/run.sh`: checks the Timeline's plan (`SeasonPlan.swift`) against the website's own answers. Run it after changing either.
- `tools/make-icon.py`: draws the app icon for both apps: light, dark and tinted (`python3 tools/make-icon.py ../SOR-Android`). The Home Screen picks by the phone's theme; the App Store shows the dark one, which is why every size is listed in `AppIcon.appiconset`.

### TestFlight from GitHub

`.github/workflows/ios.yml` builds the app on GitHub's Macs, so a release doesn't need yours. Every push is compiled and checked. A push to `main` that changes the app also uploads it to TestFlight by itself once the checks pass, so only merge what testers should get.

Once, on github.com: Settings › Environments › New environment, named `testflight`. Limit deployment branches to `main`, leave Required reviewers off (on, every upload waits for an approval), and add two environment secrets: `ASC_KEY_ID` (the key's 10 characters) and `ASC_KEY` (all the text in its `.p8` file). The key is a Team Key from App Store Connect › Users and Access › Integrations, with the Admin role: Apple needs that to sign in the cloud. This repo is public, so the key only ever goes there.

## Push, links, check-in, widget

- Push: the app saves each phone's FCM token to `pushTokens/{token}` (rules: you write your own, nobody reads). The Slack bot sends them (`slack-bot/lib/push.mjs` on the `slack-bot-server` branch). What people turned off: `users/{uid}.push.<kind>`; kinds match `PushKind`. Apple needs the team's APNs key uploaded in Firebase › Project settings › Cloud Messaging.
- Universal links: `applinks:team.systemoverload.org`; the site server serves `/.well-known/apple-app-site-association` (task, action, signups, checkin, agendas).
- QR check-in: VisionKit scanner → the same `checkins` + `attendance` batch as the website (`checkIn(code:)`).
- Widget: the app writes `WidgetSnapshot` to a shared keychain group (`<team>.org.systemoverload.team.shared`); the widget only reads it. Not an App Group: on the Individual account those can only be registered by the account holder.

## Before the App Store

- The website's `/privacy` page and the rules that let people delete their own `users`/`userDetails` documents must be live (both are in the SOR.github.io changes from 2026-11-24).
- Website pages inside the app sign in with `window.sorAppToken` (see `WebPageView.swift` and `onAuth` in index.html). Debug runs can use `-site http://localhost:5173`, `-tab meetings`, `-page signups`, `-openWeb analytics`.
- App Review needs a Google test account that a Board member has approved, as a viewer or member.
- Choose unlisted distribution: submit normally, then request it at developer.apple.com/contact/request/unlisted-app.
