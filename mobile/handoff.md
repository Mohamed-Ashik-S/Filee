# Handoff: Filee offline, Flutter app
_10 Dec 2026. The stack changed from Kotlin to **Flutter + llama.cpp**. This replaces `../android/handoff.md`._

## Where things stand
- **Branch:** `android-offline`. The Flutter app is in `mobile/`.
- **Old Kotlin app:** it's in `../android/`, in commit `12b1d38`. It is superseded, and the user decides whether to delete it.
- **Plan:** [../offline-android-plan.md](../offline-android-plan.md). It records the agent decision: Gemini Nano through AICore where available, llama.cpp elsewhere.
- **Now:**
  - The fill screen talks to **Gemini Nano** on the user's phone; see "The agent in the app" below.
  - Without AICore, the app uses the guided flow (fixed questions).
  - The user tried it by voice on 10 Dec. Speed: "great".

**Verified** (Flutter 3.50.2, Dart 3.14):
- `dart test` in `packages/filee_engine`: all 43 tests pass.
- `flutter test`: all 5 app tests pass. Two use a fake agent: one sentence filling two fields, and changes at the review.
- `flutter analyze`: no issues, for the app and the engine.
- `assets/forms/` is byte-identical to `public/forms`.

**Also verified** (10 Dec, on the user's machine, Flutter installed at `C:\dev\flutter`; Smart App Control turned off by the user):
- `flutter build apk --debug` builds.
- The app is installed on the user's phone and the user tried it: it works. The phone is a OnePlus 15R (CPH2767): Snapdragon SM8845, 12 GB RAM, Android 17 / API 37, adb serial `3C15CJ00RGC00000`.

## The agent in the app (10 Dec)
- **Code**:
  - `lib/agent/form_agent.dart`: `FormAgent`, and `NanoAgent`, which is the bridge to AICore (function calling, up to 4 rounds per sentence).
  - `FileeState.answer()` in `lib/app_state.dart`.
  - `Session.applyAgent()` in the engine.
  - `FILEE_AGENT` lines in logcat show each exchange, with numbers masked.
- **Routing**:
  - Free speech at an Ask or Review turn goes to the agent.
  - Commands (repeat, back, skip, yes...) and the yes / no to a read-back always go to code.
  - If the agent throws an error, the guided flow takes the answer.
- **Rules kept, and tested**:
  - Numbers are masked before the model sees them.
  - Every value is checked by `validateAnswer`.
  - Each number the agent fills is read back for a yes, one after another.
  - The next question is the first open field.
  - Finishing needs the review.
- **At the review**:
  - "change X" with no value: code opens that question.
  - A number but no change: one retry with the hint that it is a change.
  - If the agent does nothing, its words are not relayed, because a "yes" at the review finishes the form. The review shows again with the change hint.
- **Help on a field without help text:** the app asks Nano for one or two sentences about that field. Nano sees only the field, never an answer.
- **Spoken replies:** the app speaks its own messages. The model's text is spoken only when it took no action, for example an off-topic answer, with number tokens put back.
- **Latest bench, 45 cases** (`bench/agent-nano4fast-tools-45cases-2026-12-10.json`): **43/45, median 1.34 s, p90 1.75 s.** When the model puts several number tokens in one value (a self-correction such as "5000 actually 25000"), code keeps the last one (`lastNumberToken`).
  - `unknown-hinglish` fails: Nano says the right thing but does not mark the field.
  - `review-change-hi` fails: Nano wrote "Ajmer" in English letters, while the test wants Devanagari.
- **Still weak**:
  - Hinglish corrections at the review without the word "change". These are safe: the user gets the change hint.
  - Place names can still be misheard (no engine got "Tiruchirappalli").

## Voice in: AICore speech (10 Dec)
- **Speech lab** (lab screen, speaking-person icon; `lib/lab/speech_lab.dart`, `speech_score.dart`, `SpeechBridge.kt`): the user records 20 English and Hinglish sentences once (private folder `files/speech`), and every engine hears the same recordings. Scored by the keywords the form needs, plus word error rate. `FILEE_BENCH=speech` runs it on start.
- **Result on the OnePlus 15R** (`bench/speech-oneplus15r.json`, one speaker):
  - AICore advanced en-IN: English 7/10, Hinglish **10/10**, word errors 21% / 16%.
  - The phone's recognizer en-IN (what the app used): English **8/10**, Hinglish 7/10, word errors 28% / 31%. It got Hinglish numbers wrong ("3000" heard as 35000; an account number lost a digit).
  - The phone's Hindi recognizer (hi-IN) is not installed on this phone: error 13.
  - AICore basic mode writes Hinglish as nonsense; ruled out.
  - AICore failed with UNKNOWN on the IFSC sentence (7.6 s, spelled letters), in both modes.
- **Adopted** (measured better, by the user's rule): `Voice.listen` uses AICore advanced live from the mic (`listen` in `SpeechBridge.kt`, en-IN or hi-IN). One mic capture feeds AICore and is kept. If AICore fails, the phone's on-device recognizer hears the same audio, so the user need not repeat. It ends 1.2 s after speech, on stop, after 8 s of nothing, or after 20 s. Words heard so far show under the mic button. Phones without AICore speech use speech_to_text as before. The log line is `FILEE_VOICE <engine> "<words>"`.
- **Live test by the user (10 Dec):** felt good, no issues. AICore handled every answer; the fallback was not needed.

## English letters for Devanagari answers (10 Dec)
- **Why:** AICore speech writes Hindi (and some Hinglish) in Devanagari, so a branch was saved as "इंपाल". Our forms are in English block letters.
- **Code converter** `toLatin` (engine `translit.dart`): letter by letter, drops the silent "a", n before p/b/m becomes m, सिंह -> singh. `validateAnswer` applies it to `name` and `text` answers, so nothing Devanagari reaches an English form, on any phone.
- **Gemini Nano** (`lib/agent/nano_latin.dart`) knows the usual spellings (लखनऊ -> Lucknow, मेन रोड -> Main Road, एसबीआई -> SBI). It sometimes loses letters from a name (आशिक -> "Aak", इबोम्चा -> "Ibama", तिरुचिरापल्ली -> "Trichy"). `pickLatin` keeps Nano's answer only if no word is much shorter than the code's (short capitals like SBI allowed).
- **Bench** (lab screen, "Code converter vs Gemini Nano"; `FILEE_BENCH=translit`; `bench/translit-oneplus15r.json`), 46 names and places: code 33/46, Nano 42/46, **Nano with the check 45/46**, Nano median 0.18 s. Caveat: the check was written after seeing Nano's misses on this same set; a fresh set would be a fairer test.
- **In the app** (`FileeState._latin`): `set_field` values for name and text fields, and plain answers to a name or text question, go through Nano plus the check when the phone has AICore, else the code converter. Text with digits never goes to the model.
- **Agent bench after this:** 44/45 (`bench/agent-nano4fast-tools-45cases-latin.json`). The eval now compares values the way the form keeps them, so "Ajmer" for "अजमेर" passes. Still failing: `unknown-hinglish`.

## PDF export (10 Dec)
- On the finished screen, **Save or share as PDF** makes the PDF on the phone and opens the share sheet (save to Files, print, WhatsApp). `share_plus` is the only new package.
- Page 1: the form picture with the answers, drawn by the same `FormPainter` as the screen, at up to 2400 px (sideways A4 for a wide form). Then the numbered answer list, what to do by hand, what is still to find, the date and "check every answer before you sign". Pages are drawn by Flutter, so Hindi is shaped correctly.
- `lib/export/pdf_writer.dart` is our own small PDF writer (one zlib-compressed picture per page; no PDF library). `lib/export/form_pdf.dart` draws the pages. Only the latest export is kept, in the app's cache folder.
- On the OnePlus 15R: 80 to 280 ms per PDF, 75 to 620 KB. `FILEE_BENCH=pdf` (`lib/lab/pdf_check.dart`) exports every form with sample answers in both languages into the bench folder, to look at from the computer.
- **Checked by the user on the phone (10 Dec):** saving and sharing work.

## Phase 0: agent bench (llama.cpp through `llamadart` 0.26.2)
- **Engine side**:
  - `packages/filee_engine/lib/src/agent.dart`: tools, the reply JSON schema, the system prompt, `maskNumberTokens()` (numbers become `<NUM_1>`, and the originals stay on the phone) and `parseAgentReply()`.
  - `agent_eval.dart`: 34 cases in Hindi, English and Hinglish, and `scoreCase()`, which checks values with `validateAnswer`.
- **App side**:
  - `lib/lab/agent_bench.dart` runs the cases with JSON-schema constrained output, `enableThinking: false`, temp 0.
  - `lib/lab/lab_screen.dart` shows the results.
  - The lab is the flask icon on the home screen (debug builds, or `--dart-define=FILEE_LAB=true`).
  - Auto-run: `flutter run -d 3C15CJ00RGC00000 --dart-define=FILEE_BENCH=first` (or a model file name). Logcat lines start with `FILEE_BENCH`.
  - Results are JSON in `/sdcard/Android/data/app.filee.offline/files/bench/`.
- **Putting a model on the phone.** A file that adb pushes into `Android/data/...` belongs to the shell user, so the app can't read it. llama.cpp then reports "not GGUF". Use the app's private folder instead:
  ```
  adb push x.gguf /data/local/tmp/ && adb shell chmod 644 /data/local/tmp/x.gguf
  adb shell run-as app.filee.offline sh -c "mkdir -p files/models && cp /data/local/tmp/x.gguf files/models/"
  ```
  Reinstalling the app (`flutter install` uninstalls first) deletes `files/models`, so copy the model again afterwards. `flutter run` keeps it.
- **Qwen3-4B-Instruct-2507 Q4_K_M, GPU (Vulkan) on, 10 Dec:**

  | Measure | Result | Target |
  |---|---|---|
  | Correct | **31/34 (91%)** | at least 90% |
  | Median reply | 18.9 s | about 3 s |
  | p90 | 52.7 s | |
  | Load | 16 s | |
  | Peak memory | 3.8 GB | |

  **The speed figures are not reliable.** The screen was off for most of the run, and a 4.5 GB `adb push` ran during it. The clean cases took 3.6 to 4.8 s, at about 13 tok/s decode. The prompt is about 520 tokens, or about 780 for the pension form. The throttled cases decoded at 1 to 2 tok/s.
- **The 3 failures:**
  - `several-en`: "name + amount" filled only the name.
  - `fill-anything`: it invented "Mumbai" for the branch.
  - `half`: it filled "umm my name is...".
- **Things to change, from the results:**
  - The model sometimes writes a long text into `value` for `explain_field`. Make `value` empty for every tool except `set_field`/`set_language`.
  - The model puts `<NUM_1>` into `say`, so `say` must be unmasked too.
- **Gemini Nano through AICore. Result, 10 Dec: this is the agent to use on phones that have AICore.**
  - **The phone**:
    - AICore is installed, the bootloader is locked, and the phone's default model is `nano-v4-fast`.
    - It has a 16,384-token limit and these features: system_prompt, thinking, prefix_caching, structured_output, function_calling.
  - **Code**:
    - `android/app/src/main/kotlin/app/filee/filee/AiCoreBridge.kt` is the Flutter channel `filee/aicore`. Its methods are status, download, warmup and generate (system, user, temperature, topK, maxTokens, tools).
    - It uses `com.google.mlkit:genai-prompt:1.0.0`. We read its API from the library's own classes with `javap`.
    - The dynamic response schema is not public, but function declarations are.
    - Dart side: `NanoRun` in `lib/lab/agent_bench.dart`; `agentFunctionDeclarations()`, `replyFromCalls()` and `agentSystemPrompt(toolCalling: true)` in the engine.
  - **Running the bench**:
    - In the lab, use the Nano card's JSON or Tools buttons.
    - From the computer: `flutter build apk --debug --dart-define=FILEE_BENCH=nano-stable-tools`, then `adb install -r` and launch, then read the `FILEE_BENCH` lines in logcat.
    - Other names follow the pattern `nano-<stable|preview>-<json|tools>`.
    - `flutter run` once left the old build on the phone, so install the APK with adb instead.
  - **Results** (screen on, files in `bench/`):

    | Run | Correct | Median | p90 | App memory |
    |---|---|---|---|---|
    | Nano 4 Fast, **function calling** | **31/34 (91%)** | **0.77 s** | 0.91 s | 0.5 GB |
    | Nano 4 Fast, JSON in the reply | 22/34 (65%) | 1.26 s | 1.48 s | 0.5 GB |

  - **JSON mode** fails mostly on format: it puts `"say"` inside the actions array, or answers in plain text when no action is needed.
  - **Function-calling mode** fails on 3 cases:
    - several fields in one sentence (`several-en`, `several-mn`), where it makes only one call;
    - `explain-ifsc`, where it explained in text without calling `explain_field`.
  - When Nano calls a function, its text is empty, so the app must speak its own messages (it already has them in `messages.dart`).
  - In JSON mode, Nano wrote romanised Hindi once (`lang-hi`), and once said a field id (`bank_account`) out loud.
- **Decision proposed to the user**:
  - Nano with function calling is the agent on AICore phones.
  - Qwen3-4B through llama.cpp is the fallback for other phones.
  - The rules stay: masking, code checks, and a yes before anything is final.
- **Gemma 3n E4B Q4_K_M** (4.5 GB) is in `/data/local/tmp` on the phone, not run yet. Both GGUFs are also in the session scratchpad, which may be cleared. Download them from:
  - `https://huggingface.co/unsloth/Qwen3-4B-Instruct-2507-GGUF/resolve/main/Qwen3-4B-Instruct-2507-Q4_K_M.gguf`
  - `https://huggingface.co/unsloth/gemma-3n-E4B-it-GGUF/resolve/main/gemma-3n-E4B-it-Q4_K_M.gguf`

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
    voice.dart                  Voice: AICore speech (live, via filee/speech) or speech_to_text; flutter_tts to speak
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
flutter test                                   # widget tests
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
  - the llama.cpp agent for phones without AICore, and the speech models;
  - reading new forms from a photo (Phase 3).

## Next steps
1. **Rule from the user:** use an AICore feature only when it measures better than what we have, on the same tests.
2. **Phase 0, continued:**
   - Tune the 1.2 s end-of-speech pause for elderly users if needed. Test Devanagari-to-English with a fresh set of names.
   - For the fallback: rerun Qwen with the screen on, once with the GPU and once with the CPU, and run Gemma 3n E4B.
   - Go / no-go: at least 90% correct and about 3 s per reply. Nano with tools already meets it.
3. **Phase 1:**
   - PDF export: done (10 Dec);
   - sample-form pictures;
   - saved details;
   - the model manager shell (download, checksum, load and unload by stage, Wi-Fi only).
4. **Phase 2:**
   - A llama.cpp `FormAgent` for phones without AICore. It can reuse `agentReplySchema` and the same `Session.applyAgent`.
   - Voice turn-taking: end-of-speech detection and interruption.

## Browser preview
- URL: https://claude.ai/artifact/VGPHV9Zc4pGcxpwr7bMUVJ (slug `e4e5c5ad-31ed-476d-997a-dce117789475`).
- It shows the same flow, built from `../android/preview/` plus `public/js/format.js` and `public/forms`. It doesn't depend on Kotlin or Flutter.

## About the user
- Mohamed Ashik S, team Token Titans, continuing the hackathon project Filee.
- Writes short, casual messages. Wants to see things working. Prefers a link or a checklist to long explanations.
- Commit only when asked.
