# Project context for Claude Code

**Current work (finale, from 8 Dec 2026): read `HANDOFF.md` first.** The notes below describe Round 2 and are out of date.

Read `plan.md` first. It is the approved plan (features, stack, architecture, folder layout, form JSON format, timeline, checklist, risks).

## What this is
Filee for the Scaler x Wispr Flow hackathon, Round 2 (team Token Titans, user: Mohamed Ashik S).
**Deadline: 30 Nov 2026, 11:59 pm IST, one submission only.** Aim to submit by 9 pm.
Theme: Everyday access for all (main); government / civic services is an add-on (old-age pension form, kiosk mode).

## Decisions already made
- Home screen has two options: **Upload a form** and **Fetch a form**.
- Fetch = built-in library (no live web search): bank account opening sample + old-age pension. Our own sample layouts, labelled as samples, not copies of real forms.
- Upload = photo of a blank form. No `GEMINI_API_KEY`: clearly labelled demo mode using a sample form. Key set (Vercel env var): Gemini reads the photo. Blank forms only (free-tier Gemini data may be used by Google).
- Output = filled form image drawn by our code on Canvas (not AI image generation) + numbered answer list, to copy onto the paper form.
- Voice input: Wispr Flow (user has it on laptop; it types at the cursor) + browser Web Speech API + typing fallback. Read-aloud via browser speechSynthesis. Hindi and English.
- Stack: plain HTML/CSS/JS (no framework, no build), Node + Express, Docker, Vercel free Hobby for the optional live link. No database; answers stay in browser memory.
- No API keys needed to start. `.env.example` with placeholders. Never commit a real key.
- Cut rule if behind: drop kiosk mode, then "add your own form", then real Gemini mode (demo stays).

## Round 2 rules (must pass)
Public GitHub repo; `docker-compose.yml` starting the app on a port (3000) that shows our app; starts with no keys and no `.env`; `.env.example`; ~300+ lines of own code; YouTube demo (<=3 min); pitch deck PDF with text (problem/solution, users and numbers, dependencies and what if they fail, launch plan); optional live link.

## Done so far (step 0)
- `server.js` (Express, serves `public/`, `/api/health`, `/api/extract`), `lib/extract.js` (returns `{mode:"demo"}` when no key), `lib/gemini.js` (PLACEHOLDER, throws), `api/health.js` and `api/extract.js` (Vercel functions), `Dockerfile`, `docker-compose.yml`, `.env.example`, `.gitignore`, `.dockerignore`, `vercel.json`, placeholder `public/index.html`.
- Tested: `node server.js` serves the page, `/api/health` returns demo mode, `/api/extract` returns demo with no key.
- **NOT tested: Docker.** The cloud sandbox had no Docker daemon. Run `docker compose up --build` on your machine and confirm http://localhost:3000 shows the app.

## Not started
Steps 1-6 of `plan.md`: voice/question flow, form library + Fetch, filled image, Upload demo mode, Gemini mode (`lib/gemini.js`), README, pitch deck, demo video script.

## Open items
- GitHub: the Claude cloud session could not push (403 on https://github.com/Mohamed-Ashik-S/Claudecontxt, which is empty). Push from the IDE instead.
- Repo must be public at submission, with `docker-compose.yml` at the root.
- User tasks: test with Wispr Flow and mic, optional Gemini key in Vercel env, deploy to Vercel, record video, submit.
