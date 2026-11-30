# Filee

**Fill any form by speaking, at home or at your nearest service centre.**
**Demo video (YouTube): https://youtu.be/kPdlIxu9Dns**


**Live demo: https://filee-public.vercel.app/** (best in Chrome or Edge, on a laptop or a phone). To run it yourself: `docker compose up --build`, then open http://localhost:3000.

Built by Team Token Titans for the Scaler × Wispr Flow hackathon (theme: Everyday access for all, with a government / civic services add-on).

Many people find paper forms hard: small print, unfamiliar words, typing in English. Filee asks one question at a time, aloud, in Hindi or English. You answer by speaking (Wispr Flow, the browser microphone) or typing. It reads your answers back, lets you correct them by voice, then shows the form with your answers written on it so you can copy them onto the paper form.

## Run it (Docker)

```bash
docker compose up --build
```

Open http://localhost:3000. No `.env` file and no API keys are needed.

Without Node or Docker: `npm install && npm start`.

## What it does

| | |
|---|---|
| **For people who do not know the answers** | Before the first question the app lists what to keep ready (for the Manipur form, taken from the form's own "Documents required" box). Hard questions (Aadhaar, IFSC code, account number, PIN, income, category) have a plain-language "Where do I find this?" panel that can be read aloud, and IFSC and account number open it by default. Saying or tapping "I don't have this" (or "I don't know") leaves the field blank without nagging, and the result screen lists every blank field with where to find it. |
| **Live form while you answer** | The question screen is split: the actual form on the left, the question on the right. The field being asked is highlighted, and each answer is written onto the form (and fades in) as soon as you give it. On phones a zoomed strip of the current field sits above the question. |
| **Landing page** | The first thing people see: what Filee is, why forms are a wall (19.1% of people aged 7+ in India cannot read and write, 149 million are 60 or older; sources on the page), how it works in four steps, what it does, and who it is for. **Get started** opens the language screen. It is in Hindi and English. |
| **Voice guide for people who cannot read the screens** | On each screen the first time it is shown, a voice (in the chosen language) says what to do while the button it means glows and the same sentence shows in a bar at the bottom: language, "Do you have Wispr Flow?", "pick from a list or take a photo?", what to keep ready, how to answer, how to check, how to print. On the first three screens you can just answer out loud ("English" / "Hindi", "yes" / "no", "list" / "photo") and it moves on by itself. The **Guide** switch in the header turns the guide off (remembered on that device) and the **Voice guide** button plays the current screen again. Any tap or key press stops it, so it never talks over you. |
| **Check your answers, with the form** | The review page shows the actual form beside your answers. Hover, focus or tap an answer and its place on the form lights up; touch a field on the form and its answer lights up. The highlight is an overlay, so downloaded and printed copies stay clean. |
| **By-hand steps** | The result screen lists what is left to do by hand on the paper form (on the AU withdrawal slip: the signature), reads it aloud, and lights up that part of the form. The slip's notes table (Denom / Count / Amount) is cropped out of the picture, because nothing says a customer fills it in. |
| **Setup steps** | First choose a language (English or Hindi), then how you will speak: **Wispr Flow** (types into the answer box and the app moves on by itself about a second after dictation; our mic buttons are hidden) or the **browser microphone** (listens automatically after each question). You can switch any time. |
| **Kiosk mode** | A tick box on the home screen. Bigger text and buttons, and everything clears after 2 minutes of no activity or after Finish, then returns to the language screen for the next person. |
| **Fetch a form** | Say or tap a name ("pension", "bank account"). Four built-in forms: two **real blank forms** (the Manipur Old Age Pension application, and the **AU Small Finance Bank withdrawal slip**, English and Hindi) and two of our own sample layouts (bank account opening, old-age pension). On the withdrawal slip the date and the "amount in words" fill themselves in. |
| **Works on real forms** | On the Manipur form the app ticks the right box (Male / Female, SC / ST / OBC), writes one character per printed cell (Aadhaar, IFSC, account number, date of birth, address) and writes free text on the dotted lines. It also understands spoken email ("ramesh at gmail dot com") and IFSC codes ("S B I N zero zero zero one two three four"). |
| **Upload a form** | Take or pick a photo of a **blank** form. With no key set, the app shows a clearly labelled **demo mode** banner (not spoken aloud), does not read the photo, and opens a built-in form (picked from the file name, otherwise the Manipur pension form). With `GEMINI_API_KEY` set, Gemini reads the photo and returns the field list and positions. |
| **One question at a time** | Spoken aloud and shown in large text. Hindi and English. |
| **Voice input** | [Wispr Flow](https://wisprflow.ai) (types into the focused answer box), the browser microphone (Web Speech API), or plain typing. All three work. |
| **Voice commands** | "repeat", "skip", "back" (and Hindi: "दोबारा", "छोड़ो", "पीछे"). Skipped questions are asked once more at the end. |
| **Smart formatting** | Dates become DD/MM/YYYY. Spoken digits ("nine eight seven…", "९८७…", "double five") become numbers. Names go in capitals. Age is worked out from the date of birth, so it is never asked (it updates if you change the date). "5 thousand" becomes 5000. |
| **Number safety** | Aadhaar (12 digits), mobile (10 digits, starts 6-9) and PIN (6 digits) are length-checked and read back digit by digit for a yes / no. |
| **Review and correct** | All answers are shown and can be read aloud. Say "change address" or tap Change. |
| **Filled form** | Answers are drawn on the form image with Canvas (not AI image generation), plus a large numbered answer list. Download, print or copy. |
| **Finish and clear** | Wipes all answers from the browser and returns home. |

## Privacy

- Answers live only in browser memory. They are never sent to the server and never saved.
- The only thing that can leave the browser is the photo of a **blank** form, and only when a Gemini key is configured. Free-tier Gemini data may be used by Google, so never upload a form that already has personal details on it. The app says this on the upload screen.
- The API key exists only as a server environment variable. It is never in the browser or in this repo.

## Optional: real form reading with Gemini

```bash
cp .env.example .env      # then put your key in .env
docker compose up --build
```

Get a free key from Google AI Studio. `GEMINI_MODEL` is optional (default `gemini-2.5-flash`). Health check: `GET /api/health` returns `{"mode":"demo"}` or `{"mode":"real"}`.

## Deploy on Vercel (optional live link)

Settings (already in `vercel.json`): Framework Preset **Other**, no build command, output directory `public`. The Express `server.js` is only for Docker and local runs; on Vercel the `api/` folder becomes the serverless functions. Use a public GitHub repo, import it in Vercel, and add `GEMINI_API_KEY` only if you want real photo reading. Check `/api/health` after deploying.

Import the repo in Vercel (free Hobby plan). The `api/` folder is served as serverless functions and `public/` as static files. Add `GEMINI_API_KEY` under Environment Variables to switch Upload from demo to real mode. Use Chrome or Edge for the best voice support.

## Tests

```bash
npm test
```

Unit tests cover date, number, phone, Aadhaar and PIN parsing, name formatting, choice matching, voice commands, form matching, sample-form integrity and cleaning of Gemini output (no network or key needed).

## Project layout

```
public/            the app (plain HTML, CSS, ES modules, no build step)
  js/app.js          screens and state
  js/format.js       formatting, validation, voice commands
  js/voice.js        read-aloud and microphone
  js/forms.js        form library and keyword matching
  js/upload.js       photo resize and /api/extract call
  js/render.js       draws answers on the form (Canvas), download, copy
  js/i18n.js         Hindi / English interface text
  forms/             sample forms (JSON + SVG), generated by tools/make-forms.js
lib/               shared server code (extract handler, Gemini call)
api/               Vercel functions
server.js          Express server for Docker / local
tests/             unit tests
```

To change the sample forms, edit `tools/make-forms.js` and run `node tools/make-forms.js`. The picture and the answer-box positions are generated together so they always line up.

The real form's box positions are in `tools/make-manipur-form.js` (measured from the PDF, in points), run with `node tools/make-manipur-form.js`.

## Third-party form and attribution

`public/forms/manipur-old-age-pension.jpg` is page 1 of the blank "Application form for Manipur Old Age Pension Scheme", published by the Government of Manipur, Department of Social Welfare:
https://www.socialwelfare.mn.gov.in/media/filer_public/4b/e2/4be2b004-5bf9-4d2c-8d04-107b0c1002cf/moap_forms.pdf

It is included only to demonstrate the app on a real form. We do not own it and have not checked its reuse terms. It is unmodified except for being rendered to an image. The app only writes the user's answers on top of it in the browser, as a helper copy to transcribe onto the original paper form. If the department objects or you prefer not to ship it, delete the image and `manipur-old-age-pension.json`, and remove its id from `LIBRARY_IDS` in `public/js/forms.js`. The app works without it.

`public/forms/au-withdrawal-slip.jpg` is the blank bilingual "Withdrawal Slip / आहरण पर्ची" published by AU Small Finance Bank:
https://www.au.bank.in/pdfs/au-forms/customer-service-forms/Withdrawal-Slip-English-Hindi.pdf

Same terms as above: shown only to demonstrate the app, we are not affiliated with the bank, reuse terms not checked, rendered to an image without changes, and answers are written on top in the browser only. A real slip from a branch must still be filled by hand and signed. To remove it, delete the image and `au-withdrawal-slip.json` and take its id out of `LIBRARY_IDS`. Box positions are in `tools/make-au-form.js` (run `node tools/make-au-form.js`).

## Submission material

- `docs/pitch-deck.pdf` (text-based, 9 slides). Source: `docs/pitch-deck.html`. To rebuild: open it in Chrome and print to PDF at 1280x720, no margins.
- `docs/demo-video-script.md`: shot-by-shot script for the 3-minute YouTube demo.

## Voice guide notes

- Browsers block speech until the person has tapped once. The landing page comes first, so by the time the language screen opens the person has already tapped **Get started** and the guide can speak.
- The spoken replies use the browser microphone, so Chrome asks for microphone permission. If it is blocked, the buttons still work.
- The only thing remembered on the device is the guide on/off switch. Answers are never stored.

## Known limits

- Browser microphone input needs Chrome or Edge (Safari and Firefox lack full support). Wispr Flow and typing work everywhere.
- Hindi read-aloud needs a Hindi voice installed on the device. If there is none, questions stay on screen.
- Real-mode box positions come from Gemini and can be slightly off, so the numbered answer list is always shown next to the picture.
- Printed or typed blank forms only. Handwritten forms and PDFs are future work. Only two real forms are mapped by hand today; for any other photo the app relies on Gemini to find the fields.
- The real Manipur form prints 11 Aadhaar cells for a 12-digit number (a quirk of the original form), so the 12 digits are spaced evenly across that row.

## Licence

MIT, see [LICENSE](LICENSE). Copyright (c) 2026 Team Token Titans. The third-party forms keep their original owners' rights (see the attribution above).
