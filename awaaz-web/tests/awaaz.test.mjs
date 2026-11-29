// Run: node --test tests/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { normalizeNumbers, parseEntries, classify, respond, detectCategory } from '../public/js/awaaz.js';

const n = (s) => normalizeNumbers(s).text;

test('native digits and number words', () => {
  assert.equal(n('રમેશને ૫૦૦ આપ્યા'), 'રમેશને 500 આપ્યા');
  assert.equal(n('पाँच सौ रुपये'), '500 रुपये');
  assert.equal(n('दो हज़ार पाँच सौ'), '2500');
  assert.equal(n('डेढ़ हजार'), '1500');
  assert.equal(n('साढ़े तीन सौ'), '350');
  assert.equal(n('પાંચસો રૂપિયા'), '500 રૂપિયા');
  assert.equal(n('બસો'), '200');
  assert.equal(n('હજાર'), '1000');
  assert.equal(n('પચાસ ચા'), '50 ચા');
  assert.equal(n('paanch sau petrol'), '500 petrol');
  assert.equal(n('2,000 rent'), '2000 rent');
  assert.equal(n('1,00,000'), '100000');
});

test('ordinary words are not numbers', () => {
  assert.equal(n('do it now'), 'do it now');
  assert.equal(n('so I paid 20'), 'so I paid 20');
  assert.equal(n('रमेश को 500 दे दो'), 'रमेश को 500 दे दो');
  assert.equal(normalizeNumbers('पाँच सौ chai').usedWords, true);
  assert.equal(normalizeNumbers('500 chai').usedWords, false);
});

test('entries in three languages', () => {
  assert.deepEqual(parseEntries('500 रमेश को दिए'), [{ amount: 500, who: 'रमेश', category: null, type: 'expense' }]);
  assert.deepEqual(parseEntries('રમેશને ૫૦૦ આપ્યા'), [{ amount: 500, who: 'રમેશ', category: null, type: 'expense' }]);
  assert.deepEqual(parseEntries('gave 500 to Ramesh'), [{ amount: 500, who: 'Ramesh', category: null, type: 'expense' }]);
  assert.deepEqual(parseEntries('500 Ramesh ko diye')[0].who, 'Ramesh');
  const two = parseEntries('chai 20 aur 100 petrol');
  assert.deepEqual(two.map((e) => [e.amount, e.category]), [[20, 'Food & Dining'], [100, 'Transportation']]);
  const gu = parseEntries('પાંચસો નું શાક અને પચાસ ની ચા');
  assert.deepEqual(gu.map((e) => [e.amount, e.category]), [[500, 'Groceries'], [50, 'Food & Dining']]);
  const income = parseEntries('रमेश से 2000 मिले')[0];
  assert.equal(income.type, 'income');
  assert.equal(income.who, 'रमेश');
  assert.equal(parseEntries('रमेश को 500 दे दो').length, 1);
});

test('intents', () => {
  assert.equal(classify('हाँ, सही है').kind, 'yes');
  assert.equal(classify('હા, સાચું છે').kind, 'yes');
  assert.equal(classify('haan na').kind, 'yes');
  assert.equal(classify('नहीं').kind, 'no');
  assert.equal(classify('સાચું નથી').kind, 'no');
  assert.equal(classify('आज कितना बचा?').kind, 'askLeft');
  assert.equal(classify('આજે કેટલા બચ્યા?').kind, 'askLeft');
  assert.equal(classify('how much left today').kind, 'askLeft');
  assert.deepEqual(classify('budget 500'), { kind: 'setBudget', amount: 500 });
  assert.deepEqual(classify('मेरा बजट पाँच सौ है'), { kind: 'setBudget', amount: 500 });
  const q = classify('is hafte khane pe kitna gaya');
  assert.equal(q.kind, 'askSpent');
  assert.equal(q.period, 'week');
  assert.equal(q.category, 'Food & Dining');
  assert.equal(detectCategory('આ અઠવાડિયે પેટ્રોલ માં કેટલા ગયા'), 'Transportation');
});

test('scam phrases', () => {
  const cases = {
    'usne bola pin daalo 5000 milenge': 'pinToReceive',
    'enter PIN to receive money': 'pinToReceive',
    'बैंक वाले ने ओटीपी माँगा': 'otp',
    'KYC update link aaya': 'kyc',
    'मेरी लॉटरी लगी है 10000 की': 'prize',
    'collect request aaya 2000 ka': 'collectRequest',
  };
  for (const [heard, kind] of Object.entries(cases)) {
    const turn = respond({ lang: 'hi', heard });
    assert.equal(classify(heard).scam, kind, heard);
    assert.equal(turn.warning, true, heard);
    assert.deepEqual(turn.pending, [], heard);
    assert.match(turn.say, /1930/);
  }
});

test('core flow: log, read back, confirm, ask', () => {
  const now = new Date(2026, 10, 26, 18); // Thursday 26 Nov 2026
  const first = respond({ lang: 'hi', heard: '500 रमेश को दिए', now });
  assert.equal(first.say, '500 रुपये, रमेश। सही है?');
  assert.equal(first.pending.length, 1);
  const yes = respond({ lang: 'hi', heard: 'हाँ', pending: first.pending, now });
  assert.equal(yes.save, true);

  const gu = respond({ lang: 'gu', heard: 'રમેશને ૫૦૦ આપ્યા', now });
  assert.equal(gu.say, '500 રૂપિયા, રમેશ. સાચું છે?');
  assert.equal(respond({ lang: 'gu', heard: 'ના', pending: gu.pending, now }).save, undefined);

  const at = (d, h) => new Date(2026, 10, d, h).getTime();
  const entries = [
    { amount: 120, category: 'Food & Dining', type: 'expense', at: at(26, 9) },
    { amount: 300, category: 'Food & Dining', type: 'expense', at: at(24, 13) },
    { amount: 900, category: 'Food & Dining', type: 'expense', at: at(20, 13) }, // last week
    { amount: 5000, category: 'Income', type: 'income', at: at(26, 10) },
  ];
  assert.equal(respond({ lang: 'hi', heard: 'आज कितना बचा', entries, dailyBudget: 400, now }).say,
    'आज 280 रुपये बचे हैं। आज 120 रुपये खर्च हुए।');
  assert.equal(respond({ lang: 'gu', heard: 'આજે કેટલા બચ્યા', entries, dailyBudget: 100, now }).say,
    'આજનું બજેટ પૂરું થઈ ગયું. આજે 120 રૂપિયા ખર્ચ થયા, બજેટ 100 રૂપિયા હતું.');
  assert.match(respond({ lang: 'en', heard: 'how much left', entries, now }).say, /No budget is set/);
  assert.equal(respond({ lang: 'hi', heard: 'is hafte khane pe kitna gaya', entries, now }).say,
    'इस हफ्ते खाने पर 420 रुपये खर्च हुए।');
  assert.equal(respond({ lang: 'en', heard: 'how much spent on medicine this month', entries, now }).say,
    'Nothing spent on Healthcare this month.');
});

test('salary is not read as a person', () => {
  assert.equal(respond({ lang: 'gu', heard: 'પગાર 20000 મળ્યો' }).say, '20000 રૂપિયા પગાર મળ્યો. સાચું છે?');
  assert.equal(respond({ lang: 'en', heard: 'received 2000 from Rahul' }).say, 'Received 2000 rupees from Rahul. Is that right?');
});

test('misheard input', () => {
  assert.equal(respond({ lang: 'hi', heard: '' }).say, 'माफ़ कीजिए, फिर से बोलिए।');
  assert.equal(respond({ lang: 'gu', heard: '' }).say, 'માફ કરજો, ફરીથી બોલો.');
  const pending = respond({ lang: 'hi', heard: 'चाय 20' }).pending;
  const unclear = respond({ lang: 'hi', heard: 'अच्छा वो', pending });
  assert.equal(unclear.retry, true);
  assert.deepEqual(unclear.pending, pending);
});

test('undo removes the last saved entry, by voice, in three languages', () => {
  const lastSaved = [{ amount: 500, who: 'रमेश' }];
  for (const [lang, heard] of [['hi', 'पिछला हटाओ'], ['gu', 'છેલ્લું કાઢી નાખો'], ['en', 'undo']]) {
    const turn = respond({ lang, heard, lastSaved });
    assert.equal(turn.undo, true, heard);
  }
  assert.equal(respond({ lang: 'hi', heard: 'pichla hatao', lastSaved }).say, 'ठीक है, हटा दिया: 500 रमेश।');
  const none = respond({ lang: 'en', heard: 'undo' });
  assert.equal(none.undo, undefined);
  assert.equal(none.say, 'There is nothing to undo.');
  // "nahi" while confirming is still a plain no, not an undo
  assert.equal(classify('nahi').kind, 'no');
});

test('help and budget onboarding', () => {
  assert.equal(classify('madad').kind, 'help');
  assert.equal(classify('મદદ').kind, 'help');
  assert.match(respond({ lang: 'hi', heard: 'मदद' }).say, /पिछला हटाओ/);
  const set = respond({ lang: 'gu', heard: 'બજેટ 500' });
  assert.equal(set.setBudget, 500);
  assert.equal(set.say, 'બરાબર, રોજનું બજેટ 500 રૂપિયા. હવે બોલો, શું ખર્ચ કર્યો?');
});

test('pronouns are never the payee (real phrases from a phone test)', () => {
  assert.equal(parseEntries('મેં મારા દોસ્ત ને 50 આપ્યા')[0].who, 'દોસ્ત');
  assert.equal(parseEntries('मैंने अपने दोस्त को 50 रुपये दिए')[0].who, 'दोस्त');
  assert.equal(parseEntries('maine mere dost ko 50 diye')[0].who, 'dost');
});

test('silence while confirming asks for yes or no (seen on a phone)', () => {
  const pending = respond({ lang: 'gu', heard: 'ચા 20' }).pending;
  const turn = respond({ lang: 'gu', heard: '', pending });
  assert.equal(turn.say, 'સેવ કરું? હા કે ના બોલો.');
  assert.deepEqual(turn.pending, pending);
});

test('who gave money to whom (real sentences from a phone test)', () => {
  const sig = (s) => parseEntries(s).map((e) => [e.amount, e.type, e.who]);
  assert.deepEqual(sig('સો રૂપિયા મેં દોસ્તને આપ્યા અને બસ્સો રૂપિયા દોસ્તે મને આપ્યા'),
    [[100, 'expense', 'દોસ્ત'], [200, 'income', 'દોસ્ત']]);
  assert.deepEqual(sig('₹50 समोसा वाला ने आप्या, ₹100 दोस्त ने आप्या, ₹500 कोई relative ने आप्या, ₹1,000 मने मारा client आप्या')
    .map(([a, t]) => [a, t]), [[50, 'expense'], [100, 'expense'], [500, 'expense'], [1000, 'income']]);
  assert.equal(parseEntries('दोस्त ने 200 दिए')[0].type, 'income');
  assert.equal(parseEntries('मैंने दोस्त को 200 दिए')[0].type, 'expense');
  assert.equal(parseEntries('dost ne 200 diye')[0].type, 'income');
  assert.equal(parseEntries('dost ne 200 aapya')[0].type, 'expense');
  assert.equal(parseEntries('client gave me 1000')[0].type, 'income');
  assert.equal(respond({ lang: 'gu', heard: 'બસ્સો રૂપિયા દોસ્તે મને આપ્યા' }).say, '200 રૂપિયા મળ્યા, દોસ્ત પાસેથી. સાચું છે?');
});

test('mixed in and out is read back per line, without a misleading total', () => {
  assert.equal(respond({ lang: 'gu', heard: 'સો રૂપિયા મેં દોસ્તને આપ્યા અને બસ્સો રૂપિયા દોસ્તે મને આપ્યા' }).say,
    '2 એન્ટ્રી: 100 દોસ્ત, 200 મળ્યા દોસ્ત પાસેથી. સાચું છે?');
});

test('hisaab: today read out loud, and per person (facts only)', () => {
  const now = new Date(2026, 10, 29, 20);
  const at = (h) => new Date(2026, 10, 29, h).getTime();
  const entries = [
    { amount: 20, who: 'ચા', category: 'Food & Dining', type: 'expense', at: at(9) },
    { amount: 500, who: 'રમેશ', category: null, type: 'expense', at: at(11) },
    { amount: 200, who: 'રમેશ', category: 'Income', type: 'income', at: at(15) },
    { amount: 100, who: 'Ramesh', category: null, type: 'expense', at: new Date(2026, 10, 20).getTime() },
  ];
  assert.deepEqual(classify('આજનો હિસાબ'), { kind: 'summary', period: 'today' });
  assert.deepEqual(classify('aaj ka hisaab sunao'), { kind: 'summary', period: 'today' });
  assert.deepEqual(classify('is hafte ka hisaab'), { kind: 'summary', period: 'week' });
  assert.deepEqual(classify('રમેશનો હિસાબ'), { kind: 'person', name: 'રમેશ' });
  assert.deepEqual(classify('Ramesh ka hisaab'), { kind: 'person', name: 'Ramesh' });
  assert.equal(respond({ lang: 'gu', heard: 'આજનો હિસાબ', entries, now }).say,
    'આજે 3 એન્ટ્રી: 20 ચા, 500 રમેશ, 200 મળ્યા રમેશ પાસેથી. કુલ ખર્ચ 520 રૂપિયા, મળ્યા 200 રૂપિયા.');
  assert.equal(respond({ lang: 'gu', heard: 'રમેશનો હિસાબ', entries, now }).say,
    'રમેશ: તમે 500 રૂપિયા આપ્યા અને 200 રૂપિયા મળ્યા.');
  assert.equal(respond({ lang: 'hi', heard: 'ramesh ka hisaab', entries, now }).say,
    'ramesh को आपने कुल 100 रुपये दिए।');
  assert.equal(respond({ lang: 'en', heard: "today's hisaab", entries: [], now }).say, 'No entries today.');
  assert.equal(respond({ lang: 'hi', heard: 'सुरेश का हिसाब', entries, now }).say, 'सुरेश के नाम से कोई एंट्री नहीं मिली।');
});

test('Indian English as a phone heard it, and any language in one breath', () => {
  const sig = (s) => parseEntries(s).map((e) => [e.amount, e.type, e.who]);
  assert.deepEqual(sig('Sujal give me Rs 20'), [[20, 'income', 'Sujal']]);
  assert.equal(parseEntries('are you give me Rs 100')[0].type, 'income');
  assert.deepEqual(sig('Jatin gave me 100'), [[100, 'income', 'Jatin']]);
  assert.equal(parseEntries('Jatin sent 100 to me')[0].type, 'income');
  assert.deepEqual(sig('I gave Sujal 500'), [[500, 'expense', 'Sujal']]);
  assert.equal(parseEntries('give 20 to Sujal')[0].type, 'expense');
  assert.deepEqual(parseEntries('I gave Sujal 500, Jatin gave me 100, chai 20').map((e) => [e.amount, e.type]),
    [[500, 'expense'], [100, 'income'], [20, 'expense']]);
  assert.equal(parseEntries('Sujal ne mujhe 500 diye')[0].type, 'income');
  assert.equal(parseEntries('Jatin e mane 100 aapya')[0].type, 'income');
});

test('punctuation from the speech engine keeps the name (real phone output)', () => {
  const sig = (s) => parseEntries(s).map((e) => [e.amount, e.type, e.who]);
  assert.deepEqual(sig('Sujal, give me ₹500.'), [[500, 'income', 'Sujal']]);
  assert.deepEqual(sig('Jatin, I gave you 200.'), [[200, 'expense', 'Jatin']]);
  assert.deepEqual(sig('રમેશ, મને 500 આપ્યા.'), [[500, 'income', 'રમેશ']]);
  assert.deepEqual(parseEntries('चाय, 20 रुपये।').map((e) => [e.who, e.category]), [['चाय', 'Food & Dining']]);
  assert.equal(parseEntries('Sujal gave me 500, chai 20').length, 2);
});
