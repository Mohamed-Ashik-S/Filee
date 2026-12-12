// Reads a photo of a BLANK form with the Gemini REST API and returns our form format.
// Only the photo is sent. Answers never reach the server.
const TYPES = ['text', 'name', 'date', 'number', 'phone', 'aadhaar', 'pincode', 'email', 'ifsc', 'choice'];
const MAX_FIELDS = 40;

const PROMPT = `You are reading a photo of a BLANK paper form. List every field a person must fill in, in reading order.
Skip office-use-only sections, instructions, signatures and photo boxes. Also skip cash or note-count tables (denominations like 2000, 500, 200, 100, coins, counts and their totals): the bank fills those.
Return ONLY JSON in this shape:
{"title_en": "form title in English", "title_hi": "form title in Hindi",
 "form_language": "hi if the form is printed only in Hindi, otherwise en",
 "fields": [{
   "label_en": "short field name", "label_hi": "same in Hindi",
   "question_en": "a short friendly question to ask the person aloud", "question_hi": "same in Hindi",
   "type": "one of: text, name, date, number, phone, aadhaar, pincode, email, ifsc, choice",
   "box_2d": [ymin, xmin, ymax, xmax],
   "label_box_2d": [ymin, xmin, ymax, xmax],
   "has_hint_text": false,
   "cells": 0,
   "options": [{"en": "...", "hi": "...", "box_2d": [ymin, xmin, ymax, xmax]}]
 }]}
Rules:
- label_box_2d is the printed label text of this field, tight around the words, on the same 0 to 1000 scale. A blank that follows its label is on the SAME printed line as the label, not the line below.
- box_2d is the EMPTY space where the answer should be written (not the printed label), as integers from 0 to 1000 relative to the image (0,0 is top-left).
- Use "name" for person names, "date" for dates, "phone" for mobile numbers, "aadhaar" for 12-digit Aadhaar, "pincode" for 6-digit PIN codes, "email" for email addresses, "ifsc" for bank IFSC codes, "number" for amounts or account numbers, "choice" only when the form lists options to tick (put them in "options"), otherwise "text".
- "options" only for choice fields. Each option's box_2d is the small circle or square printed next to that option, where a tick goes. For a choice field, box_2d covers all its options.
- If the answer space has printed hint text inside it (like "First", "City", "DD/MM/YYYY"), still give the whole space and set "has_hint_text": true. Otherwise false.
- "cells": if the answer space is divided into separate boxes for one character each, the number of boxes in that row; otherwise 0.
- For a dotted or underlined blank, box_2d spans from the line up to the height of the printed text beside it.
- Be precise: the box must not cover any printed label, and must sit right next to (or below) its own label.`;

const slug = (s) => String(s || '').toLowerCase().replace(/[^a-z0-9]+/g, '_').replace(/^_+|_+$/g, '').slice(0, 30);
const str = (v, fallback = '') => (typeof v === 'string' && v.trim() ? v.trim() : fallback);
const clamp01 = (n) => Math.min(1, Math.max(0, n));

function toBox(item) {
  let x, y, w, h;
  if (Array.isArray(item.box_2d) && item.box_2d.length === 4) {
    const [ymin, xmin, ymax, xmax] = item.box_2d.map(Number);
    x = xmin / 1000; y = ymin / 1000; w = (xmax - xmin) / 1000; h = (ymax - ymin) / 1000;
  } else if (item.box && typeof item.box === 'object') {
    ({ x, y, w, h } = item.box);
    [x, y, w, h] = [x, y, w, h].map(Number);
    if ([x, y, w, h].some((n) => n > 1)) { x /= 1000; y /= 1000; w /= 1000; h /= 1000; }
  } else {
    return null;
  }
  if (![x, y, w, h].every(Number.isFinite) || w <= 0 || h <= 0) return null;
  x = clamp01(x); y = clamp01(y);
  w = Math.min(w, 1 - x); h = Math.min(h, 1 - y);
  if (w < 0.01 || h < 0.003) return null;
  const r = (n) => +n.toFixed(4);
  return { x: r(x), y: r(y), w: r(w), h: r(h) };
}

// The reader places printed words more reliably than empty space. A blank that sits to the right
// of its label is on the label's line, so if the reader put it a line off, pull it back.
function alignToLabel(box, label) {
  if (!box || !label) return box;
  if (box.x < label.x + label.w * 0.8 || box.h > label.h * 2.5) return box; // not a same-line blank
  const off = Math.abs((box.y + box.h / 2) - (label.y + label.h / 2));
  if (off <= label.h * 0.6 || off >= label.h * 3) return box;
  return { ...box, y: +Math.max(0, label.y + label.h - box.h).toFixed(4) };
}

// Field skills: the rules a built-in form carries in its JSON, guessed for a photographed form from
// each field's label and type. Cash-count rows are dropped, today's date is filled, the amount in
// words follows the amount, and age follows the date of birth.
const SKIP_LABEL = /denomin|\bnotes?\b|\bcoins?\b|\bcount\b|\bpcs\b|pieces|for (bank|office) use|cashier|signature|नोट|सिक्के|हस्ताक्षर/i;
const NUMBER_ONLY_LABEL = /^\s*(₹|rs\.?)?\s*\d{1,4}\s*(x|×|\*)?\s*$/i;
const TODAY_LABEL = /date|दिनांक|तारीख|तिथि/i;
const NOT_TODAY_LABEL = /birth|dob|जन्म|issue|expir|valid|join|retire|marriage|death|from|till|since/i;
const WORDS_LABEL = /words|शब्दों|pay to me|sum of|rupees.*only/i;
const AMOUNT_LABEL = /amount|rupees|\brs\b|₹|राशि|रुपये|total/i;
const AGE_LABEL = /^\s*(age|आयु|उम्र)\b/i;
const DOB_LABEL = /birth|dob|जन्म/i;

function applyFieldSkills(fields) {
  const kept = fields.filter((f) => !SKIP_LABEL.test(f.label.en) && !NUMBER_ONLY_LABEL.test(f.label.en));
  const amount = kept.find((f) => f.type === 'number' && AMOUNT_LABEL.test(f.label.en) && !WORDS_LABEL.test(f.label.en));
  const dob = kept.find((f) => f.type === 'date' && DOB_LABEL.test(f.label.en));
  for (const f of kept) {
    if (f.type === 'date' && TODAY_LABEL.test(f.label.en) && !NOT_TODAY_LABEL.test(f.label.en)) f.derive = { as: 'today' };
    else if (amount && f !== amount && f.type !== 'number' && WORDS_LABEL.test(f.label.en)) f.derive = { from: amount.id, as: 'words', bare: true, rupees: true };
    else if (dob && f.type === 'number' && AGE_LABEL.test(f.label.en)) f.derive = { from: dob.id, as: 'age' };
  }
  return kept.length ? kept : fields;
}

// Turns the model's JSON into a safe form object. Exported for tests (no network needed).
function cleanForm(raw) {
  const list = Array.isArray(raw) ? raw : raw && raw.fields;
  if (!Array.isArray(list) || !list.length) throw new Error('no fields were found in the photo');

  const used = new Set();
  const fields = [];
  for (const item of list.slice(0, MAX_FIELDS)) {
    if (!item || typeof item !== 'object') continue;
    const en = str(item.label_en, str(item.label && item.label.en));
    if (!en) continue;
    const hi = str(item.label_hi, str(item.label && item.label.hi, en));
    const read = toBox(item);
    if (!read) continue;
    const box = item.type === 'choice' ? read : alignToLabel(read, toBox({ box_2d: item.label_box_2d }));
    const type = TYPES.includes(item.type) ? item.type : 'text';

    let id = slug(en) || `field_${fields.length + 1}`;
    while (used.has(id)) id += '_2';
    used.add(id);

    const f = {
      id,
      type,
      label: { en, hi },
      question: {
        en: str(item.question_en, str(item.question && item.question.en, `What is your ${en.toLowerCase()}?`)),
        hi: str(item.question_hi, str(item.question && item.question.hi, hi)),
      },
      box,
    };
    if (item.has_hint_text === true) f.hint = true;
    const cells = Number(item.cells);
    if (Number.isInteger(cells) && cells >= 4 && cells <= 40) f.cells = cells;
    if (type === 'choice') {
      const opts = (Array.isArray(item.options) ? item.options : [])
        .map((o) => (typeof o === 'string' ? { en: o, hi: o } : { en: str(o && o.en), hi: str(o && o.hi, str(o && o.en)) }))
        .filter((o) => o.en)
        .slice(0, 12)
        .map((o) => ({ en: o.en, hi: o.hi, aliases: [o.en.toLowerCase(), o.hi] }));
      if (opts.length < 2) f.type = 'text';
      else {
        f.options = opts;
        const boxes = {};
        (Array.isArray(item.options) ? item.options : []).forEach((o) => {
          const ob = o && typeof o === 'object' ? toBox(o) : null;
          const en = o && typeof o === 'object' ? str(o.en) : '';
          if (ob && en) boxes[en] = ob;
        });
        if (Object.keys(boxes).length) f.optionBoxes = boxes;
      }
    }
    fields.push(f);
  }
  if (!fields.length) throw new Error('no usable fields were found in the photo');
  const skilled = applyFieldSkills(fields);

  const titleEn = str(raw && raw.title_en, 'Uploaded form');
  return {
    id: 'uploaded',
    language: raw && raw.form_language === 'hi' ? 'hi' : 'en',
    title: { en: titleEn, hi: str(raw && raw.title_hi, titleEn) },
    keywords: [],
    fields: skilled,
  };
}

function stripDataUrl(image) {
  const m = /^data:([^;]+);base64,(.*)$/s.exec(image);
  return m ? { mimeType: m[1], data: m[2] } : { mimeType: null, data: image };
}

// The model's JSON can come back with extra text after it, or cut off part way through.
// Take the first complete object; if it was cut off, keep every field that arrived whole.
function parseJson(text) {
  const cleaned = String(text).trim().replace(/^```(?:json)?\s*/i, '').replace(/\s*```$/, '');
  try { return JSON.parse(cleaned); } catch { /* try harder below */ }
  const a = cleaned.indexOf('{');
  if (a < 0) throw new Error('the reader returned something that is not JSON');
  let depth = 0; let inStr = false; let esc = false; let lastFieldEnd = -1;
  for (let i = a; i < cleaned.length; i++) {
    const ch = cleaned[i];
    if (inStr) { if (esc) esc = false; else if (ch === '\\') esc = true; else if (ch === '"') inStr = false; continue; }
    if (ch === '"') inStr = true;
    else if (ch === '{' || ch === '[') depth++;
    else if (ch === '}' || ch === ']') {
      depth--;
      if (depth === 0) return JSON.parse(cleaned.slice(a, i + 1)); // first complete object
      if (depth === 2 && ch === '}') lastFieldEnd = i; // end of one item in "fields"
    }
  }
  // Cut off: close the fields list after the last complete field
  if (lastFieldEnd > 0) {
    try { return JSON.parse(`${cleaned.slice(a, lastFieldEnd + 1)}]}`); } catch { /* fall through */ }
  }
  throw new Error('the reader returned something that is not JSON');
}

// One attempt with one model. Returns the cleaned form or throws.
async function readOnce(model, thinking, timeoutMs, apiKey, mime, data) {
  const url = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent`;
  const generationConfig = { responseMimeType: 'application/json', temperature: 0.1, maxOutputTokens: 12000 };
  if (thinking) generationConfig.thinkingConfig = thinking;
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), timeoutMs);
  let res;
  try {
    res = await fetch(url, {
      method: 'POST',
      signal: ctrl.signal,
      headers: { 'Content-Type': 'application/json', 'x-goog-api-key': apiKey },
      body: JSON.stringify({ contents: [{ parts: [{ text: PROMPT }, { inline_data: { mime_type: mime, data } }] }], generationConfig }),
    });
  } catch (e) {
    throw new Error(e.name === 'AbortError' ? 'the reader took too long' : 'could not reach the reader');
  } finally {
    clearTimeout(timer);
  }
  if (!res.ok) {
    const msg = res.status === 429 ? 'the reader is busy, try again later'
      : (res.status === 400 || res.status === 403) ? 'the API key or model was rejected'
        : `reader error ${res.status}`;
    throw new Error(msg);
  }
  const body = await res.json();
  const text = (body.candidates?.[0]?.content?.parts || []).map((p) => p.text || '').join('');
  if (!text) throw new Error('the reader returned nothing');
  return cleanForm(parseJson(text));
}

// Reading a form is one call per form, so it uses a stronger model than the chat agent
// (it placed answers far better in our tests), with the fast model as a backup.
// Both must fit inside Vercel's 30 s function limit.
async function readFormWithGemini(image, mimeType, apiKey) {
  const { mimeType: m2, data } = stripDataUrl(image);
  const mime = m2 || mimeType || 'image/jpeg';
  const main = process.env.GEMINI_VISION_MODEL || 'gemini-3.8-flash';
  try {
    return await readOnce(main, { thinkingLevel: 'low' }, 18000, apiKey, mime, data);
  } catch (e) {
    console.error(`form reader: ${main} failed (${e.message}), trying the backup`);
    return readOnce('gemini-3.5-flash-lite', null, 10000, apiKey, mime, data);
  }
}

module.exports = { readFormWithGemini, cleanForm, applyFieldSkills, parseJson, PROMPT };
