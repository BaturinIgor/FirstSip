# Notes for App Review (draft)

- No account or sign-in. All data stays on the device (SwiftData, no iCloud, no network calls of our own). No analytics SDK.
- The app is a reminder and diary. It does not diagnose, does not calculate or suggest doses and does not interpret lab values. Waiting times are quoted from official patient texts; sources are listed in Plan > Sources (fachinfo.de, FDA label, NHS, emc).
- Notifications are requested only when the user turns a reminder on (onboarding switch or Plan > Reminders).
- The paywall opens only when the user taps a Plus feature (History > "Everything on one timeline", "Week at a glance", "Report with charts") or Plan > Morgentakt Plus.
- To see the main flow: finish the one-page setup with any dose (for example 75), tap "Taken now". The two lanes fill over 30 minutes; the Lock Screen shows a Live Activity.
- Health data is not used for advertising or data mining (Guideline 5.1.3).
