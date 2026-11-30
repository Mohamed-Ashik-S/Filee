# Demo video script (target 2:45, hard limit 3:00)

The demo is built around the **real Manipur Old Age Pension form**: it shows the idea best, because the viewer sees a genuine government form get filled. Record the screen plus your voice, Chrome at 100% zoom. Upload to YouTube as **Public or Unlisted**.

**Before recording (3 min):**
- Run `npm start`, open http://localhost:3000, close other tabs.
- Wispr Flow running and tested. Speakers on so the questions are audible. Mic allowed in Chrome.
- Do one full dry run. The form has 15 questions, so in the video **speed up the middle** (video editor, 4x) or answer the easy ones quickly. Do not skip the number checks and the final result.
- Use made-up details only: Aadhaar 1234 5678 9012, mobile 98765 43210, IFSC SBIN0001234, account 123456789012, email ramesh@gmail.com. Never show a real key, `.env`, or real personal numbers.
- Have `docs/screenshot-filled-form.png` ready as a backup if something goes wrong.

| Time | On screen | Say |
|---|---|---|
| 0:00 to 0:20 | Landing page, then click **Get started** to open the language screen | "Forms are a wall for many people: small print, formal English, typing. About one in five Indians over seven cannot read, and 149 million people are over sixty. Filee lets anyone fill a form by speaking." |
| 0:20 to 0:35 | Click **English**, then the voice screen, click **Wispr Flow** | "First I choose a language, then how I want to speak: Wispr Flow, or the browser microphone." |
| 0:35 to 0:50 | Home, **Fetch a form**, say or type "pension". The real Manipur form opens | "I say 'pension', and it opens a real blank form from the Government of Manipur." |
| 0:50 to 1:20 | Answer name, gender ("male"), father's name, with Wispr Flow. Show the question read aloud | "One question at a time, read aloud. The real form is on the left, and watch: each answer is written onto it the moment I give it. I dictate with Wispr Flow." |
| 1:20 to 1:45 | Aadhaar: say it. The big digits appear. Say **no**, repeat, say **yes**. Then a short wrong phone number to show the error | "Aadhaar, phone, PIN and bank codes are read back digit by digit, because one wrong digit can delay a benefit. A short phone number is caught right away." |
| 1:35 to 1:45 | Before this, show the **Keep these ready** list for a moment when the form opens. At the IFSC question, show the help panel and tap **I don't have this** | "Most people do not know their IFSC code by heart. The app tells them what to keep ready, shows where to find each number, and lets them say I don't have this. We list it for them at the end." |
| 1:45 to 2:05 | Fast-forward through email ("ramesh at gmail dot com"), bank, IFSC ("S B I N zero zero zero one two three four"), account, date of birth, age, income | "Email, IFSC codes and dates are understood the way people say them." |
| 2:05 to 2:20 | Review screen. Type or say "change address", give a new one, then "yes" | "At the end I hear all my answers, say 'change address' to fix one, then confirm." |
| 2:20 to 2:45 | Result: the real form with ticks and boxes filled. Zoom on the ticked Male box, the Aadhaar cells and the address cells. Click **Download**, then **Finish and clear everything** | "My answers are written on the real form by our code: ticks in the right boxes, one letter per box. I copy it onto the paper form. Finish and clear wipes everything. Nothing is stored." |
| 2:45 to 2:55 | Header: switch to **हिन्दी**, show a Hindi question. Or show Upload in demo mode | "Hindi works end to end. Upload reads a photo of any blank form with Gemini, or runs in a clearly labelled demo mode." |
| 2:55 to 3:00 | Home screen | "Filee by Team Token Titans. Everyday access for all." |

**Optional second demo (20 seconds, great for showing it is general):** after the pension form, Fetch a form, say "withdraw money". The real **AU Bank withdrawal slip** opens (English and Hindi). Four questions only: name, account number, branch, amount. Say "fifty thousand" and watch "FIFTY THOUSAND" appear on the printed line, and today's date fill itself in. Say: "Amount in words and the date are worked out for you."

**Voice guide:** it talks on every new screen the first time, which will clash with your own narration. Before recording, either switch **Guide** off in the header, or keep it on for the first 15 seconds on purpose to show it ("the app talks the person through each screen, and they can just answer out loud"), then switch it off.

**If you run long:** drop the Hindi switch, then shorten the fast-forward part.
**Do not show:** your real API key, `.env`, real personal numbers, or a form with real details.
