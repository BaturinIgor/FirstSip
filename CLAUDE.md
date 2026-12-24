# First Sip (working title)

iPhone app for people who take a levothyroxine tablet every morning. The Morning screen answers one question: what can I have now? First market: Germany. Read `docs/lessons.md` before changing anything.

- SwiftUI, SwiftData, iOS 17+, iPhone only. XcodeGen (`ios/project.yml`); the `.xcodeproj` is never committed.
- Logic without UI lives in `ios/Core` (package `MorningCore`, Foundation only) and is covered by tests that also run on Linux.

## Medical rules

- Every number about taking the tablet comes from `LeafletRules`, with its source. Countries differ. A rule the source does not state stays nil, and the app says so. Never copy a number from one country to another.
- The app never suggests, works out or changes a dose, and never calls a lab result good or bad. It shows the lab's own unit and range and never converts units.
- What the user's own doctor or pharmacist said comes first: every wait can be changed.

## Data

- User data is never lost: soft delete (`deletedAt`), additive model changes only, every property optional or defaulted, nothing unique, no relationships (CloudKit needs this).
- If the store can't be opened, show an error and write nothing. Never delete or recreate it.
- Store times as timestamps, never as counters.
- Doses, times and lab values never go to analytics, logs or a server.

## Text and layout

- UI text is English literals, translated in `ios/Shared/Localizable.xcstrings`. CI fails when a German text is missing. No ternary of string literals inside `Text(…)`.
- No red, no "overdue", no streaks, no guilt.
- System text styles only (Dynamic Type), nothing under 12 pt, no "…", 16 pt margins, 44 pt touch targets, monospaced digits for timers.
- Every screen is checked in CI screenshots: small and large iPhone, German and English, light and dark, large text.
- Ask for notification permission only when the user turns a reminder on. No paywall at launch or in onboarding.
- Screens and wording must stay different from Dawnwell and the iron app (App Review Guideline 4.3).
