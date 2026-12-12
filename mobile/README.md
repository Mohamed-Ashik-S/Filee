# Fillyyy (Android app)

Flutter app for the Fillyyy voice agent. It talks to the Node server in the repo root, which keeps the Gemini key (the key is never inside the app).

## Build for a phone (works on its own, no laptop)
The phone calls Google's Gemini directly. The key is put in at build time and is never in the source:

    flutter build apk --release --dart-define-from-file=../.env
    adb install -r build/app/outputs/flutter-apk/app-release.apk

**Anyone who has the APK can dig the key out.** Do not share the APK, keep a budget cap on the key, and replace the key after the demo.

## Develop against the laptop server instead (key stays on the laptop)
Build without the define file, run `npm start` in the repo root, then `adb reverse tcp:3000 tcp:3000` and `flutter run`.

After changing `lib/agent.js` or `lib/gemini.js`, run `node tools/export-mobile-agent.js` so the app gets the same instructions and tools.

## Tests
`flutter test` checks that the Dart rules match the web version (masking, checks, confirmations, finishing).
