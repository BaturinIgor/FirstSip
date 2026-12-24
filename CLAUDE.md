# Morgentakt (working title, repository still named FirstSip)

iPhone app for people who take a levothyroxine tablet every morning. The Today screen answers one question: what can I have now? First market: Germany. Read `docs/lessons.md` and `docs/decisions.md` before changing anything.

- SwiftUI, SwiftData, iOS 17+, iPhone only. XcodeGen (`ios/project.yml`); the `.xcodeproj` is never committed.
- Folders: `ios/App` (app), `ios/Widgets` (widgets, Live Activity), `ios/Shared` (both), `ios/Core` (logic).
- Logic without UI lives in `ios/Core` (package `MorningCore`, Foundation only) and is covered by tests that also run on Linux.

## Medical rules

- Every number about taking the tablet comes from `LeafletRules`, with its source. Countries differ. A rule the source does not state stays nil, and the app says so. Never copy a number from one country to another.
- The app never suggests, works out or changes a dose, and never calls a lab result good or bad. It shows the lab's own unit and range and never converts units.
- What the user's own doctor or pharmacist said comes first: every wait can be changed.

## Data

- User data is never lost: soft delete (`deletedAt`), additive model changes only, every property optional or defaulted, nothing unique, no relationships (CloudKit needs this).
- If the store can't be opened, show an error and write nothing. Never delete or recreate it.
- Store times as timestamps, never as counters.
- Doses, times and lab values never go to analytics, logs or a server. Version 1 has no analytics, no account and no iCloud at all (App Review 5.1.3); the user's copy is the backup file.
- Widgets read a small copy from the shared keychain group (`WidgetSnapshot`): times and amounts only.

## Text and layout

- UI text is English literals. German lives in `ios/Localization/de.json` and is the reference; French, Spanish and Dutch sit beside it with the same keys (`fr.json`, `es.json`, `nl.json`); `python3 ios/scripts/make_strings.py` writes `ios/Shared/Localizable.xcstrings`, `python3 ios/scripts/check_strings.py` checks it. Use only the call forms the check script knows (`Text("…")`, `Label("…"`, `Button("…"`, `String(localized: "…")` and the others in its list); anything else gets `Text(verbatim:)`.
- German is neutral or formal (Sie). Lock Screen, widgets and notifications never name the medicine. CI fails when a German text is missing. No ternary of string literals inside `Text(…)`.
- No red, no "overdue", no streaks, no guilt.
- System text styles only (Dynamic Type), nothing under 12 pt, no "…", 16 pt margins, 44 pt touch targets, monospaced digits for timers.
- Every screen is checked in CI screenshots: small and large iPhone, German and English, light and dark, large text.
- Ask for notification permission only when the user turns a reminder on. No paywall at launch or in onboarding.
- Free forever: reminders, timers, widgets, doses, lab values, stock, daily note, plain PDF, backup. Plus: full timeline, report with charts, week view. Never move a free feature behind Plus.
- Answers about gaps quote the official text and the user's own time. Never "yes", "safe" or "fine".
- Screens and wording must stay different from Dawnwell and the iron app (App Review Guideline 4.3).
