// How answers sound when they are read aloud. Pure functions (no browser APIs), tested in Node.
//
// - Amounts are spoken as an amount:      50000       -> "fifty thousand rupees"
// - Identifiers keep digit-by-digit:       9876543210  -> "9, 8, 7, 6, ..."   (a wrong digit matters)
// - Dates are spoken as dates:             15/03/1950  -> "15 March 1950"
// - The review reads full sentences:       "Your name is Ramesh Kumar Singh."
import { amountInWords, speakableDigits, localValue, CONFIRM_TYPES } from './format.js';

const MONTHS = {
  en: ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'],
  hi: ['जनवरी', 'फ़रवरी', 'मार्च', 'अप्रैल', 'मई', 'जून', 'जुलाई', 'अगस्त', 'सितंबर', 'अक्टूबर', 'नवंबर', 'दिसंबर'],
};

const AMOUNT_ID = /^(income|amount|deposit)$/;
const AMOUNT_LABEL = /amount|income|rupees|deposit|salary|fee|राशि|आय|रुपये|जमा/i;
const AGE_LABEL = /^age$|\bage\b|आयु|उम्र/i;

// A number field that is money (not an account number or an age)
export const isAmount = (f) => f.type === 'number' && (AMOUNT_ID.test(f.id) || AMOUNT_LABEL.test((f.label && f.label.en) || ''));
const isAge = (f) => f.type === 'number' && (f.id === 'age' || AGE_LABEL.test((f.label && f.label.en) || ''));

export function spokenAmount(value, lang) {
  const n = Number(value);
  if (lang === 'hi') return `${n.toLocaleString('en-IN')} रुपये`; // a Hindi voice reads "50,000" as "पचास हज़ार"
  const words = amountInWords(value, { bare: true });
  return words ? `${words.toLowerCase()} rupees` : `${n} rupees`;
}

export function spokenDate(value, lang) {
  const m = /^(\d{2})\/(\d{2})\/(\d{4})$/.exec(value || '');
  if (!m) return value;
  return `${Number(m[1])} ${MONTHS[lang === 'hi' ? 'hi' : 'en'][Number(m[2]) - 1]} ${m[3]}`;
}

// "ramesh@gmail.com" -> "ramesh at gmail dot com"
export const spokenEmail = (value) => value.replace(/@/g, ' at ').replace(/\./g, ' dot ');

// The answer as it should sound
export function spokenValue(field, value, lang) {
  if (!value) return '';
  if (isAmount(field)) return spokenAmount(value, lang);
  if (field.type === 'date') return spokenDate(value, lang);
  if (isAge(field)) return String(Number(value));
  if (field.type === 'email') return spokenEmail(value);
  if (CONFIRM_TYPES.includes(field.type)) return speakableDigits(value); // phone, Aadhaar, PIN, account, IFSC
  if (field.type === 'choice') return localValue(field, value, lang);
  return value.toLowerCase(); // names and addresses were stored in CAPITALS; a voice reads them more naturally in lower case
}

// Full sentences for the review. {v} is the spoken answer.
const SENTENCES = {
  full_name: { en: 'Your name is {v}.', hi: 'आपका नाम {v} है।' },
  father_name: { en: 'Your father’s or husband’s name is {v}.', hi: 'आपके पिता या पति का नाम {v} है।' },
  dob: { en: 'You were born on {v}.', hi: 'आपका जन्म {v} को हुआ था।' },
  gender: { en: 'You are {v}.', hi: 'आप {v} हैं।' },
  mobile: { en: 'Your mobile number is {v}.', hi: 'आपका मोबाइल नंबर {v} है।' },
  aadhaar: { en: 'Your Aadhaar number is {v}.', hi: 'आपका आधार नंबर {v} है।' },
  address: { en: 'Your address is {v}.', hi: 'आपका पता {v} है।' },
  pincode: { en: 'Your PIN code is {v}.', hi: 'आपका पिन कोड {v} है।' },
  category: { en: 'Your category is {v}.', hi: 'आपकी श्रेणी {v} है।' },
  email: { en: 'Your email address is {v}.', hi: 'आपका ईमेल पता {v} है।' },
  bank_name: { en: 'Your bank and branch is {v}.', hi: 'आपका बैंक और शाखा {v} है।' },
  ifsc: { en: 'Your I F S C code is {v}.', hi: 'आपका आईएफ़एससी कोड {v} है।' },
  bank_account: { en: 'Your account number is {v}.', hi: 'आपका खाता नंबर {v} है।' },
  age: { en: 'Your age is {v} years.', hi: 'आपकी उम्र {v} साल है।' },
  income: { en: 'Your yearly income is {v}.', hi: 'आपकी सालाना आय {v} है।' },
  branch: { en: 'The branch is {v}.', hi: 'शाखा {v} है।' },
  amount: { en: 'You want to take out {v}.', hi: 'आप {v} निकालना चाहते हैं।' },
  occupation: { en: 'Your work is {v}.', hi: 'आपका काम {v} है।' },
  nominee: { en: 'Your nominee is {v}.', hi: 'आपके नामित व्यक्ति {v} हैं।' },
  account_type: { en: 'It is a {v} account.', hi: 'यह {v} खाता है।' },
  deposit: { en: 'You will deposit {v}.', hi: 'आप {v} जमा करेंगे।' },
};

export function sentenceFor(field, value, lang) {
  const l = lang === 'hi' ? 'hi' : 'en';
  const v = spokenValue(field, value, l);
  const tpl = SENTENCES[field.id];
  if (tpl) return tpl[l].replace('{v}', v);
  const label = (field.label && (field.label[l] || field.label.en)) || '';
  return `${label}: ${v}.`; // a form we have no wording for (for example one read by Gemini)
}

// ---- Steps the person does by hand on the paper form (for example the signature on a withdrawal slip) ----
export function handStepText(step, lang) {
  return step.text[lang === 'hi' ? 'hi' : 'en'];
}
