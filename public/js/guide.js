// Voice guide ("coach"): speaks a short instruction for the current screen, glows the button it
// is talking about, and shows the same sentence in a bar at the bottom. Made for people who may
// not be able to read the screen: they can hear what to tap, and see which button it is.
import { speak, cancelSpeech, canSpeak } from './voice.js';

const $ = (id) => document.getElementById(id);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

let token = 0; // bumping this cancels whatever guide is playing
let lit = [];

function clearGlow() {
  lit.forEach((el) => el.classList.remove('guide-target'));
  lit = [];
  $('guide-dim').hidden = true;
}

export function stopGuide(hideBar = true) {
  token++;
  cancelSpeech();
  clearGlow();
  if (hideBar) $('coach').hidden = true;
}

export const guideRunning = () => !$('coach').hidden;

// steps: [{ sel: 'css selector' | [selectors], text, lang? }]  lang overrides the voice language for that step.
// Resolves true when finished, false if it was stopped or replaced.
export async function playGuide(steps, lang) {
  const mine = ++token;
  cancelSpeech();
  clearGlow();
  for (const step of steps) {
    if (mine !== token) return false;
    const els = [].concat(step.sel || [])
      .map((s) => document.querySelector(s))
      .filter((el) => el && el.offsetParent !== null); // only things that are on screen right now
    if (step.sel && !els.length) continue;
    clearGlow();
    els.forEach((el) => el.classList.add('guide-target'));
    lit = els;
    $('guide-dim').hidden = !els.length;
    if (els[0]) els[0].scrollIntoView({ block: 'center', behavior: 'smooth' });
    $('coach-text').textContent = step.text;
    $('coach').hidden = false;

    // Speak it. If speech is unavailable or blocked (browsers block it until the first tap), the
    // caption and glow still show, for long enough to read.
    const started = performance.now();
    if (canSpeak()) await speak(step.text, step.lang || lang);
    const minShow = step.minShow ?? Math.min(7000, Math.max(2200, step.text.length * 55));
    const left = minShow - (performance.now() - started);
    if (mine === token && left > 0) await sleep(left);
    if (mine !== token) return false;
    await sleep(350);
  }
  if (mine !== token) return false;
  clearGlow();
  setTimeout(() => { if (mine === token) $('coach').hidden = true; }, 2500);
  return true;
}
