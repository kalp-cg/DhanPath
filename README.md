<p align="center">
  <img src="docs/design/logo.png" alt="DhanPath — धनपथ, path of wealth" width="640">
</p>

<p align="center">
  <b>How much can I spend today?</b><br>
  An offline-first daily budget for India that fills itself from bank SMS and UPI alerts,<br>
  and that you can talk to in Hindi, Gujarati or English.
</p>

<p align="center">
  <a href="https://github.com/kalp-cg/DhanPath/actions/workflows/dart.yml"><img src="https://github.com/kalp-cg/DhanPath/actions/workflows/dart.yml/badge.svg" alt="Flutter CI"></a>
  <img src="https://img.shields.io/badge/Flutter-3.32-02569B?logo=flutter" alt="Flutter 3.32">
  <img src="https://img.shields.io/badge/platform-Android%207%2B-3DDC84?logo=android&logoColor=white" alt="Android 7+">
  <img src="https://img.shields.io/badge/tests-300%20passing-14532D" alt="300 tests">
  <img src="https://img.shields.io/badge/data-stays%20on%20device-D97706" alt="Data stays on device">
  <img src="https://img.shields.io/badge/license-MIT-1C1917" alt="MIT">
</p>

---

Most expense apps ask you to type every chai and auto ride, so people give up within a week. DhanPath reads the transaction alerts your bank and UPI apps already send, turns them into a ledger **on the phone**, and gives you one number every morning: what you can spend today without breaking the month.

For people who find banking screens hard, **Awaaz** (आवाज़, "voice") is a second way in: one big microphone. Say what you spent, hear it read back, say "haan", and it is saved. Ask "aaj kitna bacha?" and it answers out loud.

There is no account, no server and no analytics SDK. Financial data never leaves the device.

**▶ [Watch the 3-minute demo](https://youtube.com/shorts/DMbmN2cU_HQ)** · **[Try Awaaz in your browser](https://kalp-cg.github.io/dhanpath-awaaz/)**

<p align="center">
  <img src="docs/design/home.png" width="23%" alt="Home: you can spend ₹840 today">
  <img src="docs/design/activity.png" width="23%" alt="Activity">
  <img src="docs/design/budgets.png" width="23%" alt="Budgets">
  <img src="docs/design/reports.png" width="23%" alt="Reports">
  <br><sub>Screen designs (sample data). Khadi Paper style: canvas #F5F2EB, forest green #14532D, saffron #D97706, square corners.</sub>
</p>

## For judges (India Runs on Voice, Round 2)

DhanPath is an existing Android app. **Awaaz**, its voice layer, was built during the hackathon.

```bash
git clone https://github.com/kalp-cg/DhanPath.git
cd DhanPath
docker compose up        # then open http://localhost:8080 in Chrome or Edge
```

- The browser version of Awaaz opens with no API keys and no `.env` file (`.env.example` lists the one optional setting). If port 8080 is busy, run `AWAAZ_PORT=8091 docker compose up`.
- **Demo video (2:56):** https://youtube.com/shorts/DMbmN2cU_HQ
- **Live link:** https://kalp-cg.github.io/dhanpath-awaaz/ · **Pitch deck:** [awaaz-web/docs/pitch-deck.pdf](awaaz-web/docs/pitch-deck.pdf)
- **Built during the hackathon** (commits dated 29 Nov 2026): `awaaz-web/` (browser app and tests), `lib/services/awaaz/` and `lib/screens/awaaz_screen.dart` (Awaaz in the Android app), the money-direction and Hindi/Gujarati parsing in `lib/services/compound_voice_parser.dart`, and `test/awaaz/`.
- No microphone? Tap the example sentences, or the keyboard icon.

## Contents

- [What it does](#what-it-does)
- [Awaaz: the voice assistant](#awaaz-the-voice-assistant)
- [Why the numbers can be trusted](#why-the-numbers-can-be-trusted)
- [How it works](#how-it-works)
- [Run it](#run-it)
- [Tests](#tests)
- [Privacy and permissions](#privacy-and-permissions)
- [Project layout](#project-layout)
- [Limits](#limits)
- [Roadmap](#roadmap)

## What it does

| | |
|---|---|
| **Daily allowance** | Monthly budget minus what you have spent, spread over the days left. Home shows *you can spend ₹X today*. Overspend today and tomorrow's number shrinks, without fuss. |
| **Automatic capture from SMS** | 34 dedicated Indian bank parsers (SBI, HDFC, ICICI, Axis, Kotak, PNB, BoB, Canara, Union and others, plus payments banks) and a generic parser for 68 known bank sender IDs. A full re-sync re-reads the inbox with the latest parsers. |
| **UPI app notifications** | GPay, PhonePe, Paytm, BHIM, CRED, YONO and other bank apps. This catches small UPI payments that some banks never send an SMS for. |
| **Statement import** | SBI and HDFC PDF statements, de-duplicated against what is already in the ledger. |
| **Voice** | Awaaz (below), plus a Hinglish multi-entry logger: *"chai 20, auto 30, received 2000 from Rahul"* gives three entries in one go. |
| **Cash and manual entry** | Quick cash screen and a full add/edit form. |
| **Budgets** | Per-category monthly budgets with optional rollover and an alert as you approach a limit. |
| **Reports and export** | Monthly and category breakdowns; CSV and PDF export; financial-year (April to March) export for tax time. |
| **Rules** | Teach it once ("SHARMA STORES is Groceries") and later transactions follow. |
| **Savings goals and bills** | Goals with progress tracking; recurring bills with reminders. |
| **Security** | PIN (salted hash) and biometric app lock with lockout, screenshots blocked while App Lock is on, and password-encrypted backups you can restore on another phone. |

## Awaaz: the voice assistant

One screen, a language picker (हिन्दी · ગુજરાતી · English) and a giant mic. Every entry is **read back and saved only after a spoken or tapped yes**.

| You say | Awaaz says |
|---|---|
| 500 रमेश को दिए | 500 रुपये, रमेश। सही है? → *हाँ* → ठीक है, सेव कर दिया। |
| રમેશને ૫૦૦ આપ્યા | 500 રૂપિયા, રમેશ. સાચું છે? → *ના* → ઠીક છે, સેવ નથી કર્યું. ફરીથી બોલો. |
| chai 20 aur 100 petrol | 2 entries: 20 chai, 100 petrol. Total 120 rupees. Is that right? |
| आज कितना बचा? | आज 280 रुपये बचे हैं। आज 120 रुपये खर्च हुए। |
| is hafte khane pe kitna gaya | इस हफ्ते खाने पर 420 रुपये खर्च हुए। |
| આજનો હિસાબ | આજે 3 એન્ટ્રી: 20 ચા, 500 રમેશ, 200 મળ્યા રમેશ પાસેથી. કુલ ખર્ચ 520 રૂપિયા, મળ્યા 200 રૂપિયા. |
| સો રૂપિયા મેં દોસ્તને આપ્યા અને બસ્સો દોસ્તે મને આપ્યા | 2 એન્ટ્રી: 100 દોસ્ત, 200 મળ્યા દોસ્ત પાસેથી. સાચું છે? (one out, one in) |
| usne bola PIN daalo, 5000 milenge | सावधान। पैसे लेने के लिए कभी UPI पिन नहीं डालना पड़ता… शक हो तो 1930 पर कॉल कीजिए। |
| *(mumbled)* | माफ़ कीजिए, फिर से बोलिए। After two misses it shows three example sentences to tap. |

- **Numbers in any form:** `500`, `५००`, `૫૦૦`, `पाँच सौ`, `પાંચસો`, `paanch sau`, `डेढ़ हजार`, `साढ़े तीन सौ`. Word-only amounts are always read back.
- **No false numbers:** "रमेश को 500 **दे दो**" is one entry of 500, not 500 and 2. "do it" and "so I paid" stay words.
- **Truthful answers:** with no budget set, Awaaz says so and offers to set one; it never estimates. Unknown payees, such as a person's name, stay *Uncategorized* and are never guessed.
- **Scam warnings** for common UPI fraud scripts: PIN to receive money, OTP requests, KYC links, lottery prizes, collect requests and screen-sharing apps. This is a helper, not a guarantee. It reacts only to what you say, and points to the national cyber-fraud helpline 1930.
- **Fix and learn by voice:** "पिछला हटाओ" / "છેલ્લું કાઢી નાખો" / "undo" removes the last saved entry and says what it removed; "मदद" / "help" lists what you can say. Example sentences can be tapped before the first try.
- **Hands-free turn-taking:** native text-to-speech reports when a sentence ends, so the mic opens only after Awaaz stops talking and never hears itself.
- **Private by default:** recognition is on-device. If the phone lacks the offline Hindi or Gujarati pack, Awaaz asks before using online recognition.

The conversation logic is a pure function, `AwaazEngine.respond(language, heard, pending, ledger) → turn`, so the whole dialogue is unit-tested without a phone. A browser version for demos: **[live demo](https://kalp-cg.github.io/dhanpath-awaaz/)** · [code](https://github.com/kalp-cg/dhanpath-awaaz).

## Why the numbers can be trusted

A budget app is only useful if its ledger is right. Most of the parsing code is about what **not** to record:

| Arrives as | Example | Result |
|---|---|---|
| Notification from a non-payment app | Shopping deal *"Paid ₹499"*, game *"₹200 credited"*, a spoofing app | Ignored: only an allowlist of payment and bank apps is read |
| Failed or pending payment | *"₹300 to Ramesh failed. Money debited will be refunded"* | Ignored |
| Request, not a payment | *"Rahul requested ₹2,000"*, collect requests | Ignored |
| Upcoming debit or bill | *"₹199 will be debited on 5 Dec"*, *"bill of ₹4,200 is due"* | Ignored |
| Advert with an amount | *"Get Rs.100 cashback"*, *"Flat 20% off"* | Ignored |
| SMS from a phone number | A forwarded fake *"Rs.5000 debited"* | Ignored: banks send from registered headers like `VM-HDFCBK-S` |
| Promotional SMS header | `VM-HDFCBK-P` | Ignored (TRAI's promotional marker) |
| OTP | *"Your OTP is …"* | Never stored |
| Same payment, twice | Bank SMS plus GPay notification, or a group-summary notification | Stored once |
| Unknown bank format | A real bank SMS no parser understands | Kept for your review, not silently dropped |

Each row is covered by tests. The Android allowlist and the Dart allowlist are compared by a test, so they cannot drift apart.

## How it works

```mermaid
flowchart LR
  subgraph Android["Android (Kotlin)"]
    SMS[SMS receiver]
    NL[Notification listener<br/>trusted apps only]
    MIC[Speech recognizer]
    TTS[Text-to-speech]
  end
  subgraph Dart["Flutter (Dart)"]
    P[Bank parsers ×42]
    UPI[UPI notification parser]
    F{Filters<br/>sender · promo · not-moved}
    D[Duplicate detector]
    C[Categories + rules]
    DB[(SQLite<br/>on device)]
    PR[TransactionProvider<br/>daily allowance]
    AW[Awaaz engine<br/>intents · replies]
  end
  SMS --> P --> F
  NL --> UPI --> F
  F --> D --> C --> DB --> PR --> UI[Home · Activity · Budgets · Reports]
  MIC --> AW -->|read back, wait for yes| DB
  PR --> AW --> TTS
```

- **State:** `provider` with an MVVM-style `TransactionProvider`. Use cases and repositories live in `lib/domain` and `lib/data`.
- **Storage:** `sqflite` with versioned migrations. Secrets such as the PIN hash go in `flutter_secure_storage`.
- **Native bridge:** `MainActivity.kt` exposes method channels for speech output, the notification queue and screen privacy. The notification listener queues alerts to disk, so payments that arrive while the app is closed are not lost.

## Run it

**Requirements:** Flutter 3.32+ (Dart 3.8+), Android SDK, and an Android 7.0+ phone. SMS and notification capture need a real device.

```bash
git clone https://github.com/kalp-cg/DhanPath.git
cd DhanPath
flutter pub get
flutter run                                         # on a connected phone
flutter run --dart-define=DHANPATH_UNLOCK_PRO=true  # demo build: Pro features unlocked
```

**First run on the phone:**
1. Allow **SMS** when asked. Transactions from your inbox are imported.
2. Tap the **notification access** banner on Home and enable DhanPath, for UPI app alerts.
3. Set a **monthly budget** to see the daily allowance.
4. Tap **Awaaz** on the home screen (or long-press the app icon, then *Speak expense*) and pick a language.

**Release build:** create `android/key.properties` with your upload keystore (never commit it; it is gitignored), then run `flutter build appbundle`.

## Tests

```bash
flutter analyze   # no issues
flutter test      # 300 tests
```

| Area | What is covered |
|---|---|
| Bank SMS parsers | Indian PSU, private and payments banks, international formats, formats real users reported as missed |
| Fake and junk input | Spoofed apps, failed/requested/upcoming payments, adverts, phone-number senders, allowlist sync |
| Awaaz | Number words in three scripts, intents, read-back, confirm/cancel, budget answers, scam phrases |
| Ledger integrity | Duplicate detection, category migration, rule learning, PDF statement import |
| Security | Backup encryption round-trip, PIN lockout, backup snapshot format |
| UI | Home allowance hero, transactions list, edit flow, quick expense |

CI runs analyze and the full suite on every push to `main`.

## Privacy and permissions

Everything is parsed and stored on the device; DhanPath has no backend. Full policy: [PRIVACY.md](PRIVACY.md).

| Permission | Why | If denied |
|---|---|---|
| `READ_SMS`, `RECEIVE_SMS` | Read bank transaction alerts | Add entries manually or import a statement |
| Notification access | Read UPI app payment alerts (allowlisted apps only) | SMS and manual entry still work |
| `RECORD_AUDIO` | Voice entry and Awaaz, only after you open them | Type instead |
| `POST_NOTIFICATIONS` | Budget alerts and bill reminders | No alerts |
| `INTERNET` | Google Play billing for Pro | Financial data never uses it |

Android cloud backup is disabled; you control your own encrypted backups.

## Project layout

```
lib/
  core/
    parsers/              42 bank SMS parsers + factory
    categories.dart       one category vocabulary, never guesses
    promo_detector.dart   adverts and money that did not move
    trusted_payment_apps.dart
  services/
    awaaz/                Indic numbers, intents, engine, languages
    sms_service.dart      inbox sync and live SMS
    upi_push_notification_service.dart
    database_helper.dart  schema and migrations
    backup_*.dart         encrypted backups
  screens/                home, activity, budgets, reports, awaaz, settings…
  providers/              TransactionProvider (daily allowance), goals, bills
android/app/src/main/kotlin/com/dhanpath/tracker/
  MainActivity.kt                         method channels, text-to-speech
  PushNotificationInterceptorService.kt   notification listener
test/                     300 tests
awaaz-web/                Awaaz in the browser (docker compose up)
docs/                     designs, brand assets, roadmap
```

## Limits

- **Android only for now.** SMS and notification reading are Android features; the iOS project is not maintained, and iOS does not allow apps to read SMS.
- **Bank formats change.** A new SMS format can go unread until a parser is updated. Such messages appear under *Unrecognized SMS* instead of being lost.
- **Speech quality varies** by phone, accent and noise. Offline Gujarati packs are missing on many phones, and online recognition then needs internet and your permission. The read-back step means a misheard amount is never saved silently.
- **Categories are keyword-based** and deliberately conservative: unknown stays Uncategorized.

## Roadmap

See [docs/ROADMAP.md](docs/ROADMAP.md). Next up: trip and event mode, and Awaaz pilots with first-time UPI users around Rajkot.

## License

[MIT](LICENSE) © 2026 DhanPath
