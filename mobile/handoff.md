# Handoff: Filee offline, Flutter app
_10 Dec 2026. The stack changed from Kotlin to **Flutter + llama.cpp**. This replaces `../android/handoff.md`._

## Where things stand
- **Branch:** `android-offline`. The Flutter app is in `mobile/`.
- **Old Kotlin app:** it's in `../android/`, in commit `12b1d38`. It is superseded, and the user decides whether to delete it.
- **Plan:** [../offline-android-plan.md](../offline-android-plan.md), now saying Flutter + llama.cpp. We are early in **Phase 1** (core app). Phase 0 (measuring models on real phones) has not started.

**Verified** (Flutter 3.50.2, Dart 3.14):
- `dart test` in `packages/filee_engine`: all 30 tests pass.
- `flutter analyze`: no issues, for the app and the engine.
- `assets/forms/` is byte-identical to `public/forms`.

**Also verified** (10 Dec, on the user's machine, Flutter installed at `C:\dev\flutter`; Smart App Control turned off by the user):
- `flutter test`: all 3 app tests pass.
- `flutter build apk --debug` builds.
- The app is installed and launched on the user's phone (CPH2767, Android 17 / API 37). Nobody has tried it by hand yet.

**Warning to fix later:** the build says `flutter_tts` applies the Kotlin Gradle Plugin, and future Flutter versions will refuse to build such plugins. Upgrade `flutter_tts` when a version with built-in Kotlin support is out, or replace it.

## Layout
```
mobile/
  packages/filee_engine/        pure Dart. Port of the Kotlin engine, which was a port of public/js/format.js
    lib/src/skill.dart          FormSkill, SkillField, FormBox, Bilingual, ChoiceOption, Derive, Skills.problems(), matchForm()
    lib/src/format.dart         validateAnswer() -> Ok/Bad, digitsFrom, parseDate, amountInWords, Aadhaar Verhoeff, PAN, maskNumbers()
    lib/src/commands.dart       parseCommand() -> Command, findFieldByText(), isChangeRequest()
    lib/src/session.dart        Session: Ask -> Confirm -> Review -> Finished. Turn(prompt, notice)
    lib/src/drawing.dart        layoutAnswers() -> EraseOp, TickOp, CellsOp, FittedOp
    lib/src/messages.dart       spoken and shown messages, English and Hindi
    test/                       format, skill, session and drawing tests. They read ../../../public/forms
  lib/
    main.dart                   FileeApp: MaterialApp + ListenableBuilder on FileeState
    app_state.dart              FileeState (ChangeNotifier): forms from assets, form images (ui.Image), lang, session, turn
    voice.dart                  Voice: flutter_tts + speech_to_text (onDevice: true)
    ui_text.dart                button and heading words, English and Hindi
    screens/home_screen.dart    search (matchForm) + library list + LangButton
    screens/fill_screen.dart    preview + Ask/Confirm/Review/Finished panels + AnswerInput (type, send, mic)
    widgets/form_preview.dart   CustomPainter for layoutAnswers() on the form picture; tap = full screen, zoomable
  test/app_test.dart            fills the AU slip by typing through the real screens (FakeVoice)
  test/forms_in_sync_test.dart  assets/forms must equal public/forms
  tool/sync_forms.dart          copies public/forms -> assets/forms
```

## Rules to keep (from the plan; code enforces them)
1. The AI suggests; code checks every value (`validateAnswer`).
2. Numbers never enter any AI model. Run `maskNumbers()` on every piece of speech before the llama.cpp agent sees it.
3. Numbers and codes (`confirmTypes`) are kept only after a yes. The form is final only after a yes at the review: `Session.finalValues()` throws before that.
4. The agent will drive the same `Session` through tools. It never writes answers directly.
5. Skills are written once, in `../public/forms`. Never edit `assets/forms/`.
6. No INTERNET permission in the release Android manifest. Flutter's debug and profile manifests have it only for hot reload.
7. **Keep parity with the web version** (`../tests/logic.test.js`). Current deliberate differences:
   - Aadhaar must start with 2 to 9 and pass the Verhoeff checksum (`errAadhaarCheck`).
   - A PIN code cannot start with 0.
   - A new `pan` field type.

## Build and test
```
cd mobile
flutter pub get
flutter test                                   # widget tests: run these first, never run yet
flutter run                                    # phone (USB debugging) or emulator
cd packages/filee_engine && dart test          # engine
```
- **Windows Smart App Control:** if it blocks `impellerc.exe` or `flutter_tester.exe`, the user must allow the Flutter SDK folder. Do not try to get around the policy.
- **Material:** import it from `package:material_ui/material_ui.dart`. In Flutter 3.47+, `flutter/material.dart` is deprecated.

## Known gaps
- **SVG sample forms:** `bank-account` and `old-age-pension` have SVG images and show the answer list without a picture. To fix, add PNGs, or use flutter_svg.
- **Not built:**
  - PDF export (paint the same `layoutAnswers()` ops);
  - saved details (flutter_secure_storage / Keystore) and service-centre mode;
  - the model manager;
  - llama.cpp (Phase 2) and the speech models;
  - reading new forms from a photo (Phase 3).

## Next steps
1. On the user's machine:
   - run `flutter test` and fix any failures;
   - run `flutter run` on a phone and go through the checklist in the browser preview, "Things to try".
2. **Phase 1:**
   - PDF export;
   - sample-form pictures;
   - saved details;
   - the model manager shell (download, checksum, load and unload by stage, Wi-Fi only).
3. **Phase 2 groundwork:**
   - pick the llama.cpp Dart binding;
   - define the agent's tools over `Session`;
   - wire up a GBNF grammar;
   - run a 4-bit Qwen3-4B or Gemma 3n on the user's phone.

## Browser preview
- URL: https://claude.ai/artifact/VGPHV9Zc4pGcxpwr7bMUVJ (slug `e4e5c5ad-31ed-476d-997a-dce117789475`).
- It shows the same flow, built from `../android/preview/` plus `public/js/format.js` and `public/forms`. It doesn't depend on Kotlin or Flutter.

## About the user
- Mohamed Ashik S, team Token Titans, continuing the hackathon project Filee.
- Writes short, casual messages. Wants to see things working. Prefers a link or a checklist to long explanations.
- Commit only when asked.
