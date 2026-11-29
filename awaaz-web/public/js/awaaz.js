// DhanPath Awaaz: language, number and intent logic.
// Pure functions, no DOM: the browser app and the Node tests import this file.
// Ported from the DhanPath Flutter app (lib/services/awaaz/).

export const LANGS = {
  hi: { code: 'hi', speech: 'hi-IN', label: 'हिन्दी' },
  gu: { code: 'gu', speech: 'gu-IN', label: 'ગુજરાતી' },
  en: { code: 'en', speech: 'en-IN', label: 'English' },
};

// ───────────────────────── numbers ─────────────────────────

const SCRIPT_UNITS = {
  // Hindi
  'एक': 1, 'दो': 2, 'तीन': 3, 'चार': 4, 'पाँच': 5, 'पांच': 5, 'छह': 6, 'छः': 6,
  'छे': 6, 'सात': 7, 'आठ': 8, 'नौ': 9, 'दस': 10, 'ग्यारह': 11, 'बारह': 12,
  'तेरह': 13, 'चौदह': 14, 'पंद्रह': 15, 'पन्द्रह': 15, 'सोलह': 16, 'सत्रह': 17,
  'अठारह': 18, 'उन्नीस': 19, 'बीस': 20, 'पच्चीस': 25, 'तीस': 30, 'चालीस': 40,
  'पचास': 50, 'साठ': 60, 'सत्तर': 70, 'अस्सी': 80, 'नब्बे': 90, 'डेढ़': 1.5,
  'डेढ': 1.5, 'ढाई': 2.5,
  // Gujarati
  'એક': 1, 'બે': 2, 'ત્રણ': 3, 'ચાર': 4, 'પાંચ': 5, 'છ': 6, 'સાત': 7, 'આઠ': 8,
  'નવ': 9, 'દસ': 10, 'અગિયાર': 11, 'બાર': 12, 'પંદર': 15, 'વીસ': 20, 'પચ્ચીસ': 25,
  'ત્રીસ': 30, 'ચાલીસ': 40, 'પચાસ': 50, 'સાઠ': 60, 'સિત્તેર': 70, 'એંસી': 80,
  'નેવું': 90, 'દોઢ': 1.5, 'અઢી': 2.5,
};

// Also ordinary words ("do", "one"): numbers only before a multiplier/rupee word.
const LATIN_UNITS = {
  ek: 1, do: 2, teen: 3, tin: 3, char: 4, chaar: 4, paanch: 5, panch: 5, pach: 5,
  chhe: 6, chhah: 6, saat: 7, aath: 8, nau: 9, nav: 9, das: 10, bees: 20, vees: 20,
  pachees: 25, pachchis: 25, tees: 30, trees: 30, chalis: 40, chaalis: 40,
  pachas: 50, pachaas: 50, sattar: 70, assi: 80, nabbe: 90, dedh: 1.5, dhai: 2.5,
  adhi: 2.5, one: 1, two: 2, three: 3, four: 4, five: 5, six: 6, seven: 7,
  eight: 8, nine: 9, ten: 10, twenty: 20, thirty: 30, forty: 40, fifty: 50,
  sixty: 60, seventy: 70, eighty: 80, ninety: 90,
};

const MULTIPLIERS = {
  'सौ': 100, 'सो': 100, 'हज़ार': 1000, 'हजार': 1000, 'लाख': 100000,
  'સો': 100, 'હજાર': 1000, 'લાખ': 100000,
  sau: 100, so: 100, hundred: 100, hazaar: 1000, hazar: 1000, hajar: 1000,
  hajaar: 1000, thousand: 1000, lakh: 100000,
};

const FUSED_HUNDREDS = { 'બસો': 200, 'બસ્સો': 200, 'बसो': 200, 'बस्सो': 200, 'દોઢસો': 150, 'અઢીસો': 250, 'पांचसौ': 500, 'पाँचसौ': 500 };
const HALF = new Set(['साढ़े', 'साढे', 'સાડા', 'sadhe', 'saade', 'sade']);
const RUPEE_WORDS = new Set([
  'रुपये', 'रुपए', 'रुपया', 'रूपये', 'રૂપિયા', 'રૂપિયો', 'rupees', 'rupee', 'rupaye',
  'rupay', 'rupiya', 'rupiye', 'rs', 'rs.', '₹', 'रूपिया', 'रुपिया',
]);
const AMBIGUOUS_SCRIPT = new Set(['दो', 'नौ', 'બાર', 'નવ', 'છ', 'ચાર']);
const STANDALONE = new Set(['सौ', 'हज़ार', 'हजार', 'સો', 'હજાર']);
const EDGE_PUNCT = /^[,.!?।;:"“”]+|[,.!?।;:"“”]+$/g;

export function asciiDigits(text) {
  return text.replace(/[०-९]/g, (d) => String(d.charCodeAt(0) - 0x0966))
    .replace(/[૦-૯]/g, (d) => String(d.charCodeAt(0) - 0x0AE6));
}

function fused(token) {
  if (token in FUSED_HUNDREDS) return FUSED_HUNDREDS[token];
  for (const suffix of ['સો', 'सौ']) {
    if (token.length > suffix.length && token.endsWith(suffix)) {
      const unit = SCRIPT_UNITS[token.slice(0, -suffix.length)];
      if (unit !== undefined) return unit * 100;
    }
  }
  return null;
}

const isDigits = (t) => /^\d+(?:\.\d+)?$/.test(t);
const core = (t) => t.replace(EDGE_PUNCT, '');
const fmt = (v) => (Number.isInteger(v) ? String(v) : String(v));

function readNumber(tokens, start) {
  let total = 0, chunk = 0, half = false, fromWords = false, consumed = false, trailing = '';
  let i = start;
  while (i < tokens.length) {
    const raw = core(tokens[i]);
    const t = raw.toLowerCase();
    const nextRaw = i + 1 < tokens.length ? core(tokens[i + 1]) : '';
    const next = nextRaw.toLowerCase();
    const beforeMult = nextRaw in MULTIPLIERS || next in MULTIPLIERS ||
      RUPEE_WORDS.has(next) || RUPEE_WORDS.has(nextRaw);
    let matched = false;
    if (!raw) break;

    if (HALF.has(t) && chunk === 0) {
      half = true; matched = true;
    } else if (chunk === 0 && (isDigits(t) ||
        (raw in SCRIPT_UNITS && (!AMBIGUOUS_SCRIPT.has(raw) || beforeMult)) ||
        (t in LATIN_UNITS && beforeMult))) {
      const digit = isDigits(t);
      const unit = digit ? parseFloat(t) : (SCRIPT_UNITS[raw] ?? LATIN_UNITS[t]);
      if (!digit) fromWords = true;
      chunk = unit + (half ? 0.5 : 0);
      half = false; matched = true;
    } else if (fused(raw) !== null) {
      total += fused(raw) + chunk; chunk = 0; fromWords = true; matched = true;
    } else {
      const mult = MULTIPLIERS[raw] ?? MULTIPLIERS[t];
      if (mult !== undefined && (chunk > 0 || STANDALONE.has(raw))) {
        total += (chunk > 0 ? chunk : 1) * mult; chunk = 0; fromWords = true; matched = true;
      }
    }
    if (!matched) break;
    consumed = true;
    const suffix = tokens[i].slice(tokens[i].indexOf(raw) + raw.length);
    i++;
    if (suffix) { trailing = suffix; break; } // "500, 20 chai" is two amounts
  }
  if (!consumed) return null;
  const value = total + chunk;
  if (value <= 0) return null;
  return { value, next: i, fromWords, trailing };
}

/** "पाँच सौ", "૫૦૦", "paanch sau" -> "500". */
export function normalizeNumbers(input) {
  const text = asciiDigits(input).replaceAll('₹', ' ₹ ').replace(/(?<=\d),(?=\d{2,3}(?!\d))/g, '');
  const tokens = text.split(/\s+/).filter(Boolean);
  const out = [];
  let usedWords = false;
  for (let i = 0; i < tokens.length;) {
    const n = readNumber(tokens, i);
    if (!n) { out.push(tokens[i]); i++; continue; }
    out.push(fmt(n.value) + n.trailing);
    if (n.fromWords) usedWords = true;
    i = n.next;
  }
  return { text: out.join(' '), usedWords };
}

// ───────────────────────── entries ─────────────────────────

export const CATEGORIES = {
  food: 'Food & Dining', groceries: 'Groceries', transport: 'Transportation',
  health: 'Healthcare', shopping: 'Shopping', bills: 'Bills & Utilities',
  rent: 'Rent & Housing', entertainment: 'Entertainment',
};

// Keyword -> category key, in English, Hinglish, Hindi and Gujarati.
const CATEGORY_WORDS = {
  food: ['chai', 'tea', 'coffee', 'nashta', 'breakfast', 'lunch', 'dinner', 'khana', 'khane',
    'food', 'samosa', 'snack', 'restaurant', 'swiggy', 'zomato', 'pizza', 'biryani', 'dosa',
    'idli', 'vada', 'jamvanu', 'jamva',
    'चाय', 'कॉफी', 'नाश्ता', 'नाश्ते', 'खाना', 'खाने', 'भोजन', 'समोसा', 'समोसे',
    'ચા', 'ચાના', 'ચાની', 'ચાનો', 'કોફી', 'નાસ્તો', 'નાસ્તા', 'જમવાનું', 'જમવા', 'ખાવાનું', 'ખાવા', 'ભજીયા'],
  groceries: ['sabzi', 'sabji', 'shaak', 'milk', 'doodh', 'dudh', 'kirana', 'kariyana', 'ration',
    'grocery', 'groceries', 'egg', 'eggs', 'fruit', 'fruits', 'vegetables',
    'सब्ज़ी', 'सब्जी', 'दूध', 'किराना', 'राशन', 'अंडे', 'फल',
    'શાક', 'શાકભાજી', 'દૂધ', 'કરિયાણું', 'ઈંડા', 'ફળ'],
  transport: ['petrol', 'diesel', 'fuel', 'auto', 'rickshaw', 'riksha', 'taxi', 'cab', 'uber',
    'ola', 'rapido', 'metro', 'bus', 'train', 'bhada',
    'पेट्रोल', 'डीजल', 'ऑटो', 'ओटो', 'रिक्शा', 'टैक्सी', 'मेट्रो', 'ट्रेन',
    'પેટ્રોલ', 'ડીઝલ', 'ઓટો', 'રિક્ષા', 'મેટ્રો', 'ટ્રેન'],
  health: ['medicine', 'dawa', 'dava', 'davai', 'doctor', 'hospital', 'pharmacy', 'chemist',
    'दवा', 'दवाई', 'डॉक्टर', 'डाक्टर', 'अस्पताल', 'દવા', 'ડૉક્ટર', 'ડોક્ટર', 'હોસ્પિટલ', 'દવાખાનું'],
  shopping: ['kapde', 'kapda', 'clothes', 'shirt', 'shoes', 'saree', 'shopping',
    'कपड़े', 'कपड़ा', 'જૂતા', 'કપડાં', 'કપડા'],
  bills: ['bill', 'bijli', 'electricity', 'recharge', 'light', 'बिल', 'बिजली', 'रिचार्ज',
    'બિલ', 'વીજળી', 'રિચાર્જ'],
  rent: ['rent', 'kiraya', 'bhadu', 'किराया', 'ભાડું'],
  entertainment: ['movie', 'cinema', 'netflix', 'फिल्म', 'ફિલ્મ'],
};
const WORD_TO_CATEGORY = new Map(
  Object.entries(CATEGORY_WORDS).flatMap(([k, words]) => words.map((w) => [w, CATEGORIES[k]])),
);

const INCOME_WORDS = new Set([
  'received', 'receive', 'got', 'mila', 'mile', 'mili', 'salary', 'pagar', 'income', 'refund',
  'malya', 'malyo', 'मिले', 'मिला', 'मिली', 'पगार', 'वेतन', 'तनख्वाह', 'મળ્યા', 'મળ્યો', 'મળી', 'પગાર',
]);

// Words that are never part of a payee or item name.
const FILLER = new Set([
  'add', 'paid', 'spent', 'gave', 'give', 'given', 'to', 'for', 'on', 'at', 'from', 'my',
  'the', 'a', 'of', 'i', 'rs', 'rs.', 'inr', 'rupees', 'rupee', 'cash', 'upi', 'card',
  'ko', 'ne', 'diye', 'diya', 'de', 'do', 'dedo', 'kharch', 'kiye', 'kiya', 'rupaye', 'rupay',
  'rupiya', 'aapya', 'apya', 'aapi', 'pe', 'par', 'ka', 'ki', 'ke', 'liye', 'mein', 'ma',
  'mate', 'maate', 'se', 'received', 'got', 'mila', 'mile', 'malya',
  'maine', 'mene', 'mere', 'mera', 'meri', 'apne', 'apna', 'apni', 'humne',
  'मैंने', 'मैं', 'मेरे', 'मेरा', 'मेरी', 'अपने', 'अपना', 'अपनी', 'हमने', 'हम',
  'મેં', 'મારા', 'મારી', 'મારો', 'મને', 'અમે', 'અમારા', 'પોતાના', 'ને', 'એ',
  'को', 'ने', 'दिए', 'दिये', 'दिया', 'दी', 'दे', 'दो', 'खर्च', 'खर्चे', 'किए', 'किये', 'किया',
  'रुपये', 'रुपए', 'रुपया', 'पर', 'पे', 'के', 'का', 'की', 'लिए', 'में', 'भेजे', 'भेजा', 'से',
  'मिले', 'मिला', 'मिली', 'चुकाए',
  'આપ્યા', 'આપ્યું', 'આપી', 'આપ્યો', 'ખર્ચ્યા', 'ખર્ચ', 'રૂપિયા', 'રૂપિયો', 'માટે', 'માં',
  'મોકલ્યા', 'ચૂકવ્યા', 'ના', 'નું', 'ની', 'નો', 'પાસેથી', 'મળ્યા', 'મળ્યો', 'મળી', '₹',
  'अमने', 'मने', 'मुझे', 'मुझको', 'हमें', 'mane', 'amne', 'mujhe', 'muje', 'me',
  'मारा', 'मारी', 'मारो', 'mara', 'mari', 'maro', 'कोई', 'કોઈ', 'koi', 'e',
  'आप्या', 'आप्यो', 'आपी', 'आप्यां', 'आपया', 'दीधा', 'मोकल्या', 'aapyo', 'didha', 'mokalya',
  'આપ્યાં', 'દીધા', 'દિધા', 'रूपिया', 'रुपिया', 'रूपिये', 'sent', 'paid',
  'give', 'gives', 'given', 'giving', 'pays', 'send', 'sends', 'transfer', 'transferred', 'return',
  'returned', 'back', 'us', 'we', 'have', 'has', 'lent', 'you', 'tum', 'tumhe', 'aap', 'aapko',
  'तुम', 'तुम्हें', 'आप', 'आपको', 'તમે', 'તને', 'તમને',
]);

// ── Who gave money to whom ──
// "ને/ने" means opposite things: Gujarati "દોસ્ત ને આપ્યા" = gave TO the friend
// (out), Hindi "दोस्त ने दिए" = the friend gave (in). The verb tells them apart,
// also when Gujarati is transcribed in Devanagari ("दोस्त ने आप्या").
const TO_ME = new Set(['મને', 'અમને', 'मने', 'मुझे', 'मुझको', 'हमें', 'mane', 'amne', 'mujhe', 'muje', 'mujhko', 'hume', 'humein']);
const I_GAVE = new Set(['મેં', 'मैंने', 'मैने', 'हमने', 'maine', 'mene', 'humne']);
const GU_GIVE = new Set(['આપ્યા', 'આપ્યો', 'આપી', 'આપ્યું', 'આપ્યાં', 'દીધા', 'મોકલ્યા', 'आप्या', 'आप्यो', 'आपी',
  'आप्यां', 'आपया', 'दीधा', 'मोकल्या', 'aapya', 'apya', 'aapyo', 'aapi', 'didha', 'mokalya']);
const HI_GIVE = new Set(['दिए', 'दिये', 'दिया', 'दी', 'भेजे', 'भेजा', 'diye', 'diya', 'dia', 'bheje', 'bheja']);

const EN_TO_ME = / (?:give|gives|gave|given|giving|pay|pays|paid|send|sends|sent|transfer|transferred|return|returned)(?: back)? (?:me|us) | to (?:me|us) /;
const EN_I_GAVE = / (?:i|we) (?:have |had )?(?:give|gave|given|pay|paid|send|sent|transfer|transferred|spent|spend|lent) /;

/** +1 money in, -1 money out, 0 when the words do not say. */
function direction(tokens) {
  const any = (set) => tokens.some((t) => set.has(t));
  if (any(TO_ME)) return 1;
  if (any(I_GAVE)) return -1;
  // Indian English as phones transcribe it: "Sujal give me Rs 20" (in),
  // "I gave Sujal 500" (out).
  const spaced = ` ${tokens.join(' ')} `;
  if (EN_TO_ME.test(spaced)) return 1;
  if (EN_I_GAVE.test(spaced)) return -1;
  const hindiAgent = (tokens.includes('ने') || tokens.includes('ne')) && any(HI_GIVE) && !any(GU_GIVE)
    && !tokens.includes('को') && !tokens.includes('ko');
  if (hindiAgent) return 1;
  if (any(GU_GIVE)) return -1;
  return 0;
}

const SPLIT = /[\s,.;!?।"“”]+/;
const CONJUNCTION = /(?<=^|\s)(?:and|aur|then|phir|fir|plus|also|ane|और|तथा|फिर|અને|પછી)(?=\s|$)/gi;

function stripCaseSuffix(token) {
  for (const s of ['ને', 'નો', 'ની', 'નું', 'થી']) {
    if (token.length > s.length + 1 && token.endsWith(s)) return token.slice(0, -s.length);
  }
  return token;
}

function splitClauses(text) {
  const parts = text.replace(CONJUNCTION, ',').split(/(?<!\d)[,;\n]+|[,;\n]+(?!\d)/);
  const clauses = [];
  for (const raw of parts) {
    const part = raw.trim();
    if (!part) continue;
    // "100 friend 20 chai 20 idli": split at each amount if it leads.
    const amounts = [...part.matchAll(/\d+(?:\.\d{1,2})?/g)];
    if (amounts.length > 1 && /^\s*(?:add|paid|spent)?\s*$/i.test(part.slice(0, amounts[0].index))) {
      amounts.forEach((m, i) => {
        const end = i + 1 < amounts.length ? amounts[i + 1].index : part.length;
        clauses.push(part.slice(m.index, end).trim());
      });
    } else {
      clauses.push(part);
    }
  }
  // Speech engines add punctuation: "Sujal, give me ₹500." would lose the
  // name. A piece without an amount joins the next one (or the last one).
  const joined = [];
  let carry = '';
  for (const piece of clauses) {
    if (!/\d/.test(piece)) { carry = carry ? `${carry} ${piece}` : piece; continue; }
    joined.push(carry ? `${carry} ${piece}` : piece);
    carry = '';
  }
  if (carry && joined.length) joined[joined.length - 1] += ` ${carry}`;
  return joined;
}

export function detectCategory(text) {
  const tokens = normalizeNumbers(text).text.toLowerCase().split(SPLIT);
  for (const t of tokens) {
    const c = WORD_TO_CATEGORY.get(t) ?? WORD_TO_CATEGORY.get(stripCaseSuffix(t));
    if (c) return c;
  }
  return null;
}

/** Spend or income entries in one utterance. Category stays null when unsure. */
export function parseEntries(speech) {
  const { text } = normalizeNumbers(speech);
  const entries = [];
  for (const clause of splitClauses(text)) {
    const m = clause.match(/\d+(?:\.\d{1,2})?/);
    if (!m) continue;
    const amount = parseFloat(m[0]);
    if (!(amount > 0)) continue;
    const tokens = clause.toLowerCase().split(SPLIT).filter(Boolean);
    const dir = direction(tokens);
    const income = dir > 0 || (dir === 0 && tokens.some((t) => INCOME_WORDS.has(t)));
    const who = clause.split(SPLIT)
      .filter((t) => t && !/^\d/.test(t) && !FILLER.has(t.toLowerCase()))
      .map(stripCaseSuffix)
      // "દોસ્તે મને આપ્યા": the giver "દોસ્ત" + the agent ending -e.
      .map((w) => (income && w.length > 2 && w.endsWith('ે') && !w.endsWith('ને') ? w.slice(0, -1) : w))
      .join(' ')
      .replace(/[^\p{L}\p{M}\s]/gu, '')
      .replace(/\s+/g, ' ')
      .trim();
    entries.push({
      amount,
      who,
      category: income ? 'Income' : detectCategory(clause),
      type: income ? 'income' : 'expense',
    });
  }
  return entries;
}

// ───────────────────────── intents ─────────────────────────

const NO = new Set(['nahi', 'nahin', 'nai', 'na', 'no', 'nope', 'galat', 'mat', 'cancel', 'wrong',
  'khotu', 'nathi', 'नहीं', 'नही', 'ना', 'गलत', 'मत', 'ના', 'નહીં', 'નહિ', 'ખોટું', 'નથી']);
const YES = new Set(['haan', 'han', 'haa', 'ha', 'haanji', 'hanji', 'ji', 'yes', 'yeah', 'yep', 'ok',
  'okay', 'sahi', 'theek', 'thik', 'correct', 'right', 'barabar', 'saachu', 'sachu', 'save',
  'हाँ', 'हां', 'हा', 'जी', 'सही', 'ठीक', 'હા', 'હાં', 'સાચું', 'સાચુ', 'બરાબર']);
const LEFT = new Set(['bacha', 'bache', 'bachi', 'baki', 'baaki', 'left', 'remaining', 'bachya',
  'bachyu', 'bachyo', 'बचा', 'बचे', 'बची', 'बाकी', 'બચ્યા', 'બચ્યું', 'બચ્યો', 'બાકી']);
const BUDGET = new Set(['budget', 'बजट', 'બજેટ']);
const QUESTION = new Set(['kitna', 'kitne', 'kitni', 'how', 'ketla', 'ketlu', 'ketlo', 'total',
  'कितना', 'कितने', 'कितनी', 'કેટલા', 'કેટલું', 'કેટલો']);
const WEEK = new Set(['hafte', 'hafta', 'week', 'athvadiye', 'athvadiya', 'हफ्ते', 'हफ़्ते', 'हफ्ता',
  'सप्ताह', 'અઠવાડિયે', 'અઠવાડિયા', 'અઠવાડિયું']);
const MONTH = new Set(['mahine', 'mahina', 'month', 'mahino', 'महीने', 'महीना', 'મહિને', 'મહિના', 'મહિનો']);
// "pichla hatao", "undo", "छेलुं काढी नाखो": remove the last saved entry.
const UNDO = new Set(['undo', 'hatao', 'hata', 'hatado', 'mitao', 'delete', 'remove', 'kadhi', 'kadho',
  'हटाओ', 'हटा', 'हटादो', 'मिटाओ', 'मिटा', 'કાઢી', 'કાઢો', 'હટાવો', 'ભૂંસી', 'ડિલીટ', 'डिलीट']);
const HELP = new Set(['help', 'madad', 'sahay', 'मदद', 'सहायता', 'મદદ', 'સહાય']);
// "aaj ka hisaab", "આજનો હિસાબ", "Ramesh ka hisaab": read entries out loud.
const HISAAB = new Set(['hisaab', 'hisab', 'hisaab-kitaab', 'हिसाब', 'हिसाब-किताब', 'હિસાબ', 'summary', 'khata', 'खाता', 'ખાતું']);
// Words around a hisaab request that are not a person's name.
const HISAAB_FILLER = new Set(['ka', 'ki', 'ke', 'ko', 'nu', 'no', 'ni', 'na', 'का', 'की', 'के', 'को', 'નો', 'નું', 'ની', 'ના',
  'sunao', 'batao', 'bolo', 'kaho', 'suna', 'सुनाओ', 'बताओ', 'बोलो', 'સંભળાવો', 'કહો', 'બોલો', 'જણાવો',
  'aaj', 'aaje', 'today', "today's", 'todays', 'आज', 'આજ', 'આજે', 'આજનો', 'આજનું', 'is', 'iss', 'इस', 'આ',
  'mera', 'my', 'me', 'mujhe', 'मेरा', 'मुझे', 'મારો', 'મારું', 'મને', 'the', 'of', 'with', 'for', 'please', 'show', 'tell', 'read',
  'pura', 'poora', 'पूरा', 'આખો', 'सारा', 'saara']);

function scamKind(text, tokens) {
  const has = (words) => words.some((w) => (w.includes(' ') ? text.includes(w) : tokens.includes(w)));
  const pin = ['pin', 'पिन', 'પિન'];
  const receive = ['receive', 'receiving', 'milenge', 'milega', 'lene', 'paane', 'aayenge',
    'मिलेंगे', 'मिलेगा', 'लेने', 'पाने', 'आएंगे', 'લેવા', 'મળશે', 'મેળવવા', 'આવશે', 'malse', 'leva'];
  if (has(pin) && has(receive)) return 'pinToReceive';
  const otp = ['otp', 'ओटीपी', 'ઓટીપી'];
  const share = ['share', 'bata', 'batao', 'bhej', 'bhejo', 'maang', 'maanga', 'manga', 'asked',
    'ask', 'tell', 'kaho', 'बताओ', 'बताया', 'भेजो', 'भेजा', 'माँगा', 'मांगा', 'मांग', 'बताना',
    'પૂછ્યો', 'માંગ્યો', 'કહો', 'મોકલો', 'આપો'];
  if (has(otp) && has(share)) return 'otp';
  if (has(['kyc', 'केवाईसी', 'કેવાયસી'])) return 'kyc';
  if (has(['lottery', 'lucky draw', 'prize', 'inaam', 'inam', 'jackpot', 'लॉटरी', 'इनाम',
    'ईनाम', 'लकी ड्रा', 'લોટરી', 'ઇનામ', 'ઈનામ'])) return 'prize';
  if (has(['anydesk', 'teamviewer', 'quicksupport', 'screen share'])) return 'remoteApp';
  if (has(['collect request', 'कलेक्ट रिक्वेस्ट'])) return 'collectRequest';
  return null;
}

export function classify(heard) {
  const normalized = normalizeNumbers(heard || '');
  const text = normalized.text.toLowerCase().trim();
  if (!text) return { kind: 'unknown' };
  const tokens = text.split(SPLIT).filter(Boolean);
  const any = (set) => tokens.some((t) => set.has(t));
  const hasDigits = /\d/.test(text);

  const scam = scamKind(text, tokens);
  if (scam) return { kind: 'scam', scam };

  if (!hasDigits && any(UNDO)) return { kind: 'undo' };
  if (!hasDigits && any(HELP)) return { kind: 'help' };
  if (!hasDigits && any(HISAAB)) {
    const p2 = tokens.some((t) => WEEK.has(t)) ? 'week' : tokens.some((t) => MONTH.has(t)) ? 'month' : 'today';
    const name = heard.split(SPLIT)
      .filter((t) => t && !HISAAB.has(t.toLowerCase()) && !HISAAB_FILLER.has(t.toLowerCase())
        && !WEEK.has(t.toLowerCase()) && !MONTH.has(t.toLowerCase()))
      .map(stripCaseSuffix)
      .join(' ').trim();
    return name ? { kind: 'person', name } : { kind: 'summary', period: p2 };
  }

  if (!hasDigits && tokens.length <= 5) {
    const strongNo = tokens.some((t) => NO.has(t) && t !== 'na' && t !== 'ना');
    if (strongNo) return { kind: 'no' };
    if (any(YES)) return { kind: 'yes' };
    if (any(NO)) return { kind: 'no' };
  }

  if (hasDigits && any(BUDGET) && !any(QUESTION)) {
    const m = text.match(/\d+(?:\.\d+)?/);
    return { kind: 'setBudget', amount: parseFloat(m[0]) };
  }

  const period = any(WEEK) ? 'week' : any(MONTH) ? 'month' : 'today';
  if (!hasDigits && (any(LEFT) || any(BUDGET))) return { kind: 'askLeft', period };
  if (!hasDigits && any(QUESTION)) return { kind: 'askSpent', period, category: detectCategory(heard) };

  if (hasDigits) {
    const entries = parseEntries(heard);
    if (entries.length) return { kind: 'log', entries, fromWords: normalized.usedWords };
  }
  return { kind: 'unknown' };
}

// ───────────────────────── replies ─────────────────────────

const SALARY = new Set(['salary', 'pagar', 'पगार', 'वेतन', 'तनख्वाह', 'પગાર']);

export const amountText = (v) => (Number.isInteger(v) ? String(v) : v.toFixed(2));

const HI_CAT = { 'Food & Dining': 'खाने', Groceries: 'राशन', Transportation: 'आने-जाने',
  Shopping: 'खरीदारी', 'Bills & Utilities': 'बिलों', Healthcare: 'दवा', 'Rent & Housing': 'किराये',
  Entertainment: 'मनोरंजन' };
const GU_CAT = { 'Food & Dining': 'જમવા', Groceries: 'કરિયાણા', Transportation: 'આવવા-જવા',
  Shopping: 'ખરીદી', 'Bills & Utilities': 'બિલ', Healthcare: 'દવા', 'Rent & Housing': 'ભાડા',
  Entertainment: 'મનોરંજન' };

export function phrases(lang) {
  const t = (hi, gu, en) => ({ hi, gu, en })[lang];
  const q = t('सही है?', 'સાચું છે?', 'Is that right?');
  const period = (p) => ({
    today: t('आज', 'આજે', 'today'),
    week: t('इस हफ्ते', 'આ અઠવાડિયે', 'this week'),
    month: t('इस महीने', 'આ મહિને', 'this month'),
  })[p];
  const a = amountText;
  return {
    onboarding: t('नमस्ते। पहले अपना रोज़ का बजट बोलिए, जैसे "बजट 500"।',
      'નમસ્તે. પહેલાં તમારું રોજનું બજેટ બોલો, જેમ કે "બજેટ 500".',
      'Hello. First tell me your daily budget, for example "budget 500".'),
    help: t('ऐसे बोलिए: "500 रमेश को दिए", "चाय 20", या पूछिए "आज कितना बचा?", "आज का हिसाब", "रमेश का हिसाब"। गलती हो तो बोलिए "पिछला हटाओ"।',
      'આ રીતે બોલો: "રમેશને 500 આપ્યા", "ચા 20", અથવા પૂછો "આજે કેટલા બચ્યા?", "આજનો હિસાબ", "રમેશનો હિસાબ". ભૂલ થાય તો બોલો "છેલ્લું કાઢી નાખો".',
      'Say "gave 500 to Ramesh" or "chai 20", or ask "how much is left today?", "today\'s hisaab", "Ramesh hisaab". To fix a mistake, say "undo".'),
    undone: (entries) => {
      const list = entries.map((e) => `${a(e.amount)} ${e.who || ''}`.trim()).join(', ');
      return t(`ठीक है, हटा दिया: ${list}।`, `બરાબર, કાઢી નાખ્યું: ${list}.`, `Okay, removed: ${list}.`);
    },
    nothingToUndo: t('हटाने के लिए कोई एंट्री नहीं है।', 'કાઢવા માટે કોઈ એન્ટ્રી નથી.', 'There is nothing to undo.'),
    greeting: t('बोलिए, क्या खर्च किया? या पूछिए, आज कितना बचा?',
      'બોલો, શું ખર્ચ કર્યો? અથવા પૂછો, આજે કેટલા બચ્યા?',
      'Tell me what you spent, or ask how much is left today.'),
    whatDidYouSpend: t('बोलिए, क्या खर्च किया?', 'બોલો, શું ખર્ચ કર્યો?', 'Tell me what you spent.'),
    retry: t('माफ़ कीजिए, फिर से बोलिए।', 'માફ કરજો, ફરીથી બોલો.', 'Sorry, please say it again.'),
    needYesNo: t('सेव करना है? हाँ या नहीं बोलिए।', 'સેવ કરું? હા કે ના બોલો.', 'Should I save it? Please say yes or no.'),
    saved: t('ठीक है, सेव कर दिया।', 'બરાબર, સેવ કરી દીધું.', 'Done, saved.'),
    notSaved: t('ठीक है, सेव नहीं किया। फिर से बोलिए।', 'ઠીક છે, સેવ નથી કર્યું. ફરીથી બોલો.', 'Okay, not saved. Please say it again.'),
    dropped: t('पिछली एंट्री सेव नहीं की।', 'પાછલી એન્ટ્રી સેવ નથી કરી.', 'I did not save the last entry.'),
    listening: t('सुन रहे हैं… बोलना पूरा हो तो दबाइए', 'સાંભળીએ છીએ… બોલવાનું પૂરું થાય ત્યારે દબાવો', 'Listening… tap when you are done'),
    tapToSpeak: t('बोलने के लिए दबाइए', 'બોલવા માટે દબાવો', 'Tap to speak'),
    yes: t('हाँ, सेव करो', 'હા, સેવ કરો', 'Yes, save'),
    no: t('नहीं', 'ના', 'No'),
    trySaying: t('ऐसे बोलकर देखिए:', 'આ રીતે બોલી જુઓ:', 'Try saying:'),
    youSaid: t('आपने कहा', 'તમે કહ્યું', 'You said'),
    today: t('आज', 'આજે', 'Today'),
    budgetLine: (b) => t(`रोज़ का बजट: ₹${a(b)}`, `રોજનું બજેટ: ₹${a(b)}`, `Daily budget: ₹${a(b)}`),
    noBudgetLine: t('बजट सेट नहीं — "बजट 500" बोलिए', 'બજેટ સેટ નથી — "બજેટ 500" બોલો', 'No budget — say "budget 500"'),
    examplesBudget: t('बजट 500', 'બજેટ 500', 'Budget 500'),
    examples: t(['500 रमेश को दिए', 'चाय 20', 'आज कितना बचा?', 'आज का हिसाब'],
      ['રમેશને 500 આપ્યા', 'ચા 20', 'આજે કેટલા બચ્યા?', 'આજનો હિસાબ'],
      ['Gave 500 to Ramesh', 'Chai 20', 'How much is left today?', "Today's hisaab"]),
    confirm(entries) {
      if (entries.length === 1) {
        const [e] = entries;
        const who = e.who;
        if (e.type === 'income') {
          if (SALARY.has(who.toLowerCase())) {
            return t(`${a(e.amount)} रुपये पगार मिली। ${q}`, `${a(e.amount)} રૂપિયા પગાર મળ્યો. ${q}`, `Salary of ${a(e.amount)} rupees received. ${q}`);
          }
          return who ? t(`${a(e.amount)} रुपये मिले, ${who} से। ${q}`, `${a(e.amount)} રૂપિયા મળ્યા, ${who} પાસેથી. ${q}`, `Received ${a(e.amount)} rupees from ${who}. ${q}`)
            : t(`${a(e.amount)} रुपये मिले। ${q}`, `${a(e.amount)} રૂપિયા મળ્યા. ${q}`, `Received ${a(e.amount)} rupees. ${q}`);
        }
        return who ? t(`${a(e.amount)} रुपये, ${who}। ${q}`, `${a(e.amount)} રૂપિયા, ${who}. ${q}`, `${a(e.amount)} rupees, ${who}. ${q}`)
          : t(`${a(e.amount)} रुपये खर्च। ${q}`, `${a(e.amount)} રૂપિયા ખર્ચ. ${q}`, `Spent ${a(e.amount)} rupees. ${q}`);
      }
      const part = (e) => {
        if (e.type !== 'income') return `${a(e.amount)} ${e.who}`.trim();
        return e.who ? t(`${a(e.amount)} मिले ${e.who} से`, `${a(e.amount)} મળ્યા ${e.who} પાસેથી`, `received ${a(e.amount)} from ${e.who}`)
          : t(`${a(e.amount)} मिले`, `${a(e.amount)} મળ્યા`, `received ${a(e.amount)}`);
      };
      const list = entries.map(part).join(', ');
      // A total only makes sense when all money went the same way.
      if (!entries.every((e) => e.type === entries[0].type)) {
        return t(`${entries.length} एंट्री: ${list}। ${q}`, `${entries.length} એન્ટ્રી: ${list}. ${q}`, `${entries.length} entries: ${list}. ${q}`);
      }
      const total = a(entries.reduce((s, e) => s + e.amount, 0));
      return t(`${entries.length} एंट्री: ${list}। कुल ${total} रुपये। ${q}`,
        `${entries.length} એન્ટ્રી: ${list}. કુલ ${total} રૂપિયા. ${q}`,
        `${entries.length} entries: ${list}. Total ${total} rupees. ${q}`);
    },
    todayLeft: (left, spent) => t(`आज ${a(left)} रुपये बचे हैं। आज ${a(spent)} रुपये खर्च हुए।`,
      `આજે ${a(left)} રૂપિયા બચ્યા છે. આજે ${a(spent)} રૂપિયા ખર્ચ થયા.`,
      `You have ${a(left)} rupees left today. You spent ${a(spent)} rupees today.`),
    overBudget: (spent, limit) => t(`आज का बजट पूरा हो गया। आज ${a(spent)} रुपये खर्च हुए, बजट ${a(limit)} रुपये था।`,
      `આજનું બજેટ પૂરું થઈ ગયું. આજે ${a(spent)} રૂપિયા ખર્ચ થયા, બજેટ ${a(limit)} રૂપિયા હતું.`,
      `Today's budget is used up. You spent ${a(spent)} rupees; the budget was ${a(limit)}.`),
    noBudget: (spent) => t(`बजट सेट नहीं है। "बजट 500" बोलकर सेट कीजिए। आज ${a(spent)} रुपये खर्च हुए।`,
      `બજેટ સેટ નથી. "બજેટ 500" બોલીને સેટ કરો. આજે ${a(spent)} રૂપિયા ખર્ચ થયા.`,
      `No budget is set. Say "budget 500" to set one. You spent ${a(spent)} rupees today.`),
    budgetSet: (b) => t(`ठीक है, रोज़ का बजट ${a(b)} रुपये। अब बोलिए, क्या खर्च किया?`,
      `બરાબર, રોજનું બજેટ ${a(b)} રૂપિયા. હવે બોલો, શું ખર્ચ કર્યો?`,
      `Okay, daily budget is ${a(b)} rupees. Now tell me what you spent.`),
    periodLeft: (p, left) => t(`${period(p)} ${a(left)} रुपये बचे हैं।`, `${period(p)} ${a(left)} રૂપિયા બચ્યા છે.`, `You have ${a(left)} rupees left ${period(p)}.`),
    summary(p, entries) {
      if (!entries.length) return t(`${period(p)} कोई एंट्री नहीं है।`, `${period(p)} કોઈ એન્ટ્રી નથી.`, `No entries ${period(p)}.`);
      const out = entries.filter((e) => e.type !== 'income').reduce((s, e) => s + e.amount, 0);
      const got = entries.filter((e) => e.type === 'income').reduce((s, e) => s + e.amount, 0);
      const shown = entries.slice(-5).map((e) => (e.type === 'income'
        ? t(`${a(e.amount)} मिले`, `${a(e.amount)} મળ્યા`, `received ${a(e.amount)}`) + (e.who ? t(` ${e.who} से`, ` ${e.who} પાસેથી`, ` from ${e.who}`) : '')
        : `${a(e.amount)} ${e.who || ''}`.trim())).join(', ');
      const more = entries.length > 5 ? t(` (आखिरी 5)`, ` (છેલ્લી 5)`, ` (last 5)`) : '';
      const gotText = got > 0 ? t(`, मिले ${a(got)} रुपये`, `, મળ્યા ${a(got)} રૂપિયા`, `, received ${a(got)} rupees`) : '';
      return t(`${period(p)} ${entries.length} एंट्री${more}: ${shown}। कुल खर्च ${a(out)} रुपये${gotText}।`,
        `${period(p)} ${entries.length} એન્ટ્રી${more}: ${shown}. કુલ ખર્ચ ${a(out)} રૂપિયા${gotText}.`,
        `${entries.length} entries ${period(p)}${more}: ${shown}. Spent ${a(out)} rupees${gotText}.`);
    },
    person(name, gave, got) {
      if (!gave && !got) return t(`${name} के नाम से कोई एंट्री नहीं मिली।`, `${name} ના નામે કોઈ એન્ટ્રી નથી.`, `No entries with ${name}.`);
      if (!got) return t(`${name} को आपने कुल ${a(gave)} रुपये दिए।`, `${name} ને તમે કુલ ${a(gave)} રૂપિયા આપ્યા.`, `You gave ${name} ${a(gave)} rupees in all.`);
      if (!gave) return t(`${name} से कुल ${a(got)} रुपये मिले।`, `${name} પાસેથી કુલ ${a(got)} રૂપિયા મળ્યા.`, `You received ${a(got)} rupees from ${name} in all.`);
      return t(`${name}: आपने ${a(gave)} रुपये दिए और ${a(got)} रुपये मिले।`,
        `${name}: તમે ${a(gave)} રૂપિયા આપ્યા અને ${a(got)} રૂપિયા મળ્યા.`,
        `${name}: you gave ${a(gave)} rupees and received ${a(got)} rupees.`);
    },
    spent(p, category, amt) {
      if (lang === 'en') {
        const on = category ? ` on ${category}` : '';
        return amt <= 0 ? `Nothing spent${on} ${period(p)}.` : `You spent ${a(amt)} rupees${on} ${period(p)}.`;
      }
      const label = category ? ((lang === 'hi' ? HI_CAT : GU_CAT)[category] ?? category) : '';
      const on = label ? t(` ${label} पर`, ` ${label} પાછળ`, '') : '';
      return amt <= 0 ? t(`${period(p)}${on} कोई खर्च नहीं हुआ।`, `${period(p)}${on} કોઈ ખર્ચ નથી થયો.`, '')
        : t(`${period(p)}${on} ${a(amt)} रुपये खर्च हुए।`, `${period(p)}${on} ${a(amt)} રૂપિયા ખર્ચ થયા.`, '');
    },
    scam(kind) {
      const specific = {
        pinToReceive: t('पैसे लेने के लिए कभी UPI पिन नहीं डालना पड़ता। पिन सिर्फ पैसे भेजने के लिए होता है।',
          'પૈસા મેળવવા માટે ક્યારેય UPI પિન નાખવો પડતો નથી. પિન ફક્ત પૈસા મોકલવા માટે છે.',
          'You never need your UPI PIN to receive money. The PIN is only for sending.'),
        otp: t('बैंक कभी ओटीपी नहीं माँगता। किसी को ओटीपी मत बताइए।', 'બેંક ક્યારેય ઓટીપી માંગતી નથી. કોઈને ઓટીપી ન કહો.',
          'Banks never ask for your OTP. Do not share it with anyone.'),
        kyc: t('केवाईसी के नाम पर आए लिंक पर क्लिक मत कीजिए। सीधे अपने बैंक से पूछिए।',
          'કેવાયસીના નામે આવેલી લિંક પર ક્લિક ન કરો. સીધા તમારી બેંકમાં પૂછો.',
          'Do not open KYC links sent to you. Check with your bank directly.'),
        prize: t('इनाम या लॉटरी के लिए पैसे या पिन माँगना धोखा होता है।', 'ઇનામ કે લોટરી માટે પૈસા કે પિન માંગે તો તે છેતરપિંડી છે.',
          'A prize or lottery that asks for money or your PIN is a fraud.'),
        remoteApp: t('किसी के कहने पर स्क्रीन शेयर वाला ऐप मत डालिए।', 'કોઈના કહેવાથી સ્ક્રીન શેર કરતી એપ ન નાખો.',
          'Do not install a screen-sharing app because someone asked you to.'),
        collectRequest: t('कलेक्ट रिक्वेस्ट मंज़ूर करने से पैसे आपके खाते से जाते हैं, आते नहीं।',
          'કલેક્ટ રિક્વેસ્ટ સ્વીકારવાથી પૈસા તમારા ખાતામાંથી જાય છે, આવતા નથી.',
          'Approving a collect request sends money out of your account, it does not bring money in.'),
      }[kind];
      return t(`सावधान। ${specific} यह धोखा हो सकता है। शक हो तो 1930 पर कॉल कीजिए।`,
        `સાવધાન. ${specific} આ છેતરપિંડી હોઈ શકે. શંકા હોય તો 1930 પર ફોન કરો.`,
        `Careful. ${specific} This may be a fraud. If in doubt, call 1930.`);
    },
  };
}

// ───────────────────────── conversation ─────────────────────────

function periodStart(period, now) {
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  if (period === 'week') {
    const back = (today.getDay() + 6) % 7; // Monday-start week
    return new Date(today.getFullYear(), today.getMonth(), today.getDate() - back);
  }
  if (period === 'month') return new Date(now.getFullYear(), now.getMonth(), 1);
  return today;
}

export function spentIn(entries, period, category, now) {
  const start = periodStart(period, now).getTime();
  const end = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1).getTime();
  return entries
    .filter((e) => e.type === 'expense' && e.at >= start && e.at < end && (!category || e.category === category))
    .reduce((s, e) => s + e.amount, 0);
}

/**
 * One conversational turn.
 * @param {{lang:string, heard:string, pending:Array, entries:Array, dailyBudget:number|null, now:Date, lastSaved:Array}} input
 *   lastSaved: the entries saved by the most recent "yes", for undo.
 * @returns {{say:string, pending:Array, save?:boolean, undo?:boolean, setBudget?:number, retry?:boolean, warning?:boolean}}
 */
export function respond({ lang, heard, pending = [], entries = [], dailyBudget = null, now = new Date(), lastSaved = [] }) {
  const p = phrases(lang);
  // Silence while a yes/no is pending: ask for the answer, not a repeat.
  if (!heard || !heard.trim()) return { say: pending.length ? p.needYesNo : p.retry, pending, retry: true };
  const intent = classify(heard);
  const prefix = pending.length ? `${p.dropped} ` : '';

  switch (intent.kind) {
    case 'help':
      return { say: p.help, pending };
    case 'undo':
      if (!lastSaved.length) return { say: p.nothingToUndo, pending };
      return { say: p.undone(lastSaved), pending: [], undo: true };
    case 'scam':
      return { say: p.scam(intent.scam), pending: [], warning: true };
    case 'yes':
      return pending.length ? { say: p.saved, pending: [], save: true } : { say: p.whatDidYouSpend, pending: [] };
    case 'no':
      return { say: pending.length ? p.notSaved : p.whatDidYouSpend, pending: [] };
    case 'log':
      return { say: p.confirm(intent.entries), pending: intent.entries };
    case 'setBudget':
      return { say: prefix + p.budgetSet(intent.amount), pending: [], setBudget: intent.amount };
    case 'askLeft': {
      const today = spentIn(entries, 'today', null, now);
      if (!dailyBudget) return { say: prefix + p.noBudget(today), pending: [] };
      if (intent.period !== 'today') {
        // Budget for the period so far: daily budget x days elapsed.
        const days = Math.round((new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1) - periodStart(intent.period, now)) / 86400000);
        const left = Math.max(0, dailyBudget * days - spentIn(entries, intent.period, null, now));
        return { say: prefix + p.periodLeft(intent.period, left), pending: [] };
      }
      const left = dailyBudget - today;
      return { say: prefix + (left > 0 ? p.todayLeft(left, today) : p.overBudget(today, dailyBudget)), pending: [] };
    }
    case 'summary': {
      const start = periodStart(intent.period, now).getTime();
      const inPeriod = entries.filter((e) => e.at >= start).sort((x, y) => x.at - y.at);
      return { say: prefix + p.summary(intent.period, inPeriod), pending: [] };
    }
    case 'person': {
      const key = intent.name.toLowerCase();
      const mine = entries.filter((e) => (e.who || '').toLowerCase().split(/\s+/).includes(key)
        || (e.who || '').toLowerCase() === key);
      const sum = (type) => mine.filter((e) => (e.type === 'income') === (type === 'in')).reduce((s, e) => s + e.amount, 0);
      return { say: prefix + p.person(intent.name, sum('out'), sum('in')), pending: [] };
    }
    case 'askSpent':
      return { say: prefix + p.spent(intent.period, intent.category, spentIn(entries, intent.period, intent.category, now)), pending: [] };
    default:
      return pending.length ? { say: p.needYesNo, pending, retry: true } : { say: p.retry, pending: [], retry: true };
  }
}
