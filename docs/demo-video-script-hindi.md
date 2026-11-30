# Demo video script: Hindi / Hinglish (target 2:55, hard limit 3:00)

Demo in **Hindi** with **Wispr Flow set to Hindi**, on the **AU Bank withdrawal slip** (the form where every field works in Hindi).
**Bold Devanagari** = what you actually say into Filee. Everything else is voice-over in Hinglish.

## Best way to record
1. **Record the screen first**, speaking only the bold Hindi lines (into Wispr Flow / the mic). The app's own voice is recorded too.
2. **Add the Hinglish voice-over afterwards** in your editor, on top of the silent parts. This avoids talking over the app's voice guide.
3. Or record in one go, and pause your narration whenever the app is speaking (marked "app bolega").

## Before you record (10 minutes)
- [ ] **Wispr Flow: language = Hindi** (in Wispr's own settings).
- [ ] **Chrome: allow the microphone** for the site beforehand, so no permission popup appears on camera.
- [ ] **Hindi voice installed on Windows** (Settings, Time & language, Speech) or the app cannot read questions aloud in Hindi.
- [ ] Use the live link (https://filee-public.vercel.app/) or `localhost:3000`. Chrome at 100% zoom, 1080p, other tabs closed.
- [ ] **Do one full dry run.** Wispr may type numbers as digits or as words; both work for the lines below.
- [ ] Made-up details only. Never show a real key, `.env`, or a real account number.

## What to SAY (read this card, you do not need to read Hindi)
Say these out loud in normal Hindi. Wispr Flow (set to Hindi) types the Devanagari for you. The Hindi text in the script table is only for reference.

| When | Say this (as you pronounce it) | Wispr / Filee will show |
|---|---|---|
| Language screen | **"Hindi"** (just the word) | app switches to Hindi |
| "Do you have Wispr Flow?" | **"haan"** | Wispr Flow is chosen |
| Keep-ready screen | **"main taiyaar hoon"** | the questions start |
| Question 1, name | **"Ramesh Kumar Singh"** | रमेश कुमार सिंह |
| Question 2, account number | **"ek, do, teen, chaar, paanch, chhah, saat, aath, nau, shunya, ek, do"** (say each digit with a small pause) | 123456789012 |
| "Is that correct?" | **"haan"** | the next question |
| Question 3, branch | **"Imphal Main Branch"** | इम्फाल मेन ब्रांच |
| Question 4, amount | **"paanch hazaar"** | 5000 |
| "Is that correct?" | **"haan"** | date and amount in words fill in |
| Review: click the box at the bottom first | **"shaakha badlo"** | asks the branch again |
| New branch | **"T Nagar"** | टी नगर |
| Review, all correct | **"haan"** | the filled form |

**Tips**
- Say the digits slowly, one at a time. "Zero" instead of "shunya" also works.
- If Wispr writes something odd, just say it again.
- Do not say big amounts in Hindi words like "das hazaar" (it is not understood). "paanch hazaar" is safe.

## Script

| Time | On screen | Voice-over (Hinglish) | Say into Filee |
|---|---|---|---|
| 0:00 to 0:15 | Landing page | "Namaste! Hum hain **Team Token Titans**, aur ye hai **Filee**. India mein bahut se log forms nahi bhar paate: chhota print, mushkil English, aur typing ki dikkat. Filee ka idea simple hai: aap bas bolo, form khud bhar jayega." | |
| 0:15 to 0:40 | Click **Get started**. Language screen (app bolega, dono cards chamakte hain), then the Wispr question | "**Get started** dabate hi Filee khud bolkar batata hai ki kya karna hai, aur jo button uske baare mein hai woh chamakta hai. Taaki jo padh nahi sakte, woh bhi sun kar chal sakein." (pause while the app speaks) "Main bas bol deta hoon, aur app Hindi mein aa gaya." | **"हिन्दी"**, then **"हाँ"** (when asked about Wispr Flow) |
| 0:40 to 1:00 | Home, then **Fetch a form**: four forms. Click **AU Bank Withdrawal Slip**. Keep-ready screen (app bolega) | "Ye chaaron forms ready hain. Manipur sarkar ki pension application aur AU Bank ki withdrawal slip asli blank forms hain, baaki do hamare sample hain. Hum withdrawal slip kholte hain. Shuru karne se pehle Filee batata hai ki kya saath rakhna hai: passbook aur ek pen." | **"मैं तैयार हूँ"** |
| 1:00 to 1:15 | Question 1. The slip is on the side | "Ab ek-ek sawaal. Filee puchta hai, main **Wispr Flow** se Hindi mein bolta hoon. Dekhiye, form saath-saath bhar raha hai." | **"रमेश कुमार सिंह"** |
| 1:15 to 1:35 | Question 2. Big digits, then the app reads them back | "Account number jaise numbers Filee **digit-digit bolkar dohrata** hai, kyunki ek galat digit se kaam atak sakta hai." | **"एक दो तीन चार पाँच छह सात आठ नौ शून्य एक दो"**, then **"हाँ"** |
| 1:35 to 1:42 | Question 3 | (silent, or) "Branch bhi bolkar." | **"इम्फाल मेन ब्रांच"** |
| 1:42 to 1:55 | Question 4. The date and "amount in words" fill themselves | "Amount ko Filee paise ki tarah bolta hai. Aur **aaj ki date** aur **rupaye shabdon mein** khud bhar jaate hain. Kuch likhna nahi padta." | **"पाँच हज़ार"**, then **"हाँ"** |
| 1:55 to 2:20 | Review page: form beside the answers. Hover 2 or 3 rows, then point at a field on the form. Click the box at the bottom first | "Ab check karne ki baari. Form saath mein dikhta hai. Kisi jawab par mouse le jao, to form par uski jagah chamak jaati hai. Kuch badalna ho to bas bolo. Naya jawab purane ko **replace** karta hai, jodta nahi." | **"शाखा बदलो"**, then **"टी नगर"**, then **"हाँ"** |
| 2:20 to 2:42 | Result: filled slip. The signature box glows. Click **Download**, then **Finish** | "Ye raha bhara hua form. Ab sirf **sign** karna baaki hai. Filee wahi dibba highlight karta hai. Download kar lo, print kar lo, aur **Finish** dabate hi sab kuch mit jaata hai. Aapke jawab kabhi server par nahi jaate, sirf aapke browser mein rehte hain." | |
| 2:42 to 2:55 | Back to the landing page or the closing frame with the links | "**Filee**: Hindi aur English mein, Wispr Flow, browser mic ya typing se. Live demo aur code ke links neeche hain. Dhanyavaad, Team Token Titans." | |

## Say these, avoid those
- **Safe to say:** names, digits (one by one or as a number), "पाँच हज़ार", "10 हज़ार", "हाँ / नहीं", "शाखा बदलो", "नाम बदलो", "राशि बदलो".
- **Avoid in Hindi:** big amounts in Hindi words such as "दस हज़ार" or "पचास हज़ार" (they are not understood; "पाँच हज़ार" works). IFSC codes and email addresses in Hindi (spoken Hindi letter names are not understood).
- **Do not use the Manipur form for the Hindi dictation.** Its address row has one box per letter, which breaks Hindi letters apart. Use it only to show the form list.
- If an answer is not accepted, say it again, or type that one answer. Filee moves on by itself about a second after Wispr types.

## If you run long
Cut the hover part of the review, then the branch change, then shorten the closing.
