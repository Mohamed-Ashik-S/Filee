// Generates public/forms/manipur-old-age-pension.json for the REAL blank form image
// public/forms/manipur-old-age-pension.jpg (page 1 of the Government of Manipur, Department of
// Social Welfare "Application form for Manipur Old Age Pension Scheme", a public blank form).
// Box positions below are in PDF points ([x, y, width, height]) measured from the PDF itself
// and converted to fractions of the page, so they work at any image size.
// Run: node tools/make-manipur-form.js
const fs = require('fs');
const path = require('path');

const PW = 595.276;
const PH = 841.89;
const frac = ([x, y, w, h]) => ({ x: +(x / PW).toFixed(5), y: +(y / PH).toFixed(5), w: +(w / PW).toFixed(5), h: +(h / PH).toFixed(5) });

const f = (id, type, en, hi, qen, qhi, box, extra = {}) => ({
  id, type, label: { en, hi }, question: { en: qen, hi: qhi }, box: frac(box), ...extra,
});
const ticks = (obj) => Object.fromEntries(Object.entries(obj).map(([k, v]) => [k, frac(v)]));

const GENDER = [
  { en: 'Male', hi: 'पुरुष', aliases: ['male', 'man', 'boy', 'purush', 'पुरुष', 'आदमी', 'लड़का'] },
  { en: 'Female', hi: 'महिला', aliases: ['female', 'woman', 'girl', 'mahila', 'stri', 'महिला', 'औरत', 'स्त्री', 'लड़की'] },
  { en: 'Transgender', hi: 'ट्रांसजेंडर', aliases: ['transgender', 'trans', 'third gender', 'other', 'ट्रांसजेंडर', 'अन्य'] },
];
const CATEGORY = [
  { en: 'SC', hi: 'अनुसूचित जाति', aliases: ['sc', 'scheduled caste', 'अनुसूचित जाति', 'एससी'] },
  { en: 'ST', hi: 'अनुसूचित जनजाति', aliases: ['st', 'scheduled tribe', 'अनुसूचित जनजाति', 'एसटी'] },
  { en: 'OBC', hi: 'ओबीसी', aliases: ['obc', 'other backward', 'ओबीसी'] },
  { en: 'Minority', hi: 'अल्पसंख्यक', aliases: ['minority', 'अल्पसंख्यक'] },
  { en: 'General', hi: 'सामान्य', aliases: ['general', 'samanya', 'सामान्य', 'जनरल'] },
];

const form = {
  id: 'manipur-old-age-pension',
  title: { en: 'Manipur Old Age Pension', hi: 'मणिपुर वृद्धावस्था पेंशन' },
  keywords: ['manipur', 'pension', 'old age', 'old-age', 'senior citizen', 'elderly', 'मणिपुर', 'पेंशन', 'वृद्धावस्था', 'बुढ़ापा', 'वृद्ध'],
  sample: false,
  badges: false,
  image: 'forms/manipur-old-age-pension.jpg',
  source: {
    name: 'Government of Manipur, Department of Social Welfare: Application form for Manipur Old Age Pension Scheme',
    url: 'https://www.socialwelfare.mn.gov.in/media/filer_public/4b/e2/4be2b004-5bf9-4d2c-8d04-107b0c1002cf/moap_forms.pdf',
  },
  fields: [
    f('full_name', 'name', 'Name of the applicant', 'आवेदक का नाम', 'What is your full name?', 'आपका पूरा नाम क्या है?', [181, 161, 182, 15]),
    f('gender', 'choice', 'Gender', 'लिंग', 'Are you male, female or transgender?', 'आप पुरुष हैं, महिला हैं या ट्रांसजेंडर?', [413, 164, 157, 17], {
      options: GENDER,
      optionBoxes: ticks({ Male: [413, 165, 15, 12], Female: [472, 165, 15, 12], Transgender: [555, 165, 15, 12] }),
    }),
    f('father_name', 'name', "Father's / husband's name", 'पिता / पति का नाम', "What is your father's or husband's name?", 'आपके पिता या पति का नाम क्या है?', [190, 181, 295, 15]),
    f('address', 'text', 'Full address', 'पूरा पता', 'What is your full address?', 'आपका पूरा पता क्या है?', [136, 207, 407, 17], {
      cells: 14,
      rows: [frac([136, 207, 407, 17]), frac([136, 231, 407, 17])],
    }),
    f('pincode', 'pincode', 'Pin code', 'पिन कोड', 'What is your 6 digit PIN code?', 'आपका 6 अंकों का पिन कोड क्या है?', [136, 258, 175, 17], { cells: 6 }),
    f('category', 'choice', 'Category', 'श्रेणी', 'Is your category SC, ST, OBC, Minority or General?', 'आपकी श्रेणी एससी, एसटी, ओबीसी, अल्पसंख्यक या सामान्य है?', [141, 291, 359, 17], {
      options: CATEGORY,
      optionBoxes: ticks({ SC: [141, 291, 29, 17], ST: [207, 291, 30, 17], OBC: [279, 291, 30, 17], Minority: [378, 291, 30, 17], General: [474, 291, 26, 17] }),
    }),
    f('aadhaar', 'aadhaar', 'Aadhaar number', 'आधार संख्या', 'What is your 12 digit Aadhaar number?', 'आपका 12 अंकों का आधार नंबर क्या है?', [263, 322, 209, 18], { cells: 12 }),
    f('mobile', 'phone', 'Mobile number', 'मोबाइल नंबर', 'What is your mobile number?', 'आपका मोबाइल नंबर क्या है?', [212, 343, 130, 16]),
    f('email', 'email', 'Email', 'ईमेल', 'What is your email address?', 'आपका ईमेल पता क्या है?', [380, 341, 160, 15]),
    f('bank_name', 'text', 'Bank name and branch', 'बैंक का नाम और शाखा', 'What is your bank name and branch?', 'आपके बैंक का नाम और शाखा क्या है?', [222, 359, 318, 17]),
    f('ifsc', 'ifsc', 'IFSC code', 'आईएफ़एससी कोड', 'What is the IFSC code of your bank branch? It is on your passbook.', 'आपके बैंक शाखा का आईएफ़एससी कोड क्या है? यह पासबुक पर लिखा होता है।', [136, 384, 319, 18], { cells: 11 }),
    f('bank_account', 'number', 'Account number', 'खाता संख्या', 'What is your bank account number?', 'आपका बैंक खाता नंबर क्या है?', [134, 415, 367, 18], { cells: 16 }),
    f('dob', 'date', 'Date of birth', 'जन्म तिथि', 'When were you born? Say the day, month and year.', 'आपका जन्म कब हुआ था? दिन, महीना और साल बताइए।', [140, 447, 193, 17], { cells: 8 }),
    f('age', 'number', 'Age', 'आयु', 'How old are you, in years?', 'आपकी उम्र कितने साल है?', [467, 447, 49, 17], { cells: 2, derive: { from: 'dob', as: 'age' } }),
    f('income', 'number', 'Annual income (Rs.)', 'वार्षिक आय (रु.)', 'What is your yearly income in rupees?', 'आपकी सालाना आय कितने रुपये है?', [168, 489, 82, 16]),
  ],
};

// Plain-language help for the questions people most often cannot answer from memory.
// Shown under the question ("Where do I find this?"). helpOpen = show it without being asked.
const HELP = {
  address: { en: 'Write it the way it is printed on your Aadhaar card.', hi: 'इसे वैसे ही बताइए जैसे आपके आधार कार्ड पर लिखा है।' },
  pincode: { en: 'A 6-digit number at the end of your address on your Aadhaar card, or on any letter sent to your home.', hi: 'आपके आधार कार्ड पर पते के अंत में या घर आई किसी चिट्ठी पर छपा 6 अंकों का नंबर।' },
  category: { en: 'Your caste or category certificate shows it. If you are not sure, tap “I don’t have this”. The office will confirm it.', hi: 'आपके जाति या श्रेणी प्रमाणपत्र पर लिखा होता है। पक्का न हो तो “मेरे पास नहीं है” दबाइए। कार्यालय पुष्टि कर लेगा।' },
  aadhaar: { en: 'A 12-digit number on the front of your Aadhaar card, below your photo. You can also see it in the mAadhaar app.', hi: 'आपके आधार कार्ड के आगे, फ़ोटो के नीचे छपा 12 अंकों का नंबर। यह mAadhaar ऐप में भी दिखता है।' },
  email: { en: 'Optional. If you do not have an email address, tap “I don’t have this”.', hi: 'वैकल्पिक। ईमेल न हो तो “मेरे पास नहीं है” दबाइए।' },
  bank_name: { en: 'Written on the first page of your bank passbook, along with the branch name.', hi: 'आपकी बैंक पासबुक के पहले पन्ने पर शाखा के नाम के साथ लिखा होता है।' },
  ifsc: { en: 'An 11-character code like SBIN0001234. Look on the first page of your passbook, or on a cheque, near the branch name. If you cannot find it, tap “I don’t have this”: the bank branch can tell you in a minute.', hi: 'SBIN0001234 जैसा 11 अक्षरों का कोड। पासबुक के पहले पन्ने पर या चेक पर शाखा के नाम के पास देखिए। न मिले तो “मेरे पास नहीं है” दबाइए: बैंक शाखा एक मिनट में बता देगी।' },
  bank_account: { en: 'On the first page of your passbook or on a cheque. It is not the 16 digits on your ATM card.', hi: 'पासबुक के पहले पन्ने पर या चेक पर लिखा होता है। यह ATM कार्ड पर छपे 16 अंक नहीं हैं।' },
  dob: { en: 'As written on your Aadhaar card or school certificate.', hi: 'जैसा आपके आधार कार्ड या स्कूल प्रमाणपत्र पर लिखा है।' },
  income: { en: 'Your family’s income for one year, in rupees. Your income certificate or ration card may show it. A fair estimate is fine; the office checks the certificate.', hi: 'आपके परिवार की एक साल की आय, रुपयों में। आय प्रमाणपत्र या राशन कार्ड पर दिखती हो सकती है। अंदाज़ा चलेगा; कार्यालय प्रमाणपत्र जाँच लेगा।' },
};
const HELP_OPEN = ['ifsc', 'bank_account'];
form.fields.forEach((fld) => { if (HELP[fld.id]) { fld.help = HELP[fld.id]; if (HELP_OPEN.includes(fld.id)) fld.helpOpen = true; } });

// "Keep these ready": taken from the form's own printed list of documents required
form.bring = [
  { en: 'Aadhaar card', hi: 'आधार कार्ड' },
  { en: 'Bank passbook (for the account number and IFSC code)', hi: 'बैंक पासबुक (खाता संख्या और आईएफ़एससी कोड के लिए)' },
  { en: 'Income certificate, or NFSA (ration) card', hi: 'आय प्रमाणपत्र, या NFSA (राशन) कार्ड' },
  { en: 'Age proof certificate', hi: 'आयु प्रमाणपत्र' },
  { en: 'Two passport-size photographs (for the paper form)', hi: 'दो पासपोर्ट साइज़ फ़ोटो (कागज़ी फ़ॉर्म के लिए)' },
];

const out = path.join(__dirname, '..', 'public', 'forms', `${form.id}.json`);
fs.writeFileSync(out, JSON.stringify(form, null, 2) + '\n', 'utf8');
console.log(`wrote ${form.id}: ${form.fields.length} fields`);
