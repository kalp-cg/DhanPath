import { LANGS, respond, phrases, amountText, spentIn } from './awaaz.js';

// ── State (kept in this browser only) ──
const store = {
  get lang() { return localStorage.getItem('awaaz.lang'); },
  set lang(v) { localStorage.setItem('awaaz.lang', v); },
  get entries() { return JSON.parse(localStorage.getItem('awaaz.entries') || '[]'); },
  set entries(v) { localStorage.setItem('awaaz.entries', JSON.stringify(v)); },
  get budget() { const b = parseFloat(localStorage.getItem('awaaz.budget')); return b > 0 ? b : null; },
  set budget(v) { localStorage.setItem('awaaz.budget', String(v)); },
};

const state = { pending: [], failures: 0, listening: false, speaking: false, handled: true };
const $ = (id) => document.getElementById(id);
let lang = store.lang;
let p = phrases(lang || 'hi');

// ── Speech out ──
let voices = [];
const loadVoices = () => { voices = speechSynthesis.getVoices(); };
if ('speechSynthesis' in window) {
  loadVoices();
  speechSynthesis.addEventListener?.('voiceschanged', loadVoices);
}

function voiceFor(code) {
  return voices.find((v) => v.lang.replace('_', '-') === LANGS[code].speech) ||
    voices.find((v) => v.lang.toLowerCase().startsWith(code));
}

/** Speaks and resolves when done, so the mic never hears its own voice. */
function say(text) {
  if (!('speechSynthesis' in window) || !text) return Promise.resolve(false);
  const voice = voiceFor(lang);
  if (!voice) { note('noVoice'); return Promise.resolve(false); }
  return new Promise((resolve) => {
    speechSynthesis.cancel();
    const u = new SpeechSynthesisUtterance(text);
    u.voice = voice;
    u.lang = voice.lang;
    u.rate = 0.95;
    const done = (ok) => { clearTimeout(timer); state.speaking = false; render(); resolve(ok); };
    const timer = setTimeout(() => done(true), 3000 + text.length * 110);
    u.onend = () => done(true);
    u.onerror = () => done(false);
    state.speaking = true;
    render();
    speechSynthesis.speak(u);
  });
}

// ── Speech in ──
const Recognition = window.SpeechRecognition || window.webkitSpeechRecognition;
let rec = null;

// One continuous session: browsers end a recognition pass at the first short
// pause, which cut people off mid-sentence. Finished phrases are kept and the
// mic restarts until real silence after the last word, a tap, or a limit.
const SILENCE_MS = 1900;
const YES_NO_SILENCE_MS = 1000;
const FIRST_WORD_MS = 7000;
const MAX_MS = 30000;
const session = { said: '', partial: '', endTimer: null, maxTimer: null, id: 0 };

const sessionText = () => [session.said, session.partial].filter((t) => t.trim()).join(' ').trim();

function armEnd(ms) {
  clearTimeout(session.endTimer);
  session.endTimer = setTimeout(() => finish(sessionText()), ms);
}

function listen() {
  if (!Recognition) { note('noRecognition'); showTyping(); return; }
  if (state.listening) { finish(sessionText()); return; } // tap = done
  speechSynthesis?.cancel();
  session.said = '';
  session.partial = '';
  session.id += 1;
  state.handled = false;
  state.listening = true;
  render();
  clearTimeout(session.maxTimer);
  session.maxTimer = setTimeout(() => finish(sessionText()), MAX_MS);
  armEnd(FIRST_WORD_MS);
  startPass(session.id);
}

function startPass(id) {
  if (state.handled || id !== session.id) return;
  rec = new Recognition();
  rec.lang = LANGS[lang].speech;
  rec.interimResults = true;
  rec.maxAlternatives = 1;
  rec.continuous = false;

  rec.onresult = (event) => {
    if (state.handled || id !== session.id) return;
    const result = event.results[event.results.length - 1];
    const words = Array.from(event.results).map((r) => r[0].transcript).join(' ').trim();
    if (result.isFinal) {
      const { confidence } = result[0];
      // Low confidence with nothing usable is dropped; anything understood
      // is read back before it is saved.
      const keep = !(confidence > 0 && confidence < 0.6 && !looksUsable(words));
      if (keep && words) session.said = session.said ? `${session.said} ${words}` : words;
      session.partial = '';
      showHeard(sessionText());
      armEnd(state.pending.length ? YES_NO_SILENCE_MS : SILENCE_MS);
    } else {
      session.partial = words;
      showHeard(sessionText());
      if (words) clearTimeout(session.endTimer); // still talking
    }
  };
  rec.onerror = (event) => {
    if (event.error === 'not-allowed' || event.error === 'service-not-allowed') return stopWith('micBlocked');
    if (event.error === 'network') return stopWith('network');
    if (event.error === 'language-not-supported') return stopWith('noRecognitionLang');
    // no-speech / aborted: this pass heard nothing; the timers decide the end.
  };
  rec.onend = () => {
    if (state.handled || id !== session.id) return;
    setTimeout(() => startPass(id), 250); // keep listening across the pause
  };
  try { rec.start(); } catch { /* already starting; the next onend retries */ }
}

const looksUsable = (text) => /\d/.test(text) || text.split(/\s+/).length <= 5;

function stopWith(key) {
  state.handled = true;
  state.listening = false;
  clearTimeout(session.endTimer);
  clearTimeout(session.maxTimer);
  rec?.abort();
  note(key);
  render();
}

function finish(heard) {
  if (state.handled) return;
  state.handled = true;
  state.listening = false;
  clearTimeout(session.endTimer);
  clearTimeout(session.maxTimer);
  rec?.abort();
  handle(heard);
}

// ── Conversation ──
/** Entries saved by the most recent "yes" (they share a batch id). */
function lastBatch() {
  const entries = store.entries;
  if (!entries.length) return [];
  const batch = entries[entries.length - 1].batch;
  return batch === undefined ? [entries[entries.length - 1]] : entries.filter((e) => e.batch === batch);
}

async function handle(heard) {
  const turn = respond({
    lang, heard, pending: state.pending, entries: store.entries, dailyBudget: store.budget, now: new Date(),
    lastSaved: lastBatch(),
  });
  if (turn.save) {
    const at = Date.now();
    store.entries = [...store.entries, ...state.pending.map((e, i) => ({ ...e, at, batch: at, id: `${at}-${i}` }))];
  }
  if (turn.undo) {
    const remove = new Set(lastBatch().map((e) => e.id));
    store.entries = store.entries.filter((e) => !remove.has(e.id));
  }
  if (turn.setBudget) store.budget = turn.setBudget;
  state.pending = turn.pending;
  state.failures = turn.retry ? state.failures + 1 : 0;
  setReply(turn.say, turn.warning);
  render();

  await say(turn.say);
  // Hands-free yes/no, and one automatic retry; then show examples.
  // Never more than two misses in a row, even while a yes/no is pending.
  const again = (turn.pending.length > 0 || turn.retry) && state.failures < 2;
  if (again && !state.listening) listen();
}

// ── Rendering ──
function setReply(text, warning = false) {
  const el = $('reply');
  el.textContent = text;
  el.classList.toggle('warning', !!warning);
}

function showHeard(text) {
  $('heard-wrap').hidden = !text;
  $('heard').textContent = text ? `“${text}”` : '';
}

const NOTES = {
  noVoice: {
    hi: 'इस ब्राउज़र में हिन्दी आवाज़ नहीं है, इसलिए जवाब सिर्फ़ लिखा दिखेगा।',
    gu: 'આ બ્રાઉઝરમાં ગુજરાતી અવાજ નથી, એટલે જવાબ ફક્ત લખેલો દેખાશે.',
    en: 'This browser has no voice for this language, so replies are shown as text.',
  },
  noRecognition: {
    hi: 'इस ब्राउज़र में आवाज़ पहचान नहीं है। Chrome या Edge खोलिए, या नीचे लिखिए।',
    gu: 'આ બ્રાઉઝરમાં અવાજ ઓળખ નથી. Chrome અથવા Edge ખોલો, અથવા નીચે લખો.',
    en: 'This browser has no speech recognition. Use Chrome or Edge, or type below.',
  },
  noRecognitionLang: {
    hi: 'यह ब्राउज़र हिन्दी आवाज़ नहीं पहचानता।', gu: 'આ બ્રાઉઝર ગુજરાતી અવાજ ઓળખતું નથી.',
    en: 'This browser cannot recognise this language.',
  },
  micBlocked: {
    hi: 'माइक की अनुमति दीजिए (पता-बार में ताले वाला निशान)।', gu: 'માઇકની પરવાનગી આપો (એડ્રેસ બારમાં તાળાનું નિશાન).',
    en: 'Please allow the microphone (lock icon in the address bar).',
  },
  network: {
    hi: 'इंटरनेट नहीं मिला। ब्राउज़र की आवाज़ पहचान को इंटरनेट चाहिए।', gu: 'ઇન્ટરનેટ નથી. બ્રાઉઝરની અવાજ ઓળખ માટે ઇન્ટરનેટ જોઈએ.',
    en: 'No internet. Browser speech recognition needs a connection.',
  },
};
function note(key) { $('notes').textContent = NOTES[key][lang]; }

function showTyping() {
  $('type-form').hidden = false;
  $('type-input').placeholder = p.examples[0];
  $('type-input').focus();
}

function render() {
  if (!lang) return;
  const listening = state.listening;
  $('mic').classList.toggle('listening', listening);
  $('mic').setAttribute('aria-label', listening ? p.listening : p.tapToSpeak);
  $('status').textContent = listening ? p.listening : p.tapToSpeak;
  $('lang-btn').textContent = LANGS[lang].label;
  $('heard-label').textContent = p.youSaid;
  $('yes-btn').textContent = p.yes;
  $('no-btn').textContent = p.no;
  $('confirm').hidden = state.pending.length === 0;

  $('pending').replaceChildren(...state.pending.map((e) => entryRow(e)));

  // Shown before the first try (also lets someone without a mic try it)
  // and again after two misses.
  const ex = $('examples');
  const fresh = !$('heard').textContent && state.pending.length === 0;
  ex.hidden = !(fresh || state.failures >= 2);
  $('examples-label').textContent = p.trySaying;
  ex.querySelectorAll('button').forEach((b) => b.remove());
  const examples = store.budget ? p.examples : [phrases(lang).examplesBudget, ...p.examples];
  for (const sentence of examples) {
    const b = document.createElement('button');
    b.textContent = sentence;
    b.onclick = () => { showHeard(sentence); answer(sentence); };
    ex.append(b);
  }

  const now = new Date();
  const todays = store.entries.filter((e) => e.at >= new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime());
  $('today-label').textContent = p.today;
  $('today-total').textContent = `− ₹${amountText(spentIn(store.entries, 'today', null, now))}`;
  $('budget-line').textContent = store.budget ? p.budgetLine(store.budget) : p.noBudgetLine;
  $('today-list').replaceChildren(...todays.slice().reverse().map((e) => {
    const li = document.createElement('li');
    const w = document.createElement('span');
    w.className = 'w';
    w.textContent = `${e.who || e.category || '—'}`;
    const a = document.createElement('strong');
    a.textContent = `${e.type === 'income' ? '+' : '−'} ₹${amountText(e.amount)}`;
    const x = document.createElement('button');
    x.className = 'x';
    x.textContent = '✕';
    x.setAttribute('aria-label', 'Delete');
    x.onclick = () => { store.entries = store.entries.filter((o) => o.id !== e.id); render(); };
    li.append(w, a, x);
    return li;
  }));
}

function entryRow(e) {
  const row = document.createElement('div');
  row.className = 'entry';
  const who = document.createElement('div');
  who.className = 'who';
  who.textContent = e.who || '—';
  const cat = document.createElement('span');
  cat.className = 'cat';
  cat.textContent = e.category || 'Uncategorized';
  who.append(cat);
  const amt = document.createElement('div');
  amt.className = `amt${e.type === 'income' ? ' in' : ''}`;
  amt.textContent = `${e.type === 'income' ? '+' : '−'} ₹${amountText(e.amount)}`;
  row.append(who, amt);
  return row;
}

// ── Wiring ──
function chooseLanguage(code) {
  lang = code;
  store.lang = code;
  p = phrases(code);
  document.documentElement.lang = code;
  state.pending = [];
  state.failures = 0;
  $('notes').textContent = '';
  $('pick').hidden = true;
  $('talk').hidden = false;
  showHeard('');
  const hello = store.budget ? p.greeting : p.onboarding;
  setReply(hello);
  render();
  say(hello);
}

document.querySelectorAll('.lang').forEach((b) => { b.onclick = () => chooseLanguage(b.dataset.lang); });
$('lang-btn').onclick = () => { $('talk').hidden = true; $('pick').hidden = false; };
$('mic').onclick = listen;
// A tap answers the open question, closing the mic if it is listening.
function answer(word) {
  return state.handled ? handle(word) : finish(word);
}
$('yes-btn').onclick = () => { showHeard(p.yes); answer('haan'); };
$('no-btn').onclick = () => { showHeard(p.no); answer('nahi'); };
$('type-btn').onclick = showTyping;
$('type-form').onsubmit = (ev) => {
  ev.preventDefault();
  const text = $('type-input').value.trim();
  if (!text) return;
  $('type-input').value = '';
  showHeard(text);
  answer(text);
};

if (lang && LANGS[lang]) {
  $('talk').hidden = false;
  document.documentElement.lang = lang;
  setReply(store.budget ? p.greeting : p.onboarding);
  render();
} else {
  $('pick').hidden = false;
}
