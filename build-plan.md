# Filee: build plan for the finale

For Team Token Titans. Written 9 Dec 2026. Finale: Sun 13 Dec. Demo on a phone.
Background: [finale-plan.md](finale-plan.md), [voice-agent.md](voice-agent.md). Full offline is dropped; the guided flow stays as a fallback.

## 1. Goal
After one tap, the user talks to Filee on their phone. Filee works out the form, asks for what is missing, fills it on the photo of their own paper form, and speaks like a person. Fast, accurate, private where it counts.

## 2. Where we are vs where we are going

| # | Target | Today | What we build |
|---|---|---|---|
| 1 | Human-sounding voice | Browser voice | Sarvam `bulbul:v4-flash`, streamed; browser voice as fallback |
| 2 | Upload finds the form, loads its skill, agent talks and drives the screens | Fixed questions; upload untested | Form identification, form skills, agent with actions |
| 3 | Smart voice input, no tapping boxes | Tap the box, then dictate | Wispr Flow into an always-ready box: user turns Wispr on and off, Filee picks up the text and replies by itself |
| 4 | Hide personal numbers from the agent | Not needed so far | Number masking between speech and the AI model |
| 5 | More languages | Hindi and English, fixed word lists | Agent speaks the user's language; Hindi, English, plus one more if a teammate can test it |
| 6 | Fill on the uploaded photo | Fills our prepared images only | Straightened photo, positions from the AI, drawn on the photo |
| 7 | Fast | Not measured | Reply starts within 2 s of the user stopping |
| 8 | Remember details | Nothing saved | Opt-in saved details on the phone |

## 3. Architecture
```
PHONE (Chrome, installed as an app)
  User turns Wispr Flow on, speaks, turns it off
     -> Wispr types into Filee's always-ready box
     -> Filee sends the text by itself (no Enter)
  Orb + live form + what Filee heard
  speaker <-- Filee's voice
  form drawing, checks, saved details, guided-flow fallback
        |
        v  text
OUR SERVER (Node + Express; Vercel functions)
  number masking
  agent         -> Gemini Flash-Lite (actions)
  voice         -> Sarvam bulbul:v4-flash (text to speech only)
  form reader   -> Gemini (photo -> fields)
  request limits, keys kept here
```
- **Decision (9 Dec):** Wispr Flow is the main voice input. The user turns it on and off each turn; that is fine.
- **Hosting:** text in, audio out, so Vercel functions are enough. Check that streamed voice audio works through a Vercel function; if not, use the Docker image on another host.
- **Phone app:** installable web app (PWA). Wrapping it as an Android app (Capacitor) is a stretch goal only.
- **Backup input:** browser mic and typing. Sarvam speech-to-text only if Wispr fails on the phone.
- **Wispr API:** ask the organisers anyway; with it, the turn on/off step could go.

## 4. How each target gets built

### 1. Human voice
- Server relays text to Sarvam's voice WebSocket and streams audio back.
- Speak in short sentences so audio starts early.
- Hindi words in Devanagari for better pronunciation.
- If Sarvam fails: browser voice, same words.
- **Done when:** a teammate who has not heard it rates it "sounds like a person" in Hindi and English.

### 2. Form identification, skills, agent, navigation
**Form skill** = one JSON per form (we already have this format): fields, positions, questions, help, documents to keep ready, steps by hand, and field rules.

**Identifying an uploaded form**
1. Gemini looks at the photo and returns its title and type.
2. If it matches a skill in our library, use our skill (exact positions).
3. If not, Gemini maps the fields and positions for this session only. Nothing is added to the library unless an admin adds it (see 4b).

**Agent**
- Runs on our server. Gets the current skill, answers so far (masked), language, and what the user said.
- May only call: `open_form`, `open_camera`, `take_photo`, `set_field`, `clear_field`, `explain_field`, `read_back`, `use_saved_details`, `show_screen`, `set_language`, `finish`.
- Our code checks every action and value. Rejections go back to the agent with a reason.
- "Stop", "go back", "undo", "start again" are handled by our code directly.

**Navigation**
- Refactor the app so one state object drives all screens. Agent actions change the state; the screen follows.

**Done when:** "I have a paper form" -> camera -> photo -> the right questions, all by voice.

### 3. Smart voice input (Wispr Flow)
- The conversation screen keeps one text box focused at all times, so Wispr always types into Filee. The user never taps a box.
- When Wispr finishes typing, Filee sends the text by itself (we already do this after about 1 s).
- The text shows as "Filee heard: ..." so mistakes are visible.
- Turning Wispr on stops Filee's voice (interrupting).
- Filee does not speak while Wispr is typing, and does not re-send half-typed text.
- **Test on the demo phone first:** does Wispr type into our box on Android Chrome, in Hindi and Hinglish, and does the box stay focused after Filee speaks?
- **Done when:** a whole form is completed by talking, with only Wispr on/off taps.

### 4. Hide personal numbers from the agent
- Between speech-to-text and the agent, replace Aadhaar, account, mobile, PIN, IFSC and email with tokens (`<NUM_1>`, `<EMAIL_1>`).
- The agent works with tokens: `set_field("bank_account", "<NUM_1>")`. Our server swaps in the real value and checks it.
- Names and addresses are not masked (the agent needs them to write and spell them).
- **Say it accurately:** the AI model never sees your ID numbers. Wispr Flow still hears them, as it would in any app.
- **Done when:** server logs of agent requests contain no real numbers in 20 test sentences.

### 5. Languages
- Language is detected from every message; Filee switches voice, replies and screen text when the user switches (see 4b).
- The agent replies in whatever language the user speaks (Hindi, English, Hinglish).
- Form labels and help for uploaded forms are generated in the user's language.
- A third language only if a teammate speaks it and tests it.
- Fixed word lists stay only for the offline guided flow.

### 6. Fill on the uploaded photo
- In-app camera with a frame guide: "place the form flat inside the box".
- Ask Gemini for the four page corners; straighten and crop the photo.
- Draw answers on the straightened photo with our existing drawing code (`render.js`).
- Ask for character boxes and tick boxes, not just text areas.
- Fix a position by voice ("move the name a bit up") or by dragging. Stretch goal.
- Share as image or PDF; numbered answer list always available as a backup.
- **Done when:** 3 unseen real blank forms come out readable and in the right places.

### 7. Fast
Time from the user stopping to Filee's voice starting:

Time from Wispr finishing typing to Filee's voice starting:

| Step | Target |
|---|---|
| Wait to be sure Wispr is done | 0.5 s (now 1.1 s; tune it) |
| Agent first words (streamed, short prompt) | 0.8 s |
| First voice audio | 0.4 s |
| **Total** | **under 2 s** |

- Stream everything; send only the skill fields and answers, not the whole history.
- A short "hmm" sound or orb animation while thinking.
- Measure on the phone over mobile data, not office Wi-Fi.

### 8. Remember details
- Standard names (`full_name`, `dob`, `address`, `mobile`, `bank_account`, `ifsc` ...). Each skill maps its fields to them.
- Saved on the phone only, after a spoken "yes". Never amount, date or signature.
- New form: fills matches, says "I used your saved name and address", asks for the rest.
- "Forget my details" clears everything after a confirm. Off in service-centre mode.

## 4b. User flow: uploading a form
Decisions (9 Dec): single page only; nothing is added to the library unless an admin adds it; positions should not be wrong, so we check them before filling. **The conversation is natural, not scripted.**

### Natural, not scripted
- **No fixed lines.** The quotes below only show the kind of thing Filee might say. The agent words every reply itself, to fit the person and the moment.
- **No fixed order.** The steps below are goals, not a sequence. The user can start by talking or by showing a photo, give details before being asked, jump ahead, go back, ask anything, or change their mind. The agent keeps track of what is done and what is missing.
- **One screen, not a wizard.** One conversation screen with the orb, the form and the camera when needed. No "next" buttons.
- **Talks like a helpful person:** short replies, follows the user's language and tone, acknowledges what was said, groups related questions, small talk handled briefly and kindly, then back to the form.
- **The agent prompt describes goals and rules, not dialogue.** For example: "Help the person fill this form. Ask only for what is missing. Never guess a value."
- **Only these are fixed, for safety:**
  - telling the user once that their voice goes to an AI service
  - reading back numbers and getting a yes
  - getting a yes on the review before finishing
  - asking before using or saving details
- **Test for naturalness:** give 3 people only "fill this form with Filee" and no instructions. Note where they get stuck or where Filee sounds robotic.

**Language, throughout**
- First greeting in the phone's language (Hindi or English), short.
- Every message the user sends is checked for language: Devanagari means Hindi; English words means English; Hindi in English letters means Hinglish (the agent decides).
- If the user switches, Filee switches at once: its voice, its replies, the screen text and the questions. Form answers keep the language the form needs (English forms get English letters, confirmed).
- "Speak in English" or "हिंदी में बोलो" also switches.

### Goals Filee covers (any order, any wording)

**1. Start**
- User opens Filee and taps the orb.
- Filee: "Namaste! Which form do you need help with? You can also show me the paper."
- User (Wispr): "I have a form", in any language. Filee answers in that language from here on.

**2. Get the form (one page)**
- Filee: "Take a photo, or choose a photo or PDF."
- Camera with a frame guide and live tips ("place it flat", "move closer").
- PDF: first page only; if there are more, Filee says "I will fill page 1."

**3. Check the photo (1 to 2 s)**
- Straighten, crop, check sharpness.
- Blurry: "Please try again with more light."
- Not a form: "This does not look like a form. Shall I read it to you?"
- Already filled in: "Please use a blank form." (privacy)

**4. Recognise the form (2 to 5 s)**
- "Reading your form..." over the photo.
- Known form (library): our exact layout. "This is the AU Bank withdrawal slip."
- New form: the AI maps fields and positions **for this session only**. Nothing is saved to the library.
- Filee shows every place it will write as highlighted boxes: "I found 6 things to fill. Is this the right form?"

**5. Before starting**
- Saved details: "I remember your name and mobile. Shall I use them?"
- Documents to keep ready.
- Already-filled fields marked.

**6. Conversation**
- Several details at once; asks only for what is missing.
- Numbers read back digit by digit.
- Questions ("what is IFSC?"), "I don't know", corrections at any time.
- Each answer appears on the photo as it is given.

**7. Review**
- Filee reads the answers while highlighting each on the photo.
- Changes by voice; finishes only after "yes".

**8. Result**
- Filled form on the user's own photo.
- Sign and attach steps with the box glowing.
- Blank fields and where to find them.
- Share as PDF or image, print.

**9. End**
- "Shall I remember your details?"
- "Anything else?"

### Getting positions right on new forms
We cannot promise "never wrong", so we check, show and fall back.
1. **Clean input:** straightened, cropped, sharp photo.
2. **Detailed reading:** the AI returns each answer area, character boxes and tick boxes, plus a confidence for each.
3. **Code checks:** box inside the page, not on top of printed text, not overlapping another box, sensible size for its type (a PIN box fits 6 characters).
4. **Second check:** draw sample answers on the photo and ask the AI to confirm each lands in the right place. Fix or drop failures.
5. **Show before asking:** the user sees all boxes in step 4.
6. **Fallback:** any field still unsure goes into the numbered answer list instead of on the photo. If more than a few are unsure, the whole form uses the answer list, and Filee says so.
7. **Measure:** run 10 real blank forms before the finale and record how many fields land correctly. Use that number in the pitch.

### Library and admin
- The library holds only forms an admin has added and checked (as now: a JSON layout file per form, made with our tools).
- New forms a user uploads work for that session only and are not stored.
- Roadmap: a "suggest this form" button that sends the **blank** form to an admin queue, and an admin screen to check and publish layouts.

## 4c. Gap review (9 Dec)

**Masking personal numbers: code, not a model.** Aadhaar, PAN, IFSC, mobile, PIN, account numbers and email have fixed patterns, so plain code (patterns plus checksums) masks them reliably and instantly. A small local AI model can miss things without warning, adds delay, and has weak Hindi support. Our server keeps the token-to-value map for the session only, puts real values back inside `set_fields`, and never sends them to the AI. Names and addresses are not masked: the agent needs them. A local name-detection model is a roadmap item.

| Gap | Status | What we do |
|---|---|---|
| Speech service hears numbers | Covered | Numbers are typed, not spoken. Wispr only hears what the user chooses to say. Pitch states plainly who sees what |
| Shared service-centre devices | Add | Service-centre mode: wipe after each person, no saved details. Saved details only on personal phones, never the Aadhaar number. Check UIDAI and DPDP Act rules before storing anything |
| Text in uploaded forms | Covered | Treated as data, never instructions |
| Names in English letters | Covered | Converted, shown and confirmed; uses the speech service's Roman-letter mode or the AI |
| Read-back, "change X" anytime | Covered | Already exists; kept in the agent |
| Validators | Add | Aadhaar checksum (Verhoeff), PAN format, IFSC format, PIN format, date logic, age matches date of birth. IFSC-to-bank and PIN-to-district lookups if a public dataset with a suitable licence is found |
| Eligibility rules | Not doing | Deciding eligibility is advice; we only check that answers are consistent |
| Test set | Add | 10 to 20 real blank forms and recorded sentences; measure field accuracy and time per form; quote the numbers |
| Fallback chain | Covered | Sarvam voice to browser voice; agent to guided flow; demo mode |
| Weak network | Partly | Installable app with cached screens and built-in forms; the agent still needs a connection |
| Accessibility | Add | Slower speech option, large text, audio-first prompts, high contrast |

## 5. Guardrails (minimum for the finale)
- Code checks every value; numbers read back digit by digit.
- `finish` only after the user confirms the review.
- No advice on eligibility, money or law.
- Text printed on a photo is data, not instructions.
- Limits on message size, turns and requests; spending limit on the AI accounts.
- Tell the user once that their voice goes to an AI service.
- Any failure falls back to the guided flow without losing answers.

## 6. Work split (4 people assumed; adjust)

| Person | Owns |
|---|---|
| A: Voice | Wispr on the phone, always-ready box, auto-send, Sarvam voice, interruption, latency |
| B: Agent | Agent endpoint, actions, prompt, masking, guardrails, test sentences |
| C: Forms | Photo, straightening, identification, skills, drawing on photo, saved details |
| D: Product and pitch | Orb screen and phone UI, PWA, real-user tests, deck, demo script, backup video |

Shared contract to agree on first (Wed morning): the action list, the skill JSON, and the WebSocket messages between phone and server.

## 7. Schedule

| Day | A Voice | B Agent | C Forms | D Product |
|---|---|---|---|---|
| **Wed 9** | Wispr on the demo phone into our box; accuracy test with 10 names, addresses, numbers | Agent fills slip from typed text | 5 real form photos through Gemini, check positions | Orb screen mock-up, collect forms |
| **Thu 10** | Sarvam voice reply, interruption, auto-send tuning | Actions for navigation, masking | Straighten, draw on photo, identify known forms | State refactor with B, PWA install |
| **Fri 11** | Latency tuning on mobile data | Guardrails, 30 test sentences | Saved details, share as PDF | Test with 2 or 3 real people, deck |
| **Sat 12** | Freeze at noon; bug fixes only | | | Rehearse 3 times, record backup video |

**Wednesday-night go/no-go**
- Wispr types reliably into our box on the phone, in Hindi? If not: browser mic, or Sarvam speech-to-text.
- Agent reliable in Hindi with Flash-Lite? If not: try a stronger Gemini model.
- Photo positions usable? If not: demo with a known form and show upload as identification only.

## 8. Cut order if behind
Third language, then dragging positions, then new-form mapping (keep known-form identification), then Sarvam voice (browser voice). **Never cut:** value checks, read-back, guided-flow fallback.

## 9. What we need today
- [ ] Gemini API key in `.env`
- [ ] Sarvam API key in `.env`, for the voice only (₹100 free credit should cover the build)
- [ ] Spending limits set on both
- [ ] Demo phone: Chrome updated, Wispr Flow installed and set to Hindi, camera allowed
- [ ] 5 to 10 real blank forms, photographed on the demo phone
- [ ] Made-up test identity and a dummy passbook
- [ ] Ask organisers: Wispr API access; demo format and time limit

## 10. Demo on stage (phone cast by USB cable)
1. Tap the orb: "Namaste, how can I help?"
2. With Wispr: "I have a form" -> camera -> photo of a judge's blank form.
3. Filee names the form and starts asking; answer several details in one go in Hindi.
4. Turn Wispr on mid-sentence to interrupt Filee with a correction.
5. Say a short account number: Filee refuses it and asks again.
6. Filled form on the photo; share as PDF.
7. Second form: "I used your saved details", only 2 questions left.

Backups: a known form, second network, recorded video.
