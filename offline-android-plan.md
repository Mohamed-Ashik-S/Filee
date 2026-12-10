# Filee offline: Android implementation plan

For Team Token Titans, **after the finale**. Written 9 Dec 2026. Not for the 13 Dec build.
Related: [core-idea.md](core-idea.md), [voice-agent.md](voice-agent.md), [build-plan.md](build-plan.md).

**Stack (decided 10 Dec 2026):** Flutter app, llama.cpp for the on-device models (through Dart bindings, FFI). Code is in `mobile/`.

**Agent model (decided 10 Dec 2026, from Phase 0 numbers):**
- **On phones with Google AICore:** Gemini Nano, through the ML Kit GenAI Prompt API with function calling. Google ships and updates the model; the app has no model to download and needs no internet permission.
- **On other phones:** a GGUF model through llama.cpp. Qwen3-4B for now.
- Both run behind the same tools, checks and number masking.
- **Rule:** use an AICore feature (agent, speech, voice, vision) only when it measures better than what we have, on the same tests.

**Phase 0 results so far** (OnePlus 15R, 12 GB, Snapdragon SM8845, 34 test sentences in Hindi, English and Hinglish). The details are in `mobile/handoff.md` and `mobile/bench/`.

| Agent | Correct tool calls | Median reply | Memory |
|---|---|---|---|
| Gemini Nano 4 Fast (AICore), function calling | 31/34 (91%) | 0.77 s | 0.5 GB |
| Qwen3-4B Q4_K_M (llama.cpp, Vulkan) | 31/34 (91%) | 18.9 s (throttled, needs a rerun) | 3.8 GB |

**Status of the other facts below:** the vision, speech and voice model names, sizes and memory figures come from an AI-generated proposal and general knowledge. They have not been measured yet.

## 1. Goal
A single Android app that does everything Filee does, **with no internet after setup**: reads a photo of a form, talks with the user in Hindi, English and Hinglish, fills the form on the photo, and keeps every personal detail on the phone.

**Why:** privacy (nothing leaves the phone), areas with poor signal, and no per-form cloud cost.

## 2. Scope

| In | Out (for now) |
|---|---|
| Android 12+, phones with 8 GB RAM or more | iPhone |
| Hindi, English, Hinglish | Other languages until Hindi is solid |
| Known forms (library) and new forms from a photo | Multi-page forms, handwritten forms |
| Voice and typing; find-it guides; saved details | Wispr Flow in offline mode (needs internet) |
| Optional online mode when connected | Accounts, cloud sync |

**Device tiers (to confirm in Phase 0)**
- **Full:** 12 GB RAM: everything on the phone.
- **Lite:** 6 to 8 GB RAM: known forms only, smaller models.
- **Basic:** under 6 GB RAM: guided flow (fixed questions), no AI model.

## 3. Principles carried over from the web version
1. The AI suggests; code checks every value.
2. Numbers are typed, checked by code, and never enter any AI model.
3. Never guess; confirm what matters; nothing is final without a yes.
4. Natural conversation, not a script.
5. Everything fails over to a simpler mode without losing answers.
6. **Same form skills and tool list as the web version**, so forms and behaviour are written once.

## 4. Architecture
```
Flutter app (Dart; Android first, iPhone later from the same code)
|
|-- UI: orb, live form, camera, keypad, find-it guides
|-- Session state (one source of truth): form, answers, pending confirmations
|-- Deterministic engine (no AI): validators, masking, form drawing, PDF export
|-- Model manager: download, verify, load and unload models by stage
|
|-- Stage models (loaded only when needed)
|     known-form matcher      (on-device text recognition + fuzzy match)
|     form reader (vision)    (small vision-language model)
|     voice activity          (VAD)
|     speech to text          (Indic speech model)
|     agent                   (small language model with constrained tool calls)
|     text to speech          (Indic voice)
|
|-- Storage: encrypted on-device store for saved details; skills; models
```

## 5. Components

### 5.1 Known-form matching
- On-device text recognition reads the printed text of the photo.
- Fuzzy-match titles and key labels against the library's form skills.
- If matched: use the skill's exact positions; no large model needed.
- **Candidate:** Google ML Kit Text Recognition (bundled). Verify Devanagari support and accuracy on our forms.

### 5.2 Photo preparation
- Document capture with edge detection, straightening and cropping.
- **Candidate:** ML Kit Document Scanner, or OpenCV. Verify that the scanner works fully offline.
- Sharpness and "already filled" checks before reading.

### 5.3 New-form reading (vision)
- A small vision-language model returns: form title, fields, questions in Hindi and English, field types, answer boxes, character boxes, tick boxes, confidence.
- Load the vision part, read once, unload it.
- Run the same position checks as the web version (inside the page, not on printed text, no overlaps, size fits the type). Unsure fields go to the answer list.
- **Candidates:** Qwen2.5-VL-3B, Qwen3-VL-4B, or a small Gemma vision model, through llama.cpp (Dart bindings). Compare in Phase 0.

### 5.4 Voice in
- Voice activity detection tells when the user has stopped (important for elderly users who pause).
- Speech-to-text for Hindi, English and Hinglish; only the user's language loaded.
- Roman-letter output where available, for writing names on English forms. **Done (10 Dec):** Devanagari answers to name and text fields are written in English letters: Gemini Nano with a check that it keeps every letter (45/46 names and places), the code converter as fallback (33/46).
- **Candidates:** Silero VAD; IndicConformer, Shruti, or a Hinglish-tuned Whisper, through sherpa-onnx or ONNX Runtime. Verify each exists in a phone-ready format and its licence.
- **AICore's GenAI speech recognition (Advanced mode) measured better and is used where available** (10 Dec, speech lab, 20 recorded English and Hinglish sentences on the OnePlus 15R): 17/20 against 15/20 for the phone's recognizer, and every Hinglish number right. `en-IN` works in practice. The phone's own Hindi recognizer was not installed. The phone's recognizer stays as the fallback (same audio) and on phones without AICore.

### 5.5 Agent
- Same tools as the web version (see [voice-agent.md](voice-agent.md) section 4a).
- Output constrained by a grammar so every reply is either a valid tool call or a short spoken reply.
- Small context: the skill summary, field status, the last few turns.
- **Rules enforced by code, not by the model:** finish needs a confirmed review; saved details need a yes; numbers need a confirm.
- **Chosen:**
  - **AICore phones:** Gemini Nano with native function calling, through a small Kotlin bridge (`AiCoreBridge.kt`).
  - **Other phones:** Qwen3-4B, 4-bit, through llama.cpp (`llamadart`), with JSON-schema constrained output. Gemma 3n is still to compare.
- **AICore limits:** it only works while the app is on screen; there is a per-app battery quota; it is not available on phones with an unlocked bootloader; and its features vary by phone. Check what is available at start, and fall back to llama.cpp, then to the guided flow.

### 5.6 Voice out
- Indian English and Hindi voices, streamed sentence by sentence.
- **Candidates:** Piper or VITS voices through sherpa-onnx; Android's built-in voices as fallback.
- Expect less natural voices than cloud services; measure with real users.

### 5.7 Deterministic engine (no AI)
- Validators: Aadhaar checksum, PAN, IFSC, PIN, mobile, dates, amounts, age vs date of birth.
- Hindi and English number and date understanding (port of `format.js`).
- Masking of any numbers spoken by mistake.
- Form drawing on the photo; PDF and image export; print.
- Find-it guides (our own illustrations).

### 5.8 Saved details
- Encrypted on the phone (Android Keystore), optional PIN.
- Never the Aadhaar number by default; service-centre mode saves nothing.
- "Forget me" deletes everything.

### 5.9 Optional online mode
- When connected and the user agrees: cloud models for better voice, reading and conversation.
- Wispr Flow available online.
- The app always works offline; online only improves quality.

## 6. Memory and storage plan (estimates to verify)

| Stage | What is loaded | RAM estimate |
|---|---|---|
| Idle | VAD, speech-to-text, voice | about 200 MB |
| New form | Vision model | about 3 GB, then unloaded |
| Conversation | Agent model + voice models | about 2.5 GB |
| Peak | | about 5 GB |

- **Download:** small app (about 60 MB), then models on first setup (about 4 to 5 GB for Full tier, less for Lite).
- **Setup over Wi-Fi only**, resumable, with checksums.
- Measure real RAM, storage, battery and heat in Phase 0.

## 7. Shared with the web version
- **Form skill format** (JSON): fields, positions, checks, input method, find-it guides, steps by hand.
- **Tool list and behaviour rules** for the agent.
- **Test set:** the same sentences and forms, so we can compare offline and online quality.
- **Illustrations** for find-it guides.

## 8. Phases

### Phase 0: Prove it (2 weeks)
Small test app, no polish. Answer these with numbers:
- [x] Phone speech-to-text: 20 recorded English and Hinglish sentences, AICore vs the phone's recognizer (AICore adopted). Still to do: more speakers, Hindi read by a Hindi speaker, and Wispr Flow
- [x] Agent: correct tool calls on our test sentences (34), and time per reply. Gemini Nano passes; llama.cpp needs a clean rerun.
- [ ] Vision: field and position accuracy on 10 real blank forms, and time per form
- [ ] Voice out: naturalness rated by 5 listeners
- [ ] RAM, storage, battery and heat on a 12 GB and an 8 GB phone
- [ ] Licences of every model

**Go / no-go:** reply within about 3 s, at least 90% correct tool calls, usable positions on most forms. If not, ship the Lite tier first.

### Phase 1: Core app (4 to 6 weeks)
- Flutter UI with orb, live form, keypad, guides
- Session state, deterministic engine, form drawing, PDF export
- Known-form library and matching
- Model manager with download and load/unload
- Guided flow (Basic tier) working end to end

### Phase 2: Voice agent offline (4 to 6 weeks)
- Speech in and out, interruption, end-of-speech tuning
- Agent with constrained tool calls
- Saved details, service-centre mode
- Test set runs automatically on every change

### Phase 3: New forms from photos (3 to 4 weeks)
- Photo preparation, vision reading, position checks, answer-list fallback

### Phase 4: Pilot (4 weeks)
- 10 to 20 real users, 1 or 2 service centres
- Measure: forms finished without help, time per form, errors, satisfaction
- Fix, then a closed Play Store release

### Later
- More languages, multi-page forms, smaller phones, admin tool for skills, iPhone

## 9. Team and skills

| Area | Skills needed |
|---|---|
| App | Flutter and Dart, camera, PDF, platform channels |
| On-device AI | llama.cpp (GGUF models, quantisation), Dart FFI, ONNX for speech |
| Speech | VAD, speech-to-text and voice models, audio on Android |
| Forms and quality | Form skills, test sets, measurement |
| Product | Real-user testing, service-centre partners, compliance |

## 10. Risks

| Risk | Mitigation |
|---|---|
| Small models too weak in Hindi | Phase 0 measures; online mode; Lite tier |
| AICore missing, changed or out of quota | llama.cpp fallback, then the guided flow; check features at start |
| Box positions poor | Known-form library first; answer-list fallback |
| Too slow or too hot on phones | Smaller models; load per stage; Lite tier |
| Large download | Wi-Fi setup; language packs on demand; Lite tier |
| Users' phones too small | Basic tier; service centres on a good phone |
| Model licences | Check in Phase 0 |
| Data rules (UIDAI, DPDP Act) | Legal review before pilot; store the minimum |
| Voices sound robotic | Online voice when connected; test with users |

## 11. Success measures
- 90% of fields correct on library forms, 80% on new forms
- Reply starts within 3 s on a 12 GB phone
- 7 in 10 pilot users finish a form without help
- No personal number ever reaches a model (checked by tests)

## 12. Open questions
- Which phones do our users and service centres actually have?
- Which models win Phase 0?
- Play Store distribution vs direct install for pilots?
- Does Wispr offer any on-device option?
- Who funds the pilot?
