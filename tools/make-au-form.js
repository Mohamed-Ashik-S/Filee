// Generates public/forms/au-withdrawal-slip.json for the REAL blank form image
// public/forms/au-withdrawal-slip.jpg (the bilingual "Withdrawal Slip / आहरण पर्ची" published by
// AU Small Finance Bank), CROPPED so the notes table (Denom / Count / Amount) on the right is gone: nothing says a
// customer fills that in. Box positions are PDF points ([x, y, width, height]) measured from the
// published PDF and converted to fractions of the page, so they work at any image size.
// Run: node tools/make-au-form.js
const fs = require('fs');
const path = require('path');

const PW = 620.3; // the picture is cropped to x = 0..620.3 pt: the notes table (Denom / Count / Amount) on the right is cut off
const PH = 255.118;
const frac = ([x, y, w, h]) => ({ x: +(x / PW).toFixed(5), y: +(y / PH).toFixed(5), w: +(w / PW).toFixed(5), h: +(h / PH).toFixed(5) });

const f = (id, type, en, hi, qen, qhi, box, extra = {}) => ({
  id, type, label: { en, hi }, question: { en: qen, hi: qhi }, box: frac(box), ...extra,
});

const form = {
  id: 'au-withdrawal-slip',
  title: { en: 'AU Bank Withdrawal Slip', hi: 'AU बैंक आहरण पर्ची' },
  keywords: ['withdraw', 'withdrawal', 'withdrawal slip', 'cash', 'take out money', 'withdraw money', 'au bank', 'au small finance', 'slip',
    'पैसे निकालना', 'पैसे निकालने', 'निकासी', 'नकद', 'आहरण', 'आहरण पर्ची'],
  sample: false,
  badges: false,
  image: 'forms/au-withdrawal-slip.jpg',
  source: {
    name: 'AU Small Finance Bank: Withdrawal Slip (English / Hindi), customer service forms',
    url: 'https://www.au.bank.in/pdfs/au-forms/customer-service-forms/Withdrawal-Slip-English-Hindi.pdf',
  },
  bring: [
    { en: 'Your bank passbook or cheque book (for your account number)', hi: 'आपकी बैंक पासबुक या चेक बुक (खाता संख्या के लिए)' },
    // The slip prints a signature box ("Signature(s) of ... Account Holder(s)"), so a pen is the one other thing it needs.
    { en: 'A pen, to sign the slip at the bank', hi: 'पर्ची पर बैंक में हस्ताक्षर करने के लिए एक कलम' },
  ],
  // What is left for the person to do by hand at the bank. The slip prints a signature box, so that is the one step.
  handSteps: [
    { id: 'sign', label: { en: 'Signature', hi: 'हस्ताक्षर' }, box: frac([242.7, 184, 376.9, 36.9]), // the empty signing box (between the lines at y 184 and 221), not the printed label strip under it
      text: { en: 'Sign here, as the account holder.', hi: 'खाताधारक के रूप में यहाँ हस्ताक्षर कीजिए।' } },
  ],
  fields: [
    f('full_name', 'name', 'Name of the account holder', 'खाताधारक का नाम', 'What is the account holder’s name?', 'खाताधारक का नाम क्या है?', [364, 41, 248, 29], {
      help: { en: 'Write it exactly as it is printed on your passbook.', hi: 'इसे वैसे ही बताइए जैसे आपकी पासबुक पर छपा है।' },
    }),
    f('bank_account', 'number', 'Account number', 'खाता क्रमांक', 'What is your bank account number?', 'आपका बैंक खाता नंबर क्या है?', [359.5, 77, 257, 29], {
      cells: 16,
      help: { en: 'On the first page of your passbook or on a cheque. It is not the 16 digits on your ATM card.', hi: 'पासबुक के पहले पन्ने पर या चेक पर लिखा होता है। यह ATM कार्ड पर छपे 16 अंक नहीं हैं।' },
      helpOpen: true,
    }),
    f('branch', 'text', 'Branch', 'शाखा', 'Which bank branch are you at?', 'आप किस बैंक शाखा में हैं?', [43, 82, 140, 15], {
      help: { en: 'The branch name is at the top of your passbook, or on the board outside the bank.', hi: 'शाखा का नाम आपकी पासबुक के ऊपर या बैंक के बाहर लगे बोर्ड पर लिखा होता है।' },
    }),
    f('amount', 'number', 'Amount (Rs.)', 'राशि (रु.)', 'How much money do you want to take out, in rupees?', 'आप कितने रुपये निकालना चाहते हैं?', [487, 161, 126, 16], {
      help: { en: 'Say how much money you want to take out, in rupees. For example: five thousand.', hi: 'बताइए कि आप कितने रुपये निकालना चाहते हैं। जैसे: पाँच हज़ार।' },
    }),
    // Worked out from the amount: "Please pay to me of Rupees ______ Only". "Only" is printed after the blank, so we end with "RUPEES".
    f('amount_words', 'text', 'Rupees (in words)', 'रुपये (शब्दों में)', 'What is the amount in words?', 'शब्दों में राशि क्या है?', [166, 127, 382, 15], {
      derive: { from: 'amount', as: 'words', bare: true, rupees: true },
    }),
    // Filled in automatically with today's date, over the printed DD | MM | YYYY
    f('date', 'date', 'Date', 'दिनांक', "What is today's date?", 'आज की तारीख क्या है?', [550, 18.5, 67, 13], {
      derive: { as: 'today' },
      erase: true,
    }),
  ],
};

const out = path.join(__dirname, '..', 'public', 'forms', `${form.id}.json`);
fs.writeFileSync(out, JSON.stringify(form, null, 2) + '\n', 'utf8');
console.log(`wrote ${form.id}: ${form.fields.length} fields`);
