# Filee: core idea

**Don't fill the form. Just talk to it.**

Filee is a voice helper on your phone that fills paper forms for you. You show it the form, talk to it in your own language, and get the form back filled in correctly, ready to sign and submit.

## The problem
Paper forms stand between people and the services they need: a pension, a bank withdrawal, a scholarship. Many people cannot fill them alone:
- the print is small and the language is formal English
- the questions use words like IFSC, KYC and nominee
- they do not know where to find answers such as an account number
- writing or typing is hard for them

So they depend on someone else, wait in a queue, and hand their personal details to a stranger.

## Who it is for
- Elderly people and people who find reading or writing hard
- People living where the form's language is not their own
- People who find writing or typing physically hard
- The helpers who serve them: service-centre operators, bank help desks, hospital and school offices

## How it works
1. **Talk:** open Filee and say what you need ("I want to take money out of my bank") or show it a blank paper form.
2. **Filee understands the form:** it recognises known forms, or reads a new one from the photo.
3. **A natural conversation:** Filee asks only for what is missing, in Hindi, English or a mix. You can give several details at once, correct anything, ask "what is IFSC?", or say "I don't know".
4. **It guides you:** for numbers it asks you to type them in, and it shows a picture of where to find each answer (for example, the account number on your passbook).
5. **It checks:** numbers are checked and read back, and nothing is final until you say yes.
6. **The filled form:** your answers are written on the photo of your own form, with the places to sign and attach highlighted. Share it as a PDF or print it.
7. **Next time is faster:** if you agree, Filee remembers your details on your phone and fills them in on the next form.

## What makes it different
- **Voice-first and natural.** One conversation, not a series of screens. It follows your language and your pace.
- **It finishes a real task.** Not a chatbot that explains a form, but a correctly filled form you can submit.
- **Accuracy before cleverness.** The AI suggests; our code checks every value; you confirm what matters.
- **Private where it counts.** Typed numbers such as Aadhaar and account numbers never reach any AI. Nothing is stored on our servers. Saved details stay on your own phone.
- **Built on Wispr Flow** for accurate dictation, including Hindi and Hinglish.

## Principles
1. Never guess a value. If unsure, ask.
2. The user is in control: confirm before finishing, change anything at any time.
3. Ask only what is needed. Never ask what can be worked out or is already known.
4. Speak plainly, kindly and briefly, in the user's language.
5. If something fails, fall back to a simpler mode and never lose the answers.
6. No advice on eligibility, money or law.

## How it is built (short)
- **Phone app** (installable web app) with one conversation screen: a talking orb, the live form and the camera.
- **Voice in:** Wispr Flow, with browser microphone and typing as backups.
- **Voice out:** a natural-sounding Indian voice service, with the phone's own voice as backup.
- **The agent:** an AI model that can only use a fixed set of tools (fill a field, open the camera, show a guide). Our code runs and checks every tool call.
- **Form skills:** each form has a guide written by an admin: its fields, checks, where to find each answer, which fields to type, and what to do by hand after.

## Today vs the finale
- **Today:** a working web app with 4 built-in forms, Hindi and English, voice answers, live filling, review and download, live online and runnable with Docker.
- **For the finale (13 Dec):** the natural voice agent, any form from a photo, typing for numbers, find-it guides, remembered details, a natural voice, all shown on a phone.

## Later
- Fully on-device version for privacy and poor network areas
- More Indian languages
- Service-centre dashboard
- WhatsApp access
- Form library grown with partner departments and banks
