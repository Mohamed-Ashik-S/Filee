# Filee: finale plan (Round 3)

Working document for Team Token Titans. Last updated: 8 Dec 2026. Nothing here is built yet unless it is listed under "What we have".

## 1. The event
- **Scaler X Wispr Flow, "India Runs on Voice", grand finale:** Sunday 13 Dec 2026, in person at Scaler's new campus. Check-in from 7:30 am, ends 8:00 pm.
- **Brief:** keep building on the Round 2 prototype and turn it into a finished product that shows what voice can do for India.
- **Jury:** investors, product and engineering leaders, and a business journalist.
- **Help on the day:** 30+ mentors.
- **Not yet announced:** demo format, pitch time limit, judging criteria.
- **To do now:** RSVP (form is in the email), travel and stay, claim Wispr Flow Pro and Emergent credits.

## 2. The pitch in one line
> **Show any form, talk in your own language, get it filled correctly.**

With the voice agent: **"A helper that sits beside you and fills the form by talking with you."**

**Winning point we are betting on:** after one tap, the whole app is controlled by voice. Details in [voice-agent.md](voice-agent.md), section 1b.

## 3. Why we need more
Today Filee asks a fixed list of questions, mostly about forms we prepared ourselves. A judge could call it "a form with a microphone".

## 4. What we have

**Working and tested in an automated browser**
- One question at a time, Hindi or English
- 4 built-in forms: Manipur old-age pension and AU Bank withdrawal slip (real blank forms), bank account and pension (our samples)
- The form fills live beside the questions
- Field help, "I don't have this", documents checklist
- Digit read-back; today's date, age and amount in words fill themselves
- Review with highlighting, change answers by voice, download the filled form
- Spoken screen guide, landing page
- No database; Docker; live at https://filee-public.vercel.app/

**Not proven**
- Real Wispr Flow, real microphone, real Hindi read-aloud (only simulated)
- Photo upload with a real Gemini key (never run against the live API)

**Known gaps**
- Hindi number words such as "दस हज़ार" and "पचास हज़ार" are not understood
- IFSC and email spoken in Hindi are not understood
- Hindi answers are written in Hindi, even on a form that expects English
- Hindi text breaks apart in one-letter-per-box rows

## 5. The big idea: a voice agent inside Filee
Instead of the user driving screens, **one agent talks with them and runs the whole task**.

**Example**
> Agent: "Namaste. Which form do you need help with? You can also show it to me."
> User: "I need to take money out of my AU Bank account."
> Agent: *opens the withdrawal slip* "Keep your passbook with you. Tell me your name and how much you want."
> User: "Ramesh Kumar Singh, five thousand. Account number is in the passbook, wait."
> Agent: *fills name and amount* "Take your time. Show me the passbook if that is easier."
> User: "Actually make it three thousand."
> Agent: *changes the amount* "Changed to three thousand rupees."

**What it must do**
- Greet, find out the need, pick or read the form
- Take many answers from one sentence, ask only for what is missing
- Handle corrections, questions ("what is IFSC?"), pauses and "I don't know"
- Switch language when the user does, including Hinglish
- Read everything back and get a clear "yes" before finishing
- End with what is left to do by hand (sign, attach photo, where to submit)

**How to build it (proposed)**
```
voice or text in -> AI model with a fixed set of actions -> our code checks and fills -> spoken reply
```
- The model may only call actions we define: `open_form`, `set_field`, `clear_field`, `explain_field`, `read_back`, `show_screen`, `finish`.
- **Our code, not the model, validates and writes every value** (lengths, dates, amounts). The model never draws the form.
- Voice in: Wispr Flow (types into the agent box), browser mic as fallback, typing always.
- Voice out: browser speech first; test a better Indian-language voice service if it sounds poor.
- Screen stays: the user sees the form filling while talking.
- The current guided flow stays as the fallback when there is no key or no network.

**Alternative:** a live speech-to-speech model (for example Gemini Live). It sounds more natural and allows interruption, but is harder to control and test, and bypasses Wispr Flow. Try it only after the version above works.

**Rules**
- Never guess a value. If unsure, ask.
- Numbers are always read back digit by digit.
- No eligibility or legal advice.
- The API key stays on the server.
- Made-up details in every demo. No real personal data on a free AI tier.
- Tell the user, in their language, that their words are sent to an AI service. Update our "nothing is sent to a server" claim.

## 6. All ideas

| # | Idea | What people see | Effort | Priority |
|---|---|---|---|---|
| H | Voice agent | One conversation handles everything | High | **Must** |
| A | Say it all at once | One sentence fills many fields | Part of H | **Must** |
| B | Speak Hindi, form gets English | Names and addresses written in English letters, confirmed with the user | Medium | **Must** |
| C | Any form from a photo | A new form becomes a conversation | Medium to high | **Must** |
| D | Show your passbook or ID | Photo fills account number and IFSC | Medium | Should |
| E | "What does this paper say?" | Explains a form or notice aloud | Low once H exists | Should |
| F | Scheme finder | "Which pension can I get?" | High, wrong answers hurt people | Roadmap |
| G | WhatsApp or phone call | No website needed | High | Roadmap |
| I | Third language (for example Tamil) | Wider reach | Medium, needs testing by a speaker | Only if Hindi is solid |
| J | Operator view for service centres | Forms done, common blanks | Medium | Roadmap |
| K | Remember my details | The next form comes mostly filled | Low to medium | **Must** |

### K in detail: "My details"
> Agent: "I remember your name, address and mobile number. Shall I use them?"
> User: "Yes, but my address has changed."

**How it works**
- After a form, ask: "Do you want me to remember these for next time?" Off unless the user says yes.
- Save under standard names (`full_name`, `dob`, `address`, `mobile`, `bank_account`, `ifsc` and so on) so any form can reuse them. For photographed forms, the AI matches each field to a standard name.
- On a new form, fill what matches, mark it "from last time", and ask only for the rest.
- The user confirms before the form is finished. A changed answer asks whether to update the saved one.
- Never reuse what belongs to one form or one day: amount, date, signature.

**Privacy (decide before building)**
- Stored only on the user's own device, never on our server and with no account.
- **Switched off in kiosk mode and at service centres,** so one person never sees another's details.
- Separate profiles for family members ("this form is for my mother").
- A PIN to open saved details, and a "forget me" button.
- Do not save the Aadhaar number by default. If saved, show only the last 4 digits on screen.
- This changes our current promise that answers stay only in memory: update the app text, README and deck.

## 6b. Working without internet

**Verdict:** the guided flow can work offline. A full offline voice agent is possible on a good laptop but not proven, and not on cheap phones within five days. **Wispr Flow needs internet** on Windows and macOS.

| Part | Offline? | How | Effort and risk |
|---|---|---|---|
| App screens, built-in forms, filled image, checks | Yes | Install as a web app (PWA) that caches its files | Low |
| Remember my details | Yes | Already on the device | None extra |
| Typing | Yes | | None |
| Read aloud | Likely | Voices installed on the device | Low, test Hindi |
| Listening | Possibly | Chrome on-device recognition (language pack), or a Whisper model in the app | Medium, Hindi quality untested |
| Voice agent | Laptop only | A small open model (for example Gemma 4 through Ollama) | High, quality and speed untested |
| Photo of a new form | Doubtful | Same local model with image input | High |
| Wispr Flow | No | Cloud transcription | Not ours to change |

**Our test laptop:** i7-12650H, 16 GB RAM, RTX 3050 with 4 GB. Only a small model will fit the graphics memory well.

**Proposed design: "online is better, offline still works"**
1. Offline: guided flow, built-in forms, saved details, typing, read aloud, on-device listening where available.
2. Online: Wispr Flow, voice agent, any form from a photo.
3. The app shows which mode it is in and never fails silently.

**For the finale:** build level 1 as the PWA plus on-device listening if it passes a test. Try the local-model agent as a two-hour experiment only. Do not claim "everything works offline" unless the Wi-Fi-off demo does it.

## 7. Who it is for
- Elderly people and people who struggle to read
- People living where the form's language is not their own
- People who find writing or typing physically hard
- Service centre operators, bank help desks, hospital admissions, school offices

## 8. Five-day plan

| Day | Goal | Done when |
|---|---|---|
| Tue 8 | Real voice test; get AI key; agree this plan | List of real failures written down |
| Wed 9 | Agent core with actions, text first, on the withdrawal slip | A typed chat fills the slip, including a correction |
| Thu 10 | Agent speaks and listens; many answers in one go; Hindi to English; remember my details | Whole slip done by voice, hands off the mouse; a second form comes pre-filled |
| Fri 11 | Photo of a new form works with the agent; test with 2 or 3 real people | 3 unseen blank forms tried, results noted |
| Sat 12 | Feature freeze by noon; deck, rehearsal, backup video | Demo runs twice in a row without help |
| Sun 13 | Finale | |

**Checkpoint, Wednesday night:** if the agent cannot fill the slip by text, shrink it to "say it all at once" inside the current flow.

**Cut order if behind:** I, then E, then D, then C (show it as a preview only). Never cut the fallback flow.

## 9. Team roles (names to be filled in)

| Role | Owns | Who |
|---|---|---|
| Agent | AI actions, prompt, server endpoint | |
| Voice and screens | Mic, speech, phone layout | |
| Forms | Photo reading, new forms, Hindi to English | |
| Testing and pitch | Real users, deck, demo script, backup video | |

## 10. Demo for the jury: on the phone

**We demo on a mobile phone, used exactly as a real user would**, with the phone screen cast to a laptop so the jury can see it.

**Stage flow (about 2 minutes; adjust once the time limit is known)**
1. Hold up a blank paper form (ideally one from a judge or mentor).
2. Photograph it with the phone.
3. Talk to Filee in Hindi, several details in one go.
4. Correct one thing mid-way.
5. Show the filled English form.
6. Open a second form: most of it is already filled from "My details".
7. Optional: switch on airplane mode and show that a built-in form still works. Casting must be by cable for this.

**What this means for the build**
- Design phone-first: a large talk button, the form visible while speaking, nothing that needs hovering.
- Use the live HTTPS link. Phone browsers block the mic on a plain `http://` laptop address.
- A local AI model on the laptop does not help the phone, so offline on the phone means the guided flow.

**Check on the demo phone early (before building the screens)**
- [ ] Phone model and OS version: ______
- [ ] Wispr Flow works in our answer box on this phone
- [ ] Browser mic in Hindi works
- [ ] Hindi read-aloud works
- [ ] Camera photo upload works
- [ ] Casting works over a USB cable (Android: `scrcpy`; iPhone to Windows is harder, test a tool)
- [ ] Jury can hear both the speaker and Filee, and the mic does not pick up Filee's own voice
- [ ] Tested in a noisy room, with and without earphones

**On the day**
- Phone charged, Do Not Disturb on, notifications off.
- Made-up details only; nothing personal visible on the cast screen.

**Backups, in order**
1. A rehearsed built-in form instead of the judge's form
2. A second network (hotspot from another phone)
3. The laptop version (`npm start`) with earphones and mic
4. A screen recording of this exact flow, saved on the laptop

## 11. Questions the jury may ask
- How is this different from Wispr Flow plus a form? (We understand the form, ask for what is missing, check values and place them.)
- What does one filled form cost? (Measure it on Friday.)
- What happens when the AI gets it wrong? (Code checks, read-back, user confirms.)
- Where does personal data go?
- Who pays, and why would a service centre switch?
- What if the internet is poor? (Guided flow and typing.)

## 12. Ask the organisers or mentors
- Demo format, time limit, judging criteria
- Does Wispr Flow offer a way for a web app to use it directly?
- Are AI services bought with Emergent credits expected, or any stack?

## 13. Open decisions
- Which AI model and key (and paid tier for real data)
- Team size and roles
- Third language, yes or no
