# Handoff: Filee / Fillyyy

Context for continuing this work in another session. Written 12 Dec 2026, on branch `finale`.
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
**Do NOT put `GEMINI_API_KEY` in GitHub or inside the APK.** This repo is public, so anyone signed in to GitHub can download a build artifact and pull the key out. The key stays on the server:

1. In Vercel: Settings, Environment Variables, add `GEMINI_API_KEY`, ticked for **Preview** (the user does this; the key is never pasted into a chat).
2. Vercel builds a preview of the `finale` branch. Its address is used as `API_BASE`.
3. A GitHub Actions workflow (not written yet, e.g. `.github/workflows/apk.yml`) builds without the key and uploads the APK as an artifact:
   `flutter build apk --release --dart-define=API_BASE=https://<preview-url>`
4. The user downloads the APK from the workflow run and installs it on the phone.

Things to check:
- The preview must open in an incognito window. Vercel can put previews behind a login, which blocks the app.
- The app calls `/api/agent`, `/api/extract` and `/api/tts` (all in `api/`). Reading a photo can take close to Vercel's 30 s limit.
- A GitHub build is signed with a different debug key than a laptop build: uninstall Fillyyy from the phone before installing it.
- The version already on the phone works on its own (built on the laptop with the key). Keep it until a new build is confirmed to work.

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

## Tested
- Node and Dart tests pass.
- Agent loop: scripted fake-model chats (`tests/loop.test.js`, `mobile/test/loop_test.dart`) cover a tool that fails, a 100-entry chat, the keypad rule and a turn that runs out of rounds. The loop lives in `agentTurn` in both agent cores.
- Web talk screen: full Hindi and English withdrawal runs in headless Chrome against real Gemini.
- Photo reader: our sample Manipur pension form placed almost all answers correctly (about 15 s).
- App: installs and runs on the phone (CPH2767, Android 17), answers over mobile data with no USB link.

## Not tested or not done
- On the phone: a full form by voice, the keypad, the document scanner, the photo guide, sharing, the AI voice by ear.
- Saved "My details" (autofill on the next form): not built.
- Find-it guides are text only. App icon is Flutter's default. Web pages still say "Filee".
- Hindi number words beyond simple ones (for example "दस हज़ार") are not parsed by the local checks.
- `finale` is not merged into `main`, so the live site still shows the Round 2 version.

## Working agreements
- Do not add "Co-Authored-By" or any AI attribution to commits or PRs.
- Ask before merging into `main` (it redeploys the live site) or changing anything outside the repo.
- Keep AI spending low.
- Private planning notes (`*-plan.md`, `core-idea.md`, `voice-agent.md`) are git-ignored and are **not** in the repo.
