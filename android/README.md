# Filee offline (Android)

The Android app from [offline-android-plan.md](../offline-android-plan.md). It fills a form by voice or typing, with no internet.

## What is here

| Module | What it is | Plan section |
|---|---|---|
| `engine/` | Plain Kotlin, no Android and no AI. Validators, Hindi and English number and date parsing, masking of spoken numbers, voice commands, form-skill loading and checks, form drawing layout, and the guided-flow `Session`. | 4, 5.7, 7 |
| `app/` | Jetpack Compose app. Home screen with the form library, a guided flow (Basic tier) with typing, phone speech-to-text and phone voices, a live form preview, and a review step. | 4, Phase 1 |

**Written once:** the app reads the same form skills as the web version. At build time the `copySkills` task copies `../public/forms/*.json` and the form images into the app's assets. The engine tests read the same files.

**Rules enforced by code:**
- Numbers and codes need a yes to the read-back.
- Nothing is final without a yes at the review (`Session.finalValues()` throws otherwise).
- `maskNumbers()` removes any run of 4 or more digits, written or spoken, before text may reach a model.

The manifest has no `INTERNET` permission.

### Differences from the web version
These follow the offline plan:
- **Aadhaar:** must start with 2 to 9 and pass the Verhoeff checksum (new message `errAadhaarCheck`).
- **PIN codes:** cannot start with 0.
- **New field type `pan`:** a PAN number, read back like the other codes.
- **Sample forms:** `bank-account` and `old-age-pension` have SVG images, which Android cannot decode. The app shows the answer list for them, not a preview. The two real forms (JPG) get a full preview.

## Build and test

You need JDK 17. The engine tests do not need the Android SDK:

```
cd android
./gradlew --configure-on-demand :engine:test
```

To build the app, open `android/` in Android Studio, which brings the SDK (compileSdk 35), or set `sdk.dir` in `local.properties`. Then run:

```
./gradlew :app:assembleDebug
```

## Not built yet
These are in the plan's order:
- **Phase 0 benchmarks** on real phones: speech-to-text, agent, vision, voices, RAM and heat.
- **Model manager** and on-device models (Phase 2): sherpa-onnx speech in and out, llama.cpp agent with grammar-constrained tool calls.
- **PDF and image export**, saved details (Keystore), service-centre mode.
- **New forms from a photo** (Phase 3).
