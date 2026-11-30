// Voice guide ("coach"): speaks a short instruction for the current screen, glows the button it
// is talking about, and shows the same sentence in a bar at the bottom. Made for people who may
// not be able to read the screen: they can hear what to tap, and see which button it is.
import { speak, cancelSpeech, canSpeak } from './voice.js';

const $ = (id) => document.getElementById(id);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

let token = 0; // bumping this cancels whatever guide is playing
let lit = [];

function clearGlow() {
  lit.forEach((el) => el.classList.remove('guide-target', 'guide-lift'));
  lit = [];
  const header = document.querySelector('.top');
  if (header) header.classList.remove('guide-lift');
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
    // Things that must stay bright while everything else is dimmed (for example the form while its steps are explained)
    const lifted = [].concat(step.lift || []).map((q) => document.querySelector(q)).filter((el) => el && el.offsetParent !== null);
    lifted.forEach((el) => el.classList.add('guide-lift'));
    lit = [...els, ...lifted];
    // The header is dimmed with the rest of the page. If the thing being pointed at lives in it, lift the header instead.
    const header = document.querySelector('.top');
    if (header && els.some((el) => header.contains(el))) header.classList.add('guide-lift');
    $('guide-dim').hidden = !els.length;
    // Usually bring the glowing element into view. A step can name something else to scroll to (the form, at the top).
    const scrollEl = step.scrollTo ? document.querySelector(step.scrollTo) : els[0];
    if (scrollEl) scrollEl.scrollIntoView({ block: step.scrollBlock || 'center', behavior: 'smooth' });
    if (step.onShow) step.onShow(); // for example: light up a region of the form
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
