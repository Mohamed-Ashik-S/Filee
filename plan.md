# Voice Form Filler: build plan

**Team:** Token Titans · **Hackathon:** Scaler x Wispr Flow, Round 2
**Theme:** Everyday access for all (main) · Government / civic services (add-on)
**Deadline:** 30 Nov 2026, 11:59 pm IST · one submission only
**Status:** plan approved 29 Nov 2026, 20:11 IST. Step 0 done (skeleton, server, Docker files). Steps 1-6 not started. Build continues in the IDE.

---

## 1. What we are building

A web app that lets anyone fill a form by speaking. The user uploads a photo of a form or fetches one from a small built-in library. The app asks one question at a time aloud. The user answers by voice, hears the answers read back, corrects them by voice and confirms. The app then shows the form with the answers written on it, so the person can copy them onto the paper form.

**One-line pitch:** Fill any form by speaking, at home or at your nearest service centre.

---

## 2. Features

### Must have
| # | Feature | Notes |
|---|---|---|
| F1 | Home screen with two options | Upload a form · Fetch a form |
| F2 | Language choice | Hindi and English (UI text, questions, read-aloud) |
| F3 | Fetch a form | Built-in library: bank account opening (sample) and old-age pension (civic add-on). User says or taps the name; keyword matching picks the form |
| F4 | One question at a time | Spoken aloud and shown in large text |
| F5 | Voice answers | Wispr Flow types into the focused answer box; browser mic button as backup; typing always works |
| F6 | Answer formatting | Dates to DD/MM/YYYY, digits only for numbers, phone and PIN length checks, names in English capitals where the form needs it |
| F7 | Number check | Aadhaar, account and phone numbers read back digit by digit with a yes / no confirm |
| F8 | Voice commands | "repeat", "skip", "back" (English and Hindi words) |
| F9 | Read-back and correction | App reads every answer; user says "change address" or taps a field to redo it |
| F10 | Confirm | Final yes before the result is shown |
| F11 | Filled form image | Answers drawn on the form image with Canvas, plus a large numbered answer list |
| F12 | Download, print, finish and clear | Clear wipes all answers from memory and returns to home |
| F13 | Upload a form: demo mode | No key set: clearly labelled "Demo mode: key not set. Your photo was not read; this sample form is used instead." |
| F14 | Upload a form: real mode | `GEMINI_API_KEY` set: server sends the photo to Gemini and gets the field list and positions |

### Only if time remains
| # | Feature |
|---|---|
| F15 | Add your own form (type or dictate field names) |
| F16 | Kiosk mode (larger buttons, auto-clear after finishing) |

### Finale / later (deck only)
Official website forms, PDFs, handwritten forms, more languages, exact layout filling for any form, help finding the right service, offline speech, service-centre pilots.

---

## 3. Tech stack

| Part | Choice |
|---|---|
| Screens | HTML, CSS, plain JavaScript (ES modules), no framework, no build step |
| Server | Node.js 20 + Express (Docker); same handler as a Vercel serverless function |
| Photo reading | Gemini API REST call (model set by `GEMINI_MODEL`, default a free-tier Flash model) |
| Voice input | Wispr Flow (types at cursor) · Web Speech API `SpeechRecognition` |
| Read-aloud | Browser `speechSynthesis` |
| Filled image | HTML Canvas |
| Form library | JSON files + form images in the repo |
| Storage | None. Answers live in browser memory only |
| Run | `docker-compose up` on port 3000 |
| Host | Vercel Hobby (free) |

---

## 4. Architecture

```
Browser (public/)                         Server
┌──────────────────────────────┐          ┌──────────────────────────┐
│ Home → Form source → Fill →  │  photo   │ POST /api/extract        │
│ Review → Result              │ ───────▶ │  no key → {mode:"demo"}  │
│ speechSynthesis (ask)        │          │  key → Gemini → fields   │
│ Web Speech / Wispr (answer)  │ ◀─────── │ GET /api/health          │
│ Canvas (filled image)        │  fields  └──────────────────────────┘
└──────────────────────────────┘
```

- Only the photo of the blank form goes to the server. **Answers never leave the browser.**
- The key exists only as a server environment variable. Never in the browser, never in GitHub.
- Browser shrinks the photo to about 1600 px JPEG before upload (keeps under Vercel's request size limit).

---

## 5. Folder structure

```
voice-form-filler/
├── public/
│   ├── index.html
│   ├── css/style.css
│   ├── js/
│   │   ├── app.js          # screens and state
│   │   ├── i18n.js         # Hindi / English strings
│   │   ├── voice.js        # speak, listen, command words
│   │   ├── format.js       # date, number, name formatting and checks
│   │   ├── forms.js        # load library, keyword match
│   │   ├── upload.js       # resize photo, call /api/extract
│   │   └── render.js       # draw answers on canvas, download, print
│   └── forms/
│       ├── bank-account.json + bank-account.png
│       └── old-age-pension.json + old-age-pension.png
├── api/
│   ├── extract.js          # Vercel function (shared handler)
│   └── health.js
├── lib/gemini.js           # Gemini call + response cleanup
├── server.js               # Express for Docker / local
├── Dockerfile
├── docker-compose.yml
├── .env.example
├── vercel.json
├── package.json
└── README.md
```

Sample form images: our own simple, clearly labelled sample layouts ("Sample form for demonstration"), not copies of a real bank's or government's form.

---

## 6. Form data format

```json
{
  "id": "old-age-pension",
  "title": { "en": "Old-Age Pension Application", "hi": "वृद्धावस्था पेंशन आवेदन" },
  "keywords": ["pension", "old age", "पेंशन", "वृद्धावस्था"],
  "image": "forms/old-age-pension.png",
  "fields": [
    {
      "id": "dob",
      "label": { "en": "Date of birth", "hi": "जन्म तिथि" },
      "question": { "en": "When were you born?", "hi": "आपका जन्म कब हुआ था?" },
      "type": "date",
      "box": { "x": 0.32, "y": 0.21, "w": 0.4, "h": 0.03 }
    }
  ]
}
```

Field types: `text`, `name`, `date`, `number`, `phone`, `aadhaar`, `pincode`, `choice`.
Box positions are fractions of the image size, so they work at any resolution. Gemini is asked to return the same shape.

---

## 7. User workflow

1. Open app, pick Hindi or English.
2. Choose **Upload a form** or **Fetch a form**.
   - Upload: take or pick a photo → server reads it (or demo mode) → user checks the field list.
   - Fetch: say or tap the form name → matching form opens.
3. App asks a question aloud and shows it.
4. User answers by Wispr Flow, mic button or typing. "repeat", "skip", "back" work.
5. App formats the answer; numbers are read back digit by digit for a yes / no.
6. Repeat for each field, then return to skipped ones.
7. Read-back of all answers; user corrects any by voice or tap.
8. User confirms.
9. Result: filled form image + numbered answers. Download or print.
10. Finish and clear.

---

## 8. Build order and timeline

| Step | Work | Target (IST) |
|---|---|---|
| 0 | Repo skeleton, Express server, Docker files; confirm `docker-compose up` shows a page | 29 Nov, 21:00 |
| 1 | Question and voice flow (F2, F4–F10) with one hard-coded form | 29 Nov, 23:30 |
| 2 | Form library and Fetch a form (F3), two sample forms | 30 Nov, 01:00 |
| 3 | Filled image, download, print, clear (F11, F12) | 30 Nov, 02:30 |
| 4 | Upload in demo mode (F13) | 30 Nov, 03:30 |
| 5 | Gemini real mode (F14) | 30 Nov, 05:00 |
| — | **You test** with Wispr Flow and browser mic; we fix bugs | 30 Nov, morning |
| 6 | README, `.env.example`, final Docker check | 30 Nov, 12:00 |
| 7 | Push to GitHub, you deploy on Vercel, add key | 30 Nov, 14:00 |
| 8 | Pitch deck PDF and demo video script | 30 Nov, 16:00 |
| 9 | You record and upload video | 30 Nov, 19:00 |
| 10 | Final checks, **submit** | by 30 Nov, 21:00 (3-hour buffer) |
| opt | F15, F16 only if steps 1–8 are done | — |

**Cut rule:** if behind schedule, drop from the bottom: F16, F15, then real Gemini mode (demo mode stays).

---

## 9. Submission checklist (from the Round 2 rules)

- [ ] Public GitHub repo
- [ ] `docker-compose.yml` starts the app with one command
- [ ] Port 3000 shows our app, not a default page
- [ ] Starts and shows main screen with no keys and no `.env`
- [ ] `.env.example` with placeholder values
- [ ] 300+ lines of our own code (expected: well over)
- [ ] YouTube demo, public or unlisted, 3 minutes or less
- [ ] Pitch deck PDF, key points written as text: problem and solution, users and numbers, dependencies and fallbacks, launch plan
- [ ] Optional live link on Vercel, tested in a private window on laptop and phone

---

## 10. Testing

- `docker-compose up` from a fresh clone with no `.env`: home screen loads, upload shows demo mode.
- Full flow in Chrome with mic, with Wispr Flow, and by typing only.
- Hindi flow: Wispr output in Devanagari and Roman script both accepted.
- Digit check on Aadhaar and phone; wrong-length numbers are caught.
- Filled image downloads and prints; clear wipes everything.
- Vercel: with and without the key; on a phone.

---

## 11. Risks and fallbacks

| Risk | Fallback |
|---|---|
| Browser mic not supported (Firefox, some phones) | Wispr Flow or typing; message shown |
| No Hindi voice installed for read-aloud | Text stays on screen; English voice offered |
| Gemini fails, slow or quota used up | Clear error, offer demo form or Fetch |
| Gemini misreads fields or positions | User checks field list; answers always in numbered list |
| Docker fails for judges | Tested early and again before submitting; no native dependencies |
| Mishearing a number | Digit-by-digit confirm |
| Free-tier Gemini data use | Blank forms only, stated in app and deck |

---

## 12. Your tasks

1. Create a public GitHub repo and send me the link (can come later; I start without it).
2. Test with Wispr Flow and the mic tomorrow morning.
3. Create a free Gemini key in Google AI Studio and add it in Vercel as `GEMINI_API_KEY`. Don't paste it in chat or commit it.
4. Deploy to Vercel (free Hobby).
5. Optional: send a blank form photo to test real upload.
6. Record the video, review the deck, submit.
