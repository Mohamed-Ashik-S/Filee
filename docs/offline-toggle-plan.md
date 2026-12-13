# Plan: an Online / Offline switch for Fillyyy

Written 13 Dec 2026. A plan only: no app code has changed for it yet.

## Where things stand

There are two Android apps, both Flutter, both in a folder called `mobile/` but on different branches:

| | Online (Fillyyy) | Offline (Filee offline) |
|---|---|---|
| Branch | `claude/loop-reliability` (from `finale`) | `android-offline` (from `main`, 6cc3e6e) |
| App id | `dev.tokentitans.fillyyy` | `app.filee.offline` (Kotlin package `app.filee.filee`) |
| minSdk | `flutter.minSdkVersion` | 31 (Android 12) |
| Agent | Gemini by function calling, through `agentTurn` in `lib/agent_core.dart` (key in the app, or the server) | Gemini Nano on the phone through AICore (`AiCoreBridge.kt`, `lib/agent/form_agent.dart`); without it, the guided flow in `filee_engine` |
| Listening | `speech_to_text` (and Wispr Flow) | AICore speech recognition (`SpeechBridge.kt`), `speech_to_text` as backup |
| Speaking | Gemini TTS, `flutter_tts` as backup | `flutter_tts` |
| Photo reading | Gemini (`lib/gemini.dart` readForm) | ML Kit Devanagari + Latin text recognition (`OcrBridge.kt`) and `filee_engine/form_reader.dart` |
| Extra | web form search, Fillyyy keyboard | PDF export (`lib/export/`), transliteration, the shared `filee_engine` package |
| Tests | 37 Flutter, 44 Node | 67 engine, 10 app |

A trial merge of `android-offline` into `claude/loop-reliability` gives 15 add/add conflicts (`pubspec.yaml`, `pubspec.lock`, `main.dart`, `voice.dart`, `build.gradle.kts`, `AndroidManifest.xml`, launcher icons and a few config files), and two `MainActivity.kt` files in different packages. So a git merge is not the way. Each phase below moves code across on purpose instead.

## How the mode is picked (all phases)

- A switch on the home screen: **Online / Offline**, saved on the phone.
- The app goes offline by itself, and says so in one line, when it is set to Online but:
  - it has no key and no server (`Api.direct` is false and the server can't be reached), or
  - a model call fails with a network error twice in a row.
- It never goes online by itself: someone who chose Offline stays offline.
- Offline is offered only if this phone can run it (see the Nano check below). Otherwise the switch says "Offline needs a newer phone" and stays on Online.

### The Gemini Nano check

Reuse `NanoAgent.create()` from `form_agent.dart` and the `status` method of `AiCoreBridge.kt`:
`status == "available"` and `features` contains `function_calling`. The app never downloads the model itself:
AICore does that. If the status is `downloadable`, show "Offline will be ready after Android downloads its model" and keep Online. Run the check once at start, in the background, so the first screen isn't slowed.

## Phase 1: a switch that opens the offline app (about 1 hour)

Both apps stay as they are and are installed side by side (their app ids differ). The switch in Fillyyy opens the offline app.

1. `MainActivity.kt` (Fillyyy): add `"openOffline"` to the existing `fillyyy/keyboard` channel. It calls `packageManager.getLaunchIntentForPackage("app.filee.offline")` and starts it, or returns false when it isn't installed.
2. `AndroidManifest.xml` (Fillyyy): add `<queries><package android:name="app.filee.offline"/></queries>`, or Android 11+ hides the other app.
3. `talk_screen.dart`: an Offline button in the top bar. If the call returns false, say "The offline app isn't installed on this phone".
4. Optional: the same button in the offline app, opening `dev.tokentitans.fillyyy`.

Tests: one widget test that the button calls the channel. Try it by hand with both APKs installed.
Risks: almost none. The form in progress does not carry over between the apps. APK size doesn't change.

## Phase 2: Gemini Nano as a second brain inside Fillyyy (about half a day)

Fillyyy keeps its screen, voice, photo reader and loop. Only the model behind `agentTurn` changes in Offline mode.

1. Copy `AiCoreBridge.kt` into `mobile/android/app/src/main/kotlin/dev/tokentitans/fillyyy/`, change its package, and register it in `MainActivity.kt`. Add `implementation("com.google.mlkit:genai-prompt:1.0.0")` to `build.gradle.kts`. Raise `minSdk` to 31 if the library needs it, and check that the Fillyyy keyboard still builds.
2. New `lib/nano.dart`: a `callModel` for `agentTurn`. It:
   - flattens `s.contents` into the bridge's `system` and `user` text (the last few turns only, since Nano's `tokenLimit` is small),
   - sends a short Nano prompt, not the full `config.json` instructions, which are too long for Nano. Start from `agentSystemPrompt` in `filee_engine/agent.dart`, which scored 32/34 on the offline bench,
   - passes Fillyyy's tool declarations from `config.json`, left out `find_form_online`, `set_form_language` and `request_photo` in Offline mode,
   - calls `generate` with `maxRounds: 1`, so the bridge returns the calls and Fillyyy's `runTools` runs them,
   - turns the reply into `{role: 'model', parts: [{text}, {functionCall: {name, args}}...]}`.
3. `talk_screen.dart` `runAgent()`: pick `api.agent(...)` or `nano.call(...)` from the mode. The masking of numbers stays as it is (Nano sees `<NUM_n>` tokens too).
4. In Offline mode, photos and web search show "Needs the internet" for now. Listening already works offline on most phones through `speech_to_text`. Speaking falls back to `flutter_tts`.

Tests: add Nano-shaped replies to `test/loop_test.dart` (text only, one call, a call with an unknown field, no reply) and check the loop still never ends silent. Try it by hand on the demo phone with flight mode on.
Risks: Nano follows a long tool list less well than Gemini, so wrong tool calls are more likely. The checks in `runTools` and `Session` still guard the form. A phone without Nano can't use this mode.

## Phase 3: one app, both modes in full (about 1 to 2 days)

Offline gets the offline app's photo reading, listening and PDF export too, and the separate offline app can retire.

1. Move `mobile/packages/filee_engine/` onto this branch as is (it's a plain Dart package with its own 67 tests) and add it to `pubspec.yaml` by path.
2. Move `OcrBridge.kt` and `SpeechBridge.kt` next to `AiCoreBridge.kt`. Add `com.google.mlkit:text-recognition-devanagari` and `com.google.mlkit:genai-speech-recognition`.
3. Photo reading: a `PhotoReader` interface with `GeminiReader` (today's `gemini.dart`) and `OnDeviceReader` (`upload/photo_reader.dart` + `form_reader.dart`). Both return Fillyyy's `FormDef`. Write the mapping from `filee_engine`'s `FormSkill` to `FormDef` once, with a test.
4. Listening: a `Listener` interface. Offline uses AICore speech, then `speech_to_text`, as `voice.dart` on the offline branch does.
5. PDF export: move `lib/export/` and offer it in both modes.
6. Leave out `llamadart` and the `lib/lab/` benches: they are only for experiments and would add llama.cpp's native libraries to the APK.
7. One form library: both apps read `public/forms/*.json`. Keep the offline branch's `tool/sync_forms.dart` and its `forms_in_sync_test.dart`.

Tests: all of today's tests on both sides must keep passing (37 + 67 + 10), plus mapping tests for `FormSkill` to `FormDef`.
APK size: ML Kit's Devanagari text model and the speech library make the APK bigger. Measure with `flutter build apk --analyze-size` before and after, as nobody has measured it yet. Gemini Nano itself is not in the APK: AICore keeps it.
Risks: the two apps model a form differently (`FormDef` against `FormSkill`), so step 3 is where most of the time goes. Two sets of rules (`agent_core.dart` and `filee_engine/rules.dart`) could drift, so pick one owner for each rule.

## Order and effort

| Phase | What the person sees | Effort | Risk |
|---|---|---|---|
| 1 | A switch that opens the offline app | about 1 hour | low |
| 2 | Fillyyy talks offline with Gemini Nano | about half a day | medium |
| 3 | One app, everything offline too | 1 to 2 days | medium |

Each phase works on its own, so the work can stop after any of them.
