# Handoff: Filee / Fillyyy

Context for continuing this work in another session. Written 12 Dec 2026, on branch `finale`; the last section was added on `claude/loop-reliability`.
The finale of the Scaler x Wispr Flow hackathon ("India Runs on Voice") is **13 Dec 2026**, with a demo on an Android phone. From now on, fix bugs before adding features.

## What the product is
A voice agent that fills paper forms. The person talks (Wispr Flow dictates into a text box) in Hindi, English or Hinglish; the agent opens or reads the form, collects only what is missing, checks it, and writes the answers onto the form image. Personal numbers are typed on a keypad and never sent to the AI.

## What is where

| Path | What it is |
|---|---|
| `mobile/` | **Fillyyy**, the Flutter Android app. This is what will be demoed |
| `public/talk.html`, `public/js/talk.js` | The same voice agent as a web page (still named Filee) |
| `public/index.html`, `public/js/app.js` | Landing page and the older step-by-step "guided mode" |
| `public/forms/` | Built-in form definitions and images (copied into `mobile/assets/forms/`) |
| `public/js/agent-core.js` | Agent rules in the browser: masking, value checks, tools, confirmations |
| `mobile/lib/agent_core.dart` | The same rules in Dart. **Change both together** |
| `lib/agent.js` | Agent instructions and tools (the single source) plus the server relay |
| `lib/gemini.js` | Form photo reader and its prompt (single source) |
| `lib/tts.js`, `api/`, `server.js` | Voice endpoint, Vercel functions, Express server |
| `tools/export-mobile-agent.js` | Copies instructions, tools and reader prompt into `mobile/assets/agent/config.json` |
| `tests/`, `mobile/test/` | Node tests and the matching Dart tests |

Key app files: `talk_screen.dart` (UI and agent loop), `gemini.dart` (direct calls to Google), `api.dart` (direct or via server), `voice.dart`, `form_painter.dart`, `scan.dart`, `photo_guide.dart`.

## Commands
```
npm install && npm test            # web and server tests
npm start                          # server on :3000, reads .env
node tools/export-mobile-agent.js  # after changing lib/agent.js or lib/gemini.js

cd mobile
flutter pub get && flutter test
flutter build apk --release --dart-define-from-file=../.env   # app that works on its own
adb install -r build/app/outputs/flutter-apk/app-release.apk
```
Built without the define file, the app uses the laptop server instead (`adb reverse tcp:3000 tcp:3000`).

## Building the app on GitHub (no laptop)
**Do NOT put `GEMINI_API_KEY` in GitHub or inside the APK.** This repo is public, so anyone signed in to GitHub can download a build artifact and pull a key out.

`.github/workflows/apk.yml` (branch `claude/loop-reliability`) builds **Fillyyy Test**:
- `FILLYYY_TEST=1` gives it the app id `dev.tokentitans.fillyyy.test` and the name "Fillyyy Test", so it installs next to the demo app instead of replacing it. Laptop builds don't set it and are unchanged.
- `--dart-define=ASK_FOR_KEY=true` and no key: on first start the app asks for a Gemini API key, keeps it in the app's private storage on the phone (`mobile/lib/key_store.dart`) and calls Google directly, like the laptop build. The key button (start screen and top bar) changes or removes it; if Google refuses the key, the app says so and asks again. No server or Vercel setup is needed.
- The artifact `fillyyy-test-apk` is kept for 1 day. Download it from the workflow run while signed in to GitHub, unzip, install.

## Secrets
- `.env` is **not** in git. Create it from `.env.example` with `GEMINI_API_KEY`, or set the variable in the remote environment. Never commit it. This repo is public.
- An APK built with the key contains the key. Do not share the APK. Replace the key after the finale.
- Toolchain on the dev laptop: Flutter 3.50.2, Node 20+, Android SDK 36.

## Models
| Use | Model | Backup |
|---|---|---|
| Conversation | `gemini-3.5-flash-lite` | `gemini-3.5-flash` |
| Reading a form photo | `gemini-3.8-flash` (low thinking) | `gemini-3.5-flash-lite` |
| AI voice (switch, off by default) | `gemini-3.8-flash-lite-tts` | phone voice |

## Behaviour that must not break
- Numbers of 4+ digits and emails are masked before anything leaves the phone; typed values never reach the model.
- Code checks every value; a name or text value must come from the person's own words (transliteration allowed).
- Spoken numbers need a yes; `finish` is refused until the review is confirmed.
- The app, not the model, opens the confirmation or keypad if the model forgets. The keypad rule is fixed (the next empty field in form order is typed, and the person has not closed that keypad); it never reads the model's words.
- Every function call gets an answer, even when a tool fails; the chat sent to the model is trimmed to 40 entries; a turn never ends in silence.
- The text box stays focused with the keyboard up, or the Wispr Flow button disappears. That is why confirm, review and result are in-screen panels, not pop-ups.
- The voice endpoint gets only the words to say: any style instruction is read aloud.
- The app speaks each reply in the language of its letters (`mobile/lib/script_lang.dart`): Devanagari is Hindi, English letters are English, and Tamil, Telugu, Kannada, Malayalam, Bengali, Gujarati, Gurmukhi and Odia letters get those voices. A Hindi or English reply also switches the screen; any other language switches only the voice and the phone mic. If the phone has no voice for a language, the AI voice reads it (with a key), else the English voice, and the chat says once which voice to install.

## Tested
- Node and Dart tests pass.
- Agent loop: scripted fake-model chats (`tests/loop.test.js`, `mobile/test/loop_test.dart`) cover a tool that fails, a 100-entry chat, the keypad rule and a turn that runs out of rounds. The loop lives in `agentTurn` in both agent cores.
- Web talk screen: full Hindi and English withdrawal runs in headless Chrome against real Gemini.
- Photo reader: our sample Manipur pension form placed almost all answers correctly (about 15 s).
- App: installs and runs on the phone (CPH2767, Android 17), answers over mobile data with no USB link.

## Not tested or not done
- On the phone: a full form by voice, the keypad, the document scanner, the photo guide, sharing, the AI voice by ear.
- On the phone: replies and voices in languages other than Hindi and English, and the note when a voice is missing. Only the web app's instructions changed; the web page's own voice still picks Hindi or English only.
- Saved "My details" (autofill on the next form): not built.
- Find-it guides are text only. App icon is Flutter's default. Web pages still say "Filee".
- Hindi number words beyond simple ones (for example "दस हज़ार") are not parsed by the local checks.
- `finale` is not merged into `main`, so the live site still shows the Round 2 version.

## Context from the Claude sessions (12 Dec 2026, evening)
Added so the work can continue in Claude Code. Everything above still holds; this section says where the branches stand and what was discussed but not built.

### Branch state
- `finale` is the demo build for 13 Dec. Leave it alone unless ashik says to merge.
- `claude/loop-reliability` = `finale` plus three pieces of work. **None of it has been tried on a real phone yet.** ashik decides when it goes into `finale`.
  1. **Loop reliability** (both agent cores, `public/js/agent-core.js` and `mobile/lib/agent_core.dart`, used by `talk.js` and `talk_screen.dart`):
     - Every function call gets a `functionResponse`, even when the tool throws (`runTools`); a call left without an answer is closed before the next request (`closeDanglingCalls`).
     - The chat sent to the model is trimmed to the last 40 entries and 30,000 characters (`compactContents`). It cuts only at a plain person or app turn, so a call is never split from its answer, and adds a short note that earlier turns were dropped.
     - The keypad opens from `request_typing`. If the model forgets, the app opens it only by the fixed rule in `nextTypedField`: the first empty field in form order is typed and the person hasn't closed that keypad. Known gap: if the model asks about a later field out of order, the rule still opens the keypad for the first empty typed field.
     - A turn never ends silent: `silentTurnLine` picks a line from the screen's own words (en and hi).
  2. **Fillyyy Test on GitHub Actions**: see "Building the app on GitHub" above (separate app id and name, artifact `fillyyy-test-apk` kept 1 day, Gemini key typed into the app and kept on the phone, no key in the repo or APK, a step fails the build if anything like a key is inside).
  3. **Reply and speak in the person's language**: the instructions in `lib/agent.js` (exported to `mobile/assets/agent/config.json`) say to reply in the language and script of the latest message, Hinglish gets Hindi in Devanagari, a borrowed English word (Aadhaar, PIN) doesn't switch the language, and `[app: ...]` notes don't change it. The app then picks the voice from the reply's letters (`mobile/lib/script_lang.dart`, `Voice.plan` in `voice.dart`), with the fallbacks listed under "Behaviour that must not break". Tests: `mobile/test/script_lang_test.dart`.
- To continue in Claude Code: `git fetch origin && git checkout claude/loop-reliability && git pull`. A push to this branch that touches `mobile/**` builds a new Fillyyy Test APK.

### Known open issue: forms read from a photo get no derive rules
Built-in forms carry `derive` rules (`as: today`, age from date of birth, amount in words from the amount). The photo reader's output (`cleanForm` in `lib/gemini.js` and `mobile/lib/gemini.dart`) never sets `derive`, so on a scanned form the date is asked instead of suggested as today, and the amount in words isn't filled.

Proposed fix, **not approved yet**: "skills" in three layers.
1. Field rules: date (suggest today), amount in words (from the amount), age (from date of birth), and so on, matched by field type and label.
2. Form kinds: bank withdrawal or deposit slip first (date = today suggested, amount in words derived), then others.
3. Exact forms: the built-in form JSONs as they are now.

Also discussed: per-form tutorials or find-it guides for hard fields (IFSC, category), written ahead of time rather than generated.

### Cleanup plan (keep our own loop, no framework)
1. Rules as shared data used by both JS and Dart, instead of the same logic written twice in `public/js/agent-core.js` and `mobile/lib/agent_core.dart`.
2. Move the loop out of `talk_screen.dart` into a class that tests can drive.
3. One tool registry for both.
4. Layered instructions (base, form kind, exact form).

Before the finale only a narrow step 1 for bank slips was considered; the rest is for after. Plan doc: https://claude.ai/artifact/82NAvoHxFUNHmXHrXkkyeM (may be visible only to ashik).

Framework view: keep the own loop. If a framework is ever wanted, Genkit for Dart. For calling Gemini from the APK without a key inside it, Firebase AI Logic.

### UI redesign (designs only, no code yet)
Designs page: https://claude.ai/artifact/RQS2NRkD5yHeZBrL9P3PfX. ashik hasn't picked one or said to build it. Shortlist: Soft Bento, or Aura (push-to-talk), with the Aurora Blend gradient `#FFE3E8`, `#E7D6FF`, `#C6CFFF`, `#8EB7FF` on AI parts and dark plum text. Constraint: Wispr Flow only types into a focused text field with the keyboard up, so a centre push-to-talk button has to use the phone's speech recognition, with Wispr one tap away. Keep confirm, review and result as in-screen panels.

### Finale (Sun 13 Dec)
- Check-in 7:30 to 7:45 AM at the Scaler campus, then a 5-hour build sprint.
- Round 1 (mentors): build depth 50%, live reliability 20%, voice-first 15%, user fit 15%. Round 2 (top 15, jury): problem and market, competitive edge, technical depth, risks, 25% each.
- Security: the laptop-built APK has the key inside, so don't share it. Rotate the key after the finale and set a spending cap in Google AI Studio.

## Working agreements
- Do not add "Co-Authored-By" or any AI attribution to commits or PRs.
- Ask before merging into `main` (it redeploys the live site) or changing anything outside the repo.
- Keep AI spending low.
- Private planning notes (`*-plan.md`, `core-idea.md`, `voice-agent.md`) are git-ignored and are **not** in the repo.
