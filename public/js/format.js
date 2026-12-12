// Answer formatting, validation and voice-command parsing. Pure functions, no browser APIs,
// so the same file is unit-tested in Node (tests/logic.test.js).

const DEV_DIGITS = '०१२३४५६७८९';
export const toAsciiDigits = (s) => String(s).replace(/[०-९]/g, (d) => DEV_DIGITS.indexOf(d));

// Spoken digits (English, Hindi in Devanagari and Roman letters)
const WORD_DIGITS = {
  zero: 0, oh: 0, one: 1, two: 2, three: 3, four: 4, five: 5, six: 6, seven: 7, eight: 8, nine: 9,
  shunya: 0, ek: 1, do: 2, teen: 3, char: 4, chaar: 4, paanch: 5, panch: 5, chhe: 6, che: 6, chhah: 6, saat: 7, aath: 8, nau: 9,
  'शून्य': 0, 'ज़ीरो': 0, 'जीरो': 0, 'एक': 1, 'दो': 2, 'तीन': 3, 'चार': 4, 'पांच': 5, 'पाँच': 5,
  'छह': 6, 'छः': 6, 'छे': 6, 'छ': 6, 'सात': 7, 'आठ': 8, 'नौ': 9,
};
const MULTIPLIERS = {
  thousand: 1000, hazaar: 1000, hazar: 1000, 'हज़ार': 1000, 'हजार': 1000,
  lakh: 100000, lakhs: 100000, lac: 100000, 'लाख': 100000,
  crore: 10000000, 'करोड़': 10000000, 'करोड': 10000000,
};

const tokens = (text) => toAsciiDigits(text).toLowerCase().split(/[\s,.\-/:;]+/).filter(Boolean);

// "9 8 7 6", "double 5", "९८७६" -> "9876"
export function digitsFrom(text) {
  const t = tokens(text);
  let out = '';
  for (let i = 0; i < t.length; i++) {
    const w = t[i];
    if (/^\d+$/.test(w)) { out += w; continue; }
    if (w === 'double' || w === 'triple' || w === 'डबल' || w === 'ट्रिपल') {
      const times = w === 'triple' || w === 'ट्रिपल' ? 3 : 2;
      const next = t[i + 1];
      const d = /^\d$/.test(next) ? next : (next in WORD_DIGITS ? String(WORD_DIGITS[next]) : null);
      if (d !== null) { out += d.repeat(times); i++; }
      continue;
    }
    if (w in WORD_DIGITS) out += WORD_DIGITS[w];
  }
  return out;
}

export function speakableDigits(value) {
  return String(value).split('').join(', ');
}

const MONTHS = {
  jan: 1, january: 1, feb: 2, february: 2, mar: 3, march: 3, apr: 4, april: 4, may: 5, jun: 6, june: 6,
  jul: 7, july: 7, aug: 8, august: 8, sep: 9, sept: 9, september: 9, oct: 10, october: 10,
  nov: 11, november: 11, dec: 12, december: 12,
  'जनवरी': 1, 'फरवरी': 2, 'फ़रवरी': 2, 'मार्च': 3, 'अप्रैल': 4, 'मई': 5, 'जून': 6, 'जुलाई': 7, 'अगस्त': 8,
  'सितंबर': 9, 'सितम्बर': 9, 'अक्टूबर': 10, 'अक्तूबर': 10, 'नवंबर': 11, 'नवम्बर': 11, 'दिसंबर': 12, 'दिसम्बर': 12,
};

const pad = (n, len = 2) => String(n).padStart(len, '0');

function validDate(d, m, y) {
  if (!(y >= 1900 && y <= 2100 && m >= 1 && m <= 12 && d >= 1)) return false;
  const dt = new Date(y, m - 1, d);
  return dt.getFullYear() === y && dt.getMonth() === m - 1 && dt.getDate() === d;
}

function fullYear(y, now = new Date()) {
  if (y >= 100) return y;
  return y <= now.getFullYear() % 100 ? 2000 + y : 1900 + y;
}

// Returns "DD/MM/YYYY" or null
export function parseDate(text, now = new Date()) {
  const t = toAsciiDigits(text).toLowerCase().replace(/(\d+)(st|nd|rd|th)\b/g, '$1').replace(/[,]/g, ' ');
  const ws = t.split(/[\s/.\-]+/).filter(Boolean);
  const monthWord = ws.find((w) => w in MONTHS);
  const nums = (t.match(/\d+/g) || []);

  let d, m, y;
  if (monthWord) {
    m = MONTHS[monthWord];
    const ints = nums.map(Number);
    const yearIdx = nums.findIndex((n) => n.length === 4);
    if (yearIdx >= 0) {
      y = ints[yearIdx];
      d = ints.find((_, i) => i !== yearIdx);
    } else if (ints.length >= 2) {
      d = ints[0];
      y = fullYear(ints[1], now);
    }
  } else if (nums.length >= 3) {
    [d, m] = nums.map(Number);
    y = fullYear(Number(nums[2]), now);
  } else if (nums.length === 1 && nums[0].length === 8) {
    d = Number(nums[0].slice(0, 2));
    m = Number(nums[0].slice(2, 4));
    y = Number(nums[0].slice(4));
  } else {
    // spoken digits like "one five zero three one nine five zero"
    const ds = digitsFrom(text);
    if (ds.length === 8) {
      d = Number(ds.slice(0, 2)); m = Number(ds.slice(2, 4)); y = Number(ds.slice(4));
    }
  }
  if (!validDate(d, m, y)) return null;
  return `${pad(d)}/${pad(m)}/${y}`;
}

function parseAmount(text) {
  const t = tokens(text);
  let mult = 1;
  for (const w of t) if (w in MULTIPLIERS) mult = MULTIPLIERS[w];
  const digits = digitsFrom(text.replace(/(\d),(?=\d{2,3}\b)/g, '$1'));
  if (!digits) return '';
  if (mult > 1) return String(Number(digits) * mult);
  return digits;
}

function parsePhone(text) {
  let d = digitsFrom(text);
  if (d.length === 12 && d.startsWith('91')) d = d.slice(2);
  else if (d.length === 11 && d.startsWith('0')) d = d.slice(1);
  return d;
}

function matchOption(field, text) {
  const q = text.trim().toLowerCase();
  if (!q) return null;
  const opts = field.options || [];
  if (/^\d$/.test(toAsciiDigits(q))) {
    const i = Number(toAsciiDigits(q)) - 1;
    if (opts[i]) return opts[i];
  }
  // Exact match beats "answer contains option" beats "option contains answer"
  let best = null;
  let bestScore = 0;
  for (const o of opts) {
    const names = [o.en, o.hi, ...(o.aliases || [])].map((s) => s.toLowerCase());
    for (const n of names) {
      let score = 0;
      if (q === n) score = 1000;
      else if (n.length > 2 && q.includes(n)) score = 100 + n.length;
      else if (q.length > 2 && n.includes(q)) score = q.length;
      if (score > bestScore) { best = o; bestScore = score; }
    }
  }
  return best;
}

// "S B I N zero zero one two" -> "SBIN0012" (letters and spoken digits, spaces removed)
export function spellOut(text) {
  return tokens(text).map((w) => (w in WORD_DIGITS ? String(WORD_DIGITS[w]) : w.replace(/[^a-z0-9]/g, ''))).join('').toUpperCase();
}

// "ramesh at gmail dot com" -> "ramesh@gmail.com"
export function parseEmail(text) {
  let s = toAsciiDigits(text).toLowerCase().trim();
  if (!s.includes('@')) s = s.replace(/\s+(?:at the rate(?: of)?|at|एट द रेट|एट)\s+/g, '@');
  s = s.replace(/\s+(?:dot|डॉट|डाट)\s+/g, '.').replace(/\s+/g, '').replace(/[.,]+$/, '');
  return s;
}

// Types whose value is read back character by character and confirmed with yes / no
export const CONFIRM_TYPES = ['phone', 'aadhaar', 'pincode', 'number', 'ifsc'];

// Validate and format one answer. Returns { ok:true, value } or { ok:false, error } (error is an i18n key).
export function validateAnswer(field, raw, now = new Date()) {
  const text = String(raw || '').trim();
  if (!text) return { ok: false, error: 'errEmpty' };
  switch (field.type) {
    case 'date': {
      const v = parseDate(text, now);
      if (!v) return { ok: false, error: 'errDate' };
      if (/dob|birth/i.test(field.id)) {
        const [d, m, y] = v.split('/').map(Number);
        if (new Date(y, m - 1, d) > now) return { ok: false, error: 'errFuture' };
      }
      return { ok: true, value: v };
    }
    case 'phone': {
      const v = parsePhone(text);
      if (!/^[6-9]\d{9}$/.test(v)) return { ok: false, error: 'errPhone' };
      return { ok: true, value: v };
    }
    case 'aadhaar': {
      const v = digitsFrom(text);
      if (!/^\d{12}$/.test(v)) return { ok: false, error: 'errAadhaar' };
      return { ok: true, value: v };
    }
    case 'pincode': {
      const v = digitsFrom(text);
      if (!/^\d{6}$/.test(v)) return { ok: false, error: 'errPincode' };
      return { ok: true, value: v };
    }
    case 'email': {
      const v = parseEmail(text);
      if (!/^[^@\s]+@[^@\s]+\.[^@\s]{2,}$/.test(v)) return { ok: false, error: 'errEmail' };
      return { ok: true, value: v };
    }
    case 'ifsc': {
      const v = spellOut(text);
      if (!/^[A-Z]{4}0[A-Z0-9]{6}$/.test(v)) return { ok: false, error: 'errIfsc' };
      return { ok: true, value: v };
    }
    case 'number': {
      const v = parseAmount(text);
      if (!v || v.length > 18) return { ok: false, error: 'errNumber' };
      return { ok: true, value: v };
    }
    case 'name': {
      const v = text.replace(/[0-9०-९_@#$%^*=+<>{}[\]|\\~`"]/g, ' ').replace(/\s+/g, ' ').trim().toUpperCase();
      if (v.length < 2 || !/\p{L}/u.test(v)) return { ok: false, error: 'errName' };
      return { ok: true, value: v };
    }
    case 'choice': {
      const o = matchOption(field, text);
      if (!o) return { ok: false, error: 'errChoice' };
      return { ok: true, value: o.en };
    }
    default:
      return { ok: true, value: text.replace(/\s+/g, ' ').toUpperCase() }; // forms ask for BLOCK LETTERS
  }
}

// Age in whole years from "DD/MM/YYYY" (null if it cannot be worked out)
export function ageFromDob(dob, now = new Date()) {
  const m = /^(\d{2})\/(\d{2})\/(\d{4})$/.exec(dob || '');
  if (!m) return null;
  const [d, mo, y] = [Number(m[1]), Number(m[2]), Number(m[3])];
  let age = now.getFullYear() - y;
  if (now.getMonth() + 1 < mo || (now.getMonth() + 1 === mo && now.getDate() < d)) age -= 1;
  return age >= 0 && age <= 130 ? age : null;
}

const ONES = ['', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten', 'Eleven', 'Twelve',
  'Thirteen', 'Fourteen', 'Fifteen', 'Sixteen', 'Seventeen', 'Eighteen', 'Nineteen'];
const TENS = ['', '', 'Twenty', 'Thirty', 'Forty', 'Fifty', 'Sixty', 'Seventy', 'Eighty', 'Ninety'];
const below100 = (n) => (n < 20 ? ONES[n] : `${TENS[Math.floor(n / 10)]}${n % 10 ? ' ' + ONES[n % 10] : ''}`);
const below1000 = (n) => (n >= 100 ? `${ONES[Math.floor(n / 100)]} Hundred${n % 100 ? ' ' + below100(n % 100) : ''}` : below100(n));

// 50000 -> "FIFTY THOUSAND RUPEES ONLY" (Indian system: thousand, lakh, crore). null if not a sensible amount.
export function amountInWords(value, opts = {}) {
  const n = Number(value);
  if (!Number.isSafeInteger(n) || n <= 0 || n >= 1e10) return null;
  const parts = [];
  const crore = Math.floor(n / 1e7);
  const lakh = Math.floor((n % 1e7) / 1e5);
  const thousand = Math.floor((n % 1e5) / 1e3);
  const rest = n % 1e3;
  if (crore) parts.push(`${below1000(crore)} Crore`);
  if (lakh) parts.push(`${below100(lakh)} Lakh`);
  if (thousand) parts.push(`${below100(thousand)} Thousand`);
  if (rest) parts.push(below1000(rest));
  const words = parts.join(' ');
  // bare: the form already prints "Rupees" before the blank and "Only" after it. rupees: still add "Rupees" after the amount.
  return (opts.bare ? (opts.rupees ? `${words} Rupees` : words) : `${words} Rupees Only`).toUpperCase();
}

export function todayDdMmYyyy(now = new Date()) {
  const p = (x) => String(x).padStart(2, '0');
  return `${p(now.getDate())}/${p(now.getMonth() + 1)}/${now.getFullYear()}`;
}

// Text shown to the person and drawn on the form
export function displayValue(field, value) {
  if (!value) return '';
  if (field.type === 'aadhaar') return value.replace(/(\d{4})(?=\d)/g, '$1 ');
  if (field.type === 'phone') return value.replace(/(\d{5})(?=\d)/g, '$1 ');
  return value;
}

// Choice answers are stored in English; show the Hindi label when the UI is in Hindi
export function localValue(field, value, lang) {
  if (field.type === 'choice' && lang === 'hi') {
    const o = (field.options || []).find((x) => x.en === value);
    if (o) return o.hi;
  }
  return displayValue(field, value);
}

// ---- Voice commands ----
const clean = (s) => toAsciiDigits(s).toLowerCase().replace(/[.,!?।"'’]/g, '').replace(/\s+/g, ' ').trim();

const COMMANDS = {
  repeat: ['repeat', 'repeat that', 'repeat question', 'again', 'say again', 'say that again', 'once more', 'दोबारा', 'फिर से', 'फिर से बोलो', 'दोहराओ', 'दोहराइए', 'repeat karo', 'phir se', 'dobara'],
  skip: ['skip', 'skip this', 'next', 'pass', 'छोड़ो', 'छोड़ दो', 'छोड़ें', 'आगे', 'अगला', 'chhodo', 'agla', 'aage'],
  back: ['back', 'go back', 'previous', 'पीछे', 'वापस', 'पिछला', 'peeche', 'pichla', 'wapas'],
  yes: ['yes', 'yeah', 'yep', 'correct', 'right', 'ok', 'okay', 'confirm', 'confirmed', 'done', 'submit', 'all correct', 'that is correct', 'thats correct', 'haan', 'han', 'ha', 'sahi', 'theek', 'theek hai', 'हाँ', 'हां', 'हा', 'जी हाँ', 'जी हां', 'सही', 'ठीक', 'ठीक है', 'सब सही', 'पक्का', 'कन्फर्म'],
  help: ['help', 'help me', 'where', 'where is it', 'where do i find it', 'where do i find this', 'what is this', 'what is that', 'how', 'i need help', 'मदद', 'मदद करो', 'मदद चाहिए', 'कहाँ मिलेगा', 'कहां मिलेगा', 'यह क्या है', 'madad', 'kahan milega'],
  later: ['i dont know', 'i do not know', 'dont know', 'no idea', 'not sure', 'i dont have it', 'i do not have it', 'i dont have this', 'dont have it', 'i dont remember', 'i forgot', 'later', 'पता नहीं', 'नहीं पता', 'मालूम नहीं', 'नहीं मालूम', 'मेरे पास नहीं है', 'याद नहीं', 'बाद में', 'pata nahi', 'maloom nahi', 'baad mein'],
  no: ['no', 'nope', 'wrong', 'incorrect', 'not correct', 'nahi', 'nahin', 'galat', 'नहीं', 'नही', 'गलत', 'ग़लत', 'नहीं नहीं'],
};

export function parseCommand(text) {
  const c = clean(text);
  if (!c) return null;
  for (const [name, list] of Object.entries(COMMANDS)) {
    if (list.includes(c)) return name;
  }
  return null;
}

// "change address", "edit 3", "बदलो पता" -> index of the field, or -1
const STOP = new Set(['change', 'edit', 'correct', 'fix', 'redo', 'update', 'my', 'the', 'field', 'please', 'to', 'of',
  'badlo', 'badal', 'badlen', 'badlein', 'badalna', 'badalo', 'sudharo', 'karo', 'ka', 'ki', 'mera', 'meri', 'बदलो', 'बदलें', 'बदल', 'सुधारो', 'सुधारें', 'ठीक', 'करो', 'कीजिए', 'का', 'की', 'मेरा', 'मेरी']);

// Hindi typed in Roman letters ("shaakha badlo") -> the Devanagari word used in the labels
const ROMAN_HI = {
  shaakha: 'शाखा', ब्रांच: 'शाखा', branch: 'शाखा', shakha: 'शाखा', shaka: 'शाखा', saakha: 'शाखा',
  naam: 'नाम', nam: 'नाम', khata: 'खाता', khaata: 'खाता', account: 'खाता',
  rashi: 'राशि', raashi: 'राशि', paisa: 'राशि', paise: 'राशि',
  hastakshar: 'हस्ताक्षर', sign: 'हस्ताक्षर', tareekh: 'तारीख', tarikh: 'तारीख', taareekh: 'तारीख',
  pata: 'पता', umra: 'आयु', umar: 'आयु', age: 'आयु', aayu: 'आयु', ayu: 'आयु', janmatithi: 'जन्म', mobile: 'मोबाइल', phone: 'फ़ोन',
};

export function findFieldByText(fields, text, lang = 'en') {
  const q = clean(text);
  const m = q.match(/\b(\d{1,2})\b/);
  if (m) {
    const i = Number(m[1]) - 1;
    if (i >= 0 && i < fields.length) return i;
  }
  const words = q.split(' ').filter((w) => w && !STOP.has(w) && !/^\d+$/.test(w)).map((w) => ROMAN_HI[w] || w);
  if (!words.length) return -1;
  let best = -1;
  let bestScore = 0;
  fields.forEach((fld, i) => {
    const label = clean(`${fld.label.en} ${fld.label.hi || ''} ${fld.id.replace(/_/g, ' ')}`);
    const labelWords = label.split(' ');
    let score = 0;
    for (const w of words) {
      if (w.length < 2) continue;
      // A whole-word match counts double, so "खाता" (account) picks "खाता क्रमांक" and not "खाताधारक का नाम" (account holder's name)
      if (labelWords.includes(w)) score += w.length * 2;
      else if (label.includes(w)) score += w.length;
    }
    if (score > bestScore) { bestScore = score; best = i; }
  });
  return best;
}

// Does the text look like it is asking to change something? (used in the review step)
export function isChangeRequest(text) {
  const c = clean(text);
  return /\b(change|edit|correct|fix|redo|update|badlo|badal|badlen|badlein|badalo|badalna|sudharo)\b/.test(c) || /(बदलो|बदलें|बदल|सुधारो|सुधारें|ठीक करो)/.test(c);
}

const HINDI_NUMBERS = ['', 'एक', 'दो', 'तीन', 'चार', 'पाँच', 'छह', 'सात', 'आठ', 'नौ', 'दस', 'ग्यारह', 'बारह', 'तेरह', 'चौदह', 'पंद्रह', 'सोलह', 'सत्रह', 'अठारह', 'उन्नीस', 'बीस', 'इक्कीस', 'बाईस', 'तेईस', 'चौबीस', 'पच्चीस', 'छब्बीस', 'सत्ताईस', 'अट्ठाईस', 'उनतीस', 'तीस', 'इकतीस', 'बत्तीस', 'तैंतीस', 'चौंतीस', 'पैंतीस', 'छत्तीस', 'सैंतीस', 'अड़तीस', 'उनतालीस', 'चालीस', 'इकतालीस', 'बयालीस', 'तैंतालीस', 'चवालीस', 'पैंतालीस', 'छियालीस', 'सैंतालीस', 'अड़तालीस', 'उनचास', 'पचास', 'इक्यावन', 'बावन', 'तिरपन', 'चौवन', 'पचपन', 'छप्पन', 'सत्तावन', 'अट्ठावन', 'उनसठ', 'साठ', 'इकसठ', 'बासठ', 'तिरसठ', 'चौंसठ', 'पैंसठ', 'छियासठ', 'सड़सठ', 'अड़सठ', 'उनहत्तर', 'सत्तर', 'इकहत्तर', 'बहत्तर', 'तिहत्तर', 'चौहत्तर', 'पचहत्तर', 'छिहत्तर', 'सतहत्तर', 'अठहत्तर', 'उनासी', 'अस्सी', 'इक्यासी', 'बयासी', 'तिरासी', 'चौरासी', 'पचासी', 'छियासी', 'सत्तासी', 'अट्ठासी', 'नवासी', 'नब्बे', 'इक्यानवे', 'बानवे', 'तिरानवे', 'चौरानवे', 'पचानवे', 'छियानवे', 'सत्तानवे', 'अट्ठानवे', 'निन्यानवे'];

// 15000 -> "पंद्रह हज़ार रुपये", for a form written in Hindi
export function hindiAmountInWords(value, { bare = false } = {}) {
  const n = Number(value);
  if (!Number.isSafeInteger(n) || n <= 0 || n >= 1e10) return null;
  const parts = [];
  const part = (count, unit) => {
    if (!count) return;
    parts.push(`${count < 100 ? HINDI_NUMBERS[count] : hindiAmountInWords(count, { bare: true }).replace(' रुपये', '')} ${unit}`);
  };
  part(Math.floor(n / 1e7), 'करोड़');
  part(Math.floor((n % 1e7) / 1e5), 'लाख');
  part(Math.floor((n % 1e5) / 1e3), 'हज़ार');
  part(Math.floor((n % 1e3) / 100), 'सौ');
  if (n % 100) parts.push(HINDI_NUMBERS[n % 100]);
  return `${parts.join(' ')} रुपये${bare ? '' : ' मात्र'}`;
}
