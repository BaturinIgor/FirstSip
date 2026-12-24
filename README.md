# Morgentakt

Working title. An iPhone app for people who take a levothyroxine tablet every morning: when are breakfast, coffee, calcium and iron fine? German first, then English.

It reminds and records. It never suggests or changes a dose.

## Build

```sh
cd ios
xcodegen generate
open Morgentakt.xcodeproj
```

Rules, doses and reminders are a plain Swift package: `cd ios/Core && swift test`.

CI builds the app, runs the tests, checks that every text is in German and takes screenshots on a small and a large iPhone (artifact `screens`).
