# Fillyyy (Android app)

Flutter app for the Fillyyy voice agent. It talks to the Node server in the repo root, which keeps the Gemini key (the key is never inside the app).

## Run on a phone over USB
1. Start the server in the repo root: `npm start` (needs `GEMINI_API_KEY` in `.env`).
2. Phone: Developer options on, USB debugging on, connect the cable.
3. Let the phone reach the laptop's server: `adb reverse tcp:3000 tcp:3000`
4. In `mobile/`: `flutter run` (or `flutter build apk --debug` and `adb install -r build/app/outputs/flutter-apk/app-debug.apk`).

Another server address: `flutter run --dart-define=API_BASE=https://your-server`

## Tests
`flutter test` checks that the Dart rules match the web version (masking, checks, confirmations, finishing).
