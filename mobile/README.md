# Filly (Android app)

Flutter app for the Filly voice agent (the code and app id still say "fillyyy"). How to install, set up Wispr Flow and use it: see the [main README](../README.md#android-app-filly).

The app either calls Gemini directly (key built in at build time, or typed in on the phone) or, during development, goes through the Node server in the repo root, which keeps the key.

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
