# Handoff: Filee offline Android app
_9 Dec 2026. Moving from Claude Code in VS Code to Claude Code in Android Studio._

## Where things stand
- **Branch:** `android-offline`. First commit `12b1d38`: engine, app, and plan docs. Not pushed.
- **Plan:** [../offline-android-plan.md](../offline-android-plan.md). We are early in **Phase 1** (core app). Phase 0 (measuring models on real phones) has not started and needs the user's phones.
- **The app has never been compiled.** The VS Code machine had no Android SDK. Building it in Android Studio is the first job here.
- **The engine is verified:** 30 JVM unit tests pass (`./gradlew :engine:test`, JDK 17 or newer).

## Not committed yet (commit these first)
| File | Change |
|---|---|
| `engine/.../Format.kt` and `FormatTest.kt` | Fix: `maskNumbers` missed Hindi digit words with vowel signs ("दो", "पाँच"), because combining marks are not letters. Test added. |
| `engine/build.gradle.kts` and `app/build.gradle.kts` | Replaced `jvmToolchain(17)` with Java and Kotlin target 17, so Android Studio's bundled JDK 21 can build it with no separate JDK 17. |
| `preview/` | Browser preview of the app (see below). |

There is also an untracked `.idea/` at the repo root, from an IDE. It is not ours: don't commit it, and ask the user before adding it to `.gitignore`.

## Layout
```
android/
  settings.gradle.kts, build.gradle.kts, gradle/libs.versions.toml   AGP 8.11.1, Kotlin 2.2.0, Compose BOM 2025.05.00, Gradle 8.14.3
  engine/   plain Kotlin, no Android, no AI. Unit tests read ../public/forms/*.json (the web version's real skills)
    Skill.kt     skill JSON model (kotlinx.serialization), Skills.problems() checks, matchForm()
    Format.kt    port of public/js/format.js + Aadhaar Verhoeff, PAN, maskNumbers(), validateAnswer()
    Commands.kt  parseCommand(), findFieldByText(), isChangeRequest()
    Session.kt   guided flow (Basic tier): Ask -> Confirm -> Review -> Finished
    Drawing.kt   layoutAnswers(): ticks, character cells, multi-row address, fitted text (port of render.js)
    Messages.kt  spoken and shown messages, English and Hindi
  app/      Jetpack Compose, minSdk 31, compileSdk 35, package app.filee, applicationId app.filee.offline
    FileeViewModel.kt  loads skills from assets/forms, holds the Session
    FileeApp.kt        HomeScreen, FillScreen (Ask/Confirm/Review/Finished panels), AnswerInput
    FormPreview.kt     paints layoutAnswers() on the form image (Canvas)
    Voice.kt           phone TextToSpeech + RecognizerIntent with EXTRA_PREFER_OFFLINE
    UiText.kt          button and heading words, English and Hindi
    build.gradle.kts   copySkills task: ../public/forms (*.json, *.jpg, *.png) -> generated assets/forms
  preview/  browser preview (index.html, app.js). JS port of Session, Drawing and the extra checks
```

## Rules to keep (from the plan; code enforces them)
1. The AI suggests; code checks every value (`validateAnswer`).
2. Numbers never enter any AI model. Run `maskNumbers()` on all speech before any model sees it.
3. Numbers and codes (`CONFIRM_TYPES`) are kept only after a yes. The form is final only after a yes at the review: `Session.finalValues()` throws before that.
4. **Form skills are written once**, in `public/forms/*.json`, shared with the web version. Never copy them into `android/`.
5. **No `INTERNET` permission** in the manifest until the optional online mode (plan 5.9).
6. **Keep parity with the web version.** `FormatTest` mirrors `tests/logic.test.js`. If you change shared behaviour, change both, or write the difference down. Current deliberate differences:
   - Aadhaar must start with 2 to 9 and pass the Verhoeff checksum (`errAadhaarCheck`).
   - A PIN code cannot start with 0.
   - A new `pan` field type.

## Build and test
- **Android Studio:** open the `android/` folder, wait for Gradle sync, then use Build → Assemble Project. If a JDK error appears, set Gradle JDK to `jbr-21`.
- **Engine tests:** `./gradlew :engine:test`. These need no SDK. Without an SDK, add `--configure-on-demand`.
- **Web tests (repo root):** `npm test`. These are the web version's tests and should stay green.

## Likely compile trouble in `app/` (never compiled)
- `FileeApp.kt`:
  - the `FlowRow` / `ExperimentalLayoutApi` opt-in;
  - `Card(onClick = ...)`;
  - lambdas assigned to `onClick` (`val find = { ... }`);
  - unused imports.
- `FormPreview.kt`:
  - `const val INK = 0xFF0D2A8A.toInt()`;
  - Double-to-Float conversions in `rect()`.
- `app/build.gradle.kts`: the `CopySkills` task and `androidComponents.onVariants { addGeneratedSourceDirectory }`. Gradle configured this without errors, but it has not run.
- The manifest uses the platform theme `@android:style/Theme.Material.Light.NoActionBar`. No themes.xml.

## Known gaps
- **SVG sample forms:** `bank-account` and `old-age-pension` use SVG images, which Android cannot decode, so they show the answer list without a preview. To fix, render them to PNG or draw them in code.
- **Not built:**
  - PDF and image export;
  - saved details (Keystore) and service-centre mode;
  - the model manager;
  - all on-device models: sherpa-onnx speech in and out, llama.cpp agent with grammar-constrained tool calls, vision reader.

## Next steps (agreed order)
1. Commit the pending changes above.
2. Get `:app:assembleDebug` building. Fix compile errors, then run on the user's phone or an emulator and go through the preview's "Things to try" list.
3. Finish Phase 1:
   - PDF export (android.graphics.pdf.PdfDocument, painting the same `layoutAnswers()` ops);
   - previews for the sample forms;
   - the model manager shell (download, checksum, load and unload by stage, Wi-Fi only);
   - saved details.
4. Phase 0 test harness, for when the user has phones to measure on.

## Browser preview
- A published artifact: https://claude.ai/artifact/VGPHV9Zc4pGcxpwr7bMUVJ (slug `e4e5c5ad-31ed-476d-997a-dce117789475`).
- **To republish,** use `preview/index.html` and `preview/app.js`, and map `../public/js/format.js` to `format.js` and `../public/forms/*` to `forms/*`. Only the JSON files and the two JPGs are needed.
- The preview cannot use the microphone (the page runs in a sandbox), so users type instead.

## About the user
- Mohamed Ashik S, team Token Titans. This continues their Scaler x Wispr Flow hackathon project, Filee.
- Writes short, casual messages. Wants to see things working, and prefers a link or a short checklist to long explanations.
- Commit only when asked. They asked for the first commit and said to include the plan docs.
