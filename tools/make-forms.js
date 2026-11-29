// Generates the built-in sample forms: public/forms/<id>.json and public/forms/<id>.svg.
// The SVG and the JSON come from the same layout numbers, so answer boxes always line up.
// Run: node tools/make-forms.js
const fs = require('fs');
const path = require('path');

const OUT = path.join(__dirname, '..', 'public', 'forms');
const W = 1000;
const LABEL_X = 40;
const BOX_X = 360;
const BOX_W = 600;
const HEADER_H = 190;
const FOOTER_H = 90;
const ROW_GAP = 26;

const GENDER = [
  { en: 'Male', hi: 'पुरुष', aliases: ['male', 'man', 'boy', 'purush', 'पुरुष', 'आदमी', 'लड़का'] },
  { en: 'Female', hi: 'महिला', aliases: ['female', 'woman', 'girl', 'mahila', 'stri', 'महिला', 'औरत', 'स्त्री', 'लड़की'] },
  { en: 'Other', hi: 'अन्य', aliases: ['other', 'third gender', 'anya', 'अन्य', 'दूसरा'] },
];

const f = (id, type, en, hi, qen, qhi, extra = {}) => ({
  id, type, label: { en, hi }, question: { en: qen, hi: qhi }, ...extra,
});

const FORMS = [
  {
    id: 'bank-account',
    title: { en: 'Bank Account Opening', hi: 'बैंक खाता खोलना' },
    heading: 'SAMPLE BANK ACCOUNT OPENING FORM',
    keywords: ['bank', 'account', 'savings', 'current account', 'open account', 'बैंक', 'खाता', 'अकाउंट', 'खाता खोलना'],
    fields: [
      f('full_name', 'name', 'Full name', 'पूरा नाम', 'What is your full name?', 'आपका पूरा नाम क्या है?'),
      f('father_name', 'name', "Father's / spouse's name", 'पिता / जीवनसाथी का नाम', "What is your father's or spouse's name?", 'आपके पिता या जीवनसाथी का नाम क्या है?'),
      f('dob', 'date', 'Date of birth', 'जन्म तिथि', 'When were you born? Say the day, month and year.', 'आपका जन्म कब हुआ था? दिन, महीना और साल बताइए।'),
      f('gender', 'choice', 'Gender', 'लिंग', 'Are you male, female or other?', 'आप पुरुष हैं, महिला हैं या अन्य?', { options: GENDER }),
      f('mobile', 'phone', 'Mobile number', 'मोबाइल नंबर', 'What is your mobile number?', 'आपका मोबाइल नंबर क्या है?'),
      f('aadhaar', 'aadhaar', 'Aadhaar number', 'आधार संख्या', 'What is your 12 digit Aadhaar number?', 'आपका 12 अंकों का आधार नंबर क्या है?'),
      f('address', 'text', 'Address', 'पता', 'What is your full address?', 'आपका पूरा पता क्या है?', { tall: true }),
      f('pincode', 'pincode', 'PIN code', 'पिन कोड', 'What is your 6 digit PIN code?', 'आपका 6 अंकों का पिन कोड क्या है?'),
      f('occupation', 'text', 'Occupation', 'व्यवसाय', 'What work do you do?', 'आप क्या काम करते हैं?'),
      f('nominee', 'name', 'Nominee name', 'नामित व्यक्ति का नाम', 'Who is your nominee? Say their full name.', 'आपका नामित व्यक्ति कौन है? उनका पूरा नाम बताइए।'),
      f('account_type', 'choice', 'Account type', 'खाते का प्रकार', 'Do you want a savings account or a current account?', 'आप बचत खाता चाहते हैं या चालू खाता?', {
        options: [
          { en: 'Savings', hi: 'बचत', aliases: ['savings', 'saving', 'bachat', 'बचत'] },
          { en: 'Current', hi: 'चालू', aliases: ['current', 'chalu', 'चालू', 'करंट'] },
        ],
      }),
      f('deposit', 'number', 'Initial deposit (Rs.)', 'शुरुआती जमा (रु.)', 'How much money will you deposit to start?', 'शुरू करने के लिए आप कितने रुपये जमा करेंगे?'),
    ],
  },
  {
    id: 'old-age-pension',
    title: { en: 'Old-Age Pension Application', hi: 'वृद्धावस्था पेंशन आवेदन' },
    heading: 'SAMPLE OLD-AGE PENSION APPLICATION',
    keywords: ['pension', 'old age', 'old-age', 'senior', 'elderly', 'पेंशन', 'वृद्धावस्था', 'बुढ़ापा', 'वृद्ध'],
    fields: [
      f('full_name', 'name', 'Applicant full name', 'आवेदक का पूरा नाम', 'What is your full name?', 'आपका पूरा नाम क्या है?'),
      f('father_name', 'name', "Father's / husband's name", 'पिता / पति का नाम', "What is your father's or husband's name?", 'आपके पिता या पति का नाम क्या है?'),
      f('dob', 'date', 'Date of birth', 'जन्म तिथि', 'When were you born? Say the day, month and year.', 'आपका जन्म कब हुआ था? दिन, महीना और साल बताइए।'),
      f('gender', 'choice', 'Gender', 'लिंग', 'Are you male, female or other?', 'आप पुरुष हैं, महिला हैं या अन्य?', { options: GENDER }),
      f('aadhaar', 'aadhaar', 'Aadhaar number', 'आधार संख्या', 'What is your 12 digit Aadhaar number?', 'आपका 12 अंकों का आधार नंबर क्या है?'),
      f('mobile', 'phone', 'Mobile number', 'मोबाइल नंबर', 'What is your mobile number?', 'आपका मोबाइल नंबर क्या है?'),
      f('address', 'text', 'Village / town and address', 'गाँव / शहर और पता', 'What is your village or town and full address?', 'आपका गाँव या शहर और पूरा पता क्या है?', { tall: true }),
      f('pincode', 'pincode', 'PIN code', 'पिन कोड', 'What is your 6 digit PIN code?', 'आपका 6 अंकों का पिन कोड क्या है?'),
      f('category', 'choice', 'Category', 'श्रेणी', 'Is your category General, SC, ST or OBC?', 'आपकी श्रेणी सामान्य, अनुसूचित जाति, अनुसूचित जनजाति या ओबीसी है?', {
        options: [
          { en: 'General', hi: 'सामान्य', aliases: ['general', 'samanya', 'सामान्य', 'जनरल'] },
          { en: 'SC', hi: 'अनुसूचित जाति', aliases: ['sc', 'scheduled caste', 'अनुसूचित जाति', 'एससी'] },
          { en: 'ST', hi: 'अनुसूचित जनजाति', aliases: ['st', 'scheduled tribe', 'अनुसूचित जनजाति', 'एसटी'] },
          { en: 'OBC', hi: 'ओबीसी', aliases: ['obc', 'other backward', 'ओबीसी'] },
        ],
      }),
      f('income', 'number', 'Annual family income (Rs.)', 'वार्षिक पारिवारिक आय (रु.)', 'What is your yearly family income in rupees?', 'आपके परिवार की सालाना आय कितने रुपये है?'),
      f('bank_account', 'number', 'Bank account number', 'बैंक खाता संख्या', 'What is your bank account number?', 'आपका बैंक खाता नंबर क्या है?'),
    ],
  },
];

// Plain-language help for hard questions, and a "keep these ready" list (sample forms)
const HELP = {
  aadhaar: { en: 'A 12-digit number on the front of your Aadhaar card, below your photo.', hi: 'आपके आधार कार्ड के आगे, फ़ोटो के नीचे छपा 12 अंकों का नंबर।' },
  pincode: { en: 'A 6-digit number at the end of your address on your Aadhaar card, or on any letter sent to your home.', hi: 'आपके आधार कार्ड पर पते के अंत में या घर आई किसी चिट्ठी पर छपा 6 अंकों का नंबर।' },
  income: { en: 'Your family’s income for one year, in rupees. An income certificate or ration card may show it. A fair estimate is fine.', hi: 'आपके परिवार की एक साल की आय, रुपयों में। आय प्रमाणपत्र या राशन कार्ड पर दिखती हो सकती है। अंदाज़ा चलेगा।' },
  bank_account: { en: 'On the first page of your passbook or on a cheque. It is not the 16 digits on your ATM card.', hi: 'पासबुक के पहले पन्ने पर या चेक पर लिखा होता है। यह ATM कार्ड पर छपे 16 अंक नहीं हैं।' },
  nominee: { en: 'Someone you trust who should receive the money if something happens to you, for example your spouse or child.', hi: 'वह भरोसेमंद व्यक्ति जिसे आपको कुछ होने पर पैसा मिले, जैसे आपके जीवनसाथी या बच्चा।' },
};
const BRING = {
  'bank-account': [
    { en: 'Aadhaar card', hi: 'आधार कार्ड' },
    { en: 'Your mobile phone', hi: 'आपका मोबाइल फ़ोन' },
    { en: 'A passport-size photograph', hi: 'एक पासपोर्ट साइज़ फ़ोटो' },
  ],
  'old-age-pension': [
    { en: 'Aadhaar card', hi: 'आधार कार्ड' },
    { en: 'Bank passbook', hi: 'बैंक पासबुक' },
    { en: 'Income certificate or ration card', hi: 'आय प्रमाणपत्र या राशन कार्ड' },
  ],
};

const esc = (s) => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');

function build(form) {
  // Row layout: normal rows 52px tall, tall rows 110px
  let y = HEADER_H;
  const rows = form.fields.map((fld) => {
    const h = fld.tall ? 110 : 52;
    const row = { y, h };
    y += h + ROW_GAP;
    return row;
  });
  const H = y + FOOTER_H;

  let svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" font-family="Arial, Helvetica, sans-serif">\n`;
  svg += `<rect width="${W}" height="${H}" fill="#ffffff"/>\n`;
  svg += `<rect x="12" y="12" width="${W - 24}" height="${H - 24}" fill="none" stroke="#1f2a44" stroke-width="3"/>\n`;
  svg += `<rect x="12" y="12" width="${W - 24}" height="110" fill="#e8eefc" stroke="#1f2a44" stroke-width="3"/>\n`;
  svg += `<text x="${W / 2}" y="62" text-anchor="middle" font-size="32" font-weight="bold" fill="#1f2a44">${esc(form.heading)}</text>\n`;
  svg += `<text x="${W / 2}" y="98" text-anchor="middle" font-size="19" fill="#b3261e">Sample form for demonstration only. Not an official form.</text>\n`;
  svg += `<text x="${LABEL_X}" y="158" font-size="18" fill="#444">Write answers in the boxes in BLOCK LETTERS. Fields marked with a number match your answer list.</text>\n`;

  form.fields.forEach((fld, i) => {
    const r = rows[i];
    const labelY = r.y + Math.min(r.h, 52) / 2 + 7;
    svg += `<text x="${LABEL_X}" y="${labelY}" font-size="21" fill="#111"><tspan font-weight="bold">${i + 1}.</tspan> ${esc(fld.label.en)}</text>\n`;
    svg += `<rect x="${BOX_X}" y="${r.y}" width="${BOX_W}" height="${r.h}" fill="#fff" stroke="#1f2a44" stroke-width="2"/>\n`;
    if (fld.type === 'aadhaar' || fld.type === 'phone' || fld.type === 'pincode') {
      const n = fld.type === 'aadhaar' ? 12 : fld.type === 'phone' ? 10 : 6;
      const cw = BOX_W / n;
      for (let k = 1; k < n; k++) {
        svg += `<line x1="${BOX_X + k * cw}" y1="${r.y}" x2="${BOX_X + k * cw}" y2="${r.y + r.h}" stroke="#9aa5c0" stroke-width="1"/>\n`;
      }
    }
    if (fld.type === 'choice') {
      const hint = fld.options.map((o) => o.en).join(' / ');
      svg += `<text x="${BOX_X + BOX_W - 8}" y="${r.y + r.h - 7}" text-anchor="end" font-size="13" fill="#8a93a8">${esc(hint)}</text>\n`;
    }
  });

  svg += `<text x="${LABEL_X}" y="${H - 44}" font-size="20" fill="#111">Signature / thumb impression:</text>\n`;
  svg += `<line x1="330" y1="${H - 46}" x2="700" y2="${H - 46}" stroke="#1f2a44" stroke-width="2"/>\n`;
  svg += `</svg>\n`;

  const json = {
    id: form.id,
    title: form.title,
    keywords: form.keywords,
    sample: true,
    bring: BRING[form.id],
    image: `forms/${form.id}.svg`,
    fields: form.fields.map((fld, i) => {
      const { tall, ...rest } = fld;
      return {
        ...rest,
        ...(HELP[fld.id] ? { help: HELP[fld.id] } : {}),
        box: {
          x: +(BOX_X / W).toFixed(4),
          y: +(rows[i].y / H).toFixed(4),
          w: +(BOX_W / W).toFixed(4),
          h: +(rows[i].h / H).toFixed(4),
        },
      };
    }),
  };
  return { svg, json };
}

fs.mkdirSync(OUT, { recursive: true });
for (const form of FORMS) {
  const { svg, json } = build(form);
  fs.writeFileSync(path.join(OUT, `${form.id}.svg`), svg, 'utf8');
  fs.writeFileSync(path.join(OUT, `${form.id}.json`), JSON.stringify(json, null, 2) + '\n', 'utf8');
  console.log(`wrote ${form.id}: ${json.fields.length} fields`);
}
