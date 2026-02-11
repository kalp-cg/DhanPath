<p align="center">
  <img src="assets/icon/app_icon.png" width="100" alt="DhanPath Logo"/>
</p>

<h1 align="center">DhanPath — Smart Expense Tracker</h1>

<p align="center">
  <em>AI-powered personal finance app that reads your SMS, tracks every rupee, and gives you real insights — no manual entry needed.</em>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.10+-02569B?logo=flutter" alt="Flutter"/>
  <img src="https://img.shields.io/badge/Dart-3.10+-0175C2?logo=dart" alt="Dart"/>
  <img src="https://img.shields.io/badge/Platform-Android-3DDC84?logo=android" alt="Android"/>
  <img src="https://img.shields.io/badge/License-Private-red" alt="License"/>
  <img src="https://img.shields.io/badge/Version-1.0.0-blue" alt="Version"/>
</p>

---

## ✨ What is DhanPath?

DhanPath is a **fully offline**, privacy-first expense tracker built for **Indian users**. It automatically reads your bank SMS messages, intelligently categorizes transactions, and provides deep financial insights — all without sending a single byte of your data to any server.

> **🔒 100% Offline · 📱 SMS Auto-Parse · 🧠 AI Insights · 🇮🇳 Built for India**

---

## 🚀 Features

### 📊 Core Tracking
- **Auto-SMS Parsing** — Reads bank, UPI, and wallet SMS to auto-detect transactions
- **Multi-Bank Support** — HDFC, ICICI, SBI, Axis, Kotak, PNB, and 10+ more
- **UPI Detection** — PhonePe, Google Pay, Paytm, BHIM — all supported
- **Manual Entry** — Quick expense logging in 2 taps
- **Smart Categorization** — AI assigns categories (Food, Transport, Shopping, etc.)
- **Receipt Scanner** — OCR-powered receipt scanning via Google ML Kit

### 📈 Analytics & Insights
- **Monthly Reports** — Visual breakdown of income vs expenses
- **Spending Heatmap** — Calendar view showing your spending intensity
- **Cash Flow Analysis** — Waterfall charts of money in vs out
- **Merchant Analytics** — See where you spend the most
- **Financial Health Score** — A single number for your financial fitness
- **Impulse Buy Detector** — Flags potentially impulsive purchases

### 💰 Financial Tools
- **Budget Manager** — Set monthly/category budgets with rollover support
- **Savings Goals** — Track progress toward your financial goals
- **Net Worth Tracker** — Assets minus liabilities, tracked over time
- **EMI Tracker** — Monitor loan payments and remaining tenure
- **Credit Card Manager** — Track cards, limits, and due dates
- **Split Bills** — Divide expenses among friends
- **IPO Mandate Tracker** — Auto-detect IPO ASBA blocks/unblocks

### 🔔 Smart Notifications
- **Budget Alerts** — Warnings when nearing budget limits
- **Large Expense Alerts** — Flagged when unusual spending detected
- **Daily Reminders** — Configurable expense logging reminders
- **Weekly Summaries** — Digest of your financial week
- **Streak Tracking** — Gamified daily tracking streaks

### 🛡️ Security & Privacy
- **PIN Lock** — Salted SHA-256 hashed PIN
- **Biometric Auth** — Fingerprint/face unlock support
- **Document Vault** — Encrypted storage for financial documents
- **100% Offline** — Zero data leaves your device
- **Local SQLite** — All data stored on-device only

### 🎓 Student Mode
- **Student Budget Dashboard** — Tailored for student spending patterns
- **Simplified Categories** — Food, Transport, Books, Entertainment
- **Smart Tips** — Student-specific financial advice

### 📤 Export & Backup
- **CSV Export** — Full transaction history as spreadsheet
- **PDF Reports** — Professional monthly reports
- **Data Backup** — Local backup and restore

---

## 🏗️ Architecture

DhanPath follows **Clean Architecture** with clear separation of concerns:

```
lib/
├── core/               # DI, utilities, error handling
│   ├── di/             # Service locator & dependency injection
│   └── utils/          # Result types, helpers
├── data/               # Data layer (repositories impl)
├── domain/             # Business logic (use cases, entities)
│   └── usecases/       # GetAllTransactions, AddTransaction, etc.
├── models/             # Data models (Transaction, Budget, etc.)
├── providers/          # State management (ChangeNotifier)
├── repositories/       # Repository interfaces
├── screens/            # 44 UI screens
├── services/           # 23 services (SMS parsing, DB, notifications, etc.)
├── theme/              # Material 3 theming
├── utils/              # Category icons, currency helpers
├── widgets/            # Reusable UI components
└── main.dart           # App entry point
```

### Key Design Patterns
| Pattern | Usage |
|---------|-------|
| **Clean Architecture** | `domain/` → `data/` → `presentation/` layers |
| **Repository Pattern** | Abstracts data sources behind interfaces |
| **Use Cases** | Single-responsibility business logic units |
| **Provider (MVVM)** | State management via `ChangeNotifier` |
| **Singleton** | `DatabaseHelper`, `NotificationService` |
| **Factory** | `BankParserFactory` for multi-bank SMS parsing |

---

## 🛠️ Tech Stack

| Category | Technology |
|----------|-----------|
| **Framework** | Flutter 3.10+ / Dart 3.10+ |
| **State Management** | Provider |
| **Database** | SQLite via `sqflite` |
| **SMS Parsing** | `telephony` + custom regex engine |
| **Charts** | `fl_chart` |
| **OCR** | Google ML Kit Text Recognition |
| **Security** | `flutter_secure_storage` + `local_auth` + `crypto` |
| **Notifications** | `flutter_local_notifications` + `timezone` |
| **Export** | `csv` + `pdf` + `share_plus` |
| **Typography** | Google Fonts |

---

## 📦 Getting Started

### Prerequisites

- Flutter SDK `^3.10.1`
- Android Studio / VS Code
- Android device or emulator (API 21+)
- Java 17

### Installation

```bash
# 1. Clone the repository
git clone https://github.com/sarim2000/pennywiseai-tracker.git
cd pennywiseai-tracker/pennywise_flutter

# 2. Install dependencies
flutter pub get

# 3. Run the app
flutter run
```

### Release Build

```bash
# Generate release APK
flutter build apk --release

# Generate App Bundle (for Play Store)
flutter build appbundle --release
```

> **Note:** For release builds, create a `key.properties` file in the `android/` directory with your keystore credentials.

---

## 📱 Permissions

| Permission | Why |
|-----------|-----|
| `READ_SMS` | Auto-parse bank transaction messages |
| `RECEIVE_SMS` | Real-time transaction detection |
| `CAMERA` | Receipt scanning via OCR |
| `BIOMETRIC` | Fingerprint/face unlock |
| `NOTIFICATIONS` | Budget alerts & reminders |

> **Privacy:** SMS messages are processed **entirely on-device**. No data is ever uploaded to any server.

---

## 🧪 Testing

```bash
# Run all tests
flutter test

# Run specific test file
flutter test test/providers/transaction_provider_test.dart

# Run with coverage
flutter test --coverage
```

Test coverage includes:
- Transaction model serialization
- SMS parser accuracy (multi-bank)
- Budget calculations
- Provider state management
- Database schema validation
- Category icon mapping

---

## 📂 Supported Banks & Wallets

<table>
<tr>
<td>

**Banks**
- HDFC Bank
- ICICI Bank
- State Bank of India
- Axis Bank
- Kotak Mahindra Bank
- Punjab National Bank
- Bank of India
- Canara Bank
- Union Bank

</td>
<td>

**UPI & Wallets**
- Google Pay
- PhonePe
- Paytm
- BHIM UPI
- Amazon Pay

</td>
<td>

**Card Networks**
- Visa
- Mastercard
- RuPay

</td>
</tr>
</table>

---

## 🗂️ Database Schema

DhanPath uses a comprehensive SQLite schema with **15+ tables**:

| Table | Purpose |
|-------|---------|
| `transactions` | All income/expense records |
| `account_balances` | Bank account balance history |
| `accounts` | Linked bank accounts |
| `budgets` | Monthly/category budgets |
| `subscriptions` | Auto-detected recurring charges |
| `ipo_mandates` | IPO ASBA mandate tracking |
| `bill_reminders` | Upcoming bill due dates |
| `emis` | Active loan EMI tracking |
| `split_bills` | Shared expense tracking |
| `savings_goals` | Financial goal progress |
| `assets` / `liabilities` | Net worth components |
| `net_worth_snapshots` | Historical net worth |
| `credit_cards` | Card limits & billing |
| `rules` | Custom automation rules |
| `unrecognized_sms` | Failed-to-parse SMS queue |

---

## 🤝 Contributing

1. Fork the repository
2. Create your feature branch: `git checkout -b feature/amazing-feature`
3. Commit your changes: `git commit -m 'Add amazing feature'`
4. Push to the branch: `git push origin feature/amazing-feature`
5. Open a Pull Request

---

## 📄 License

This project is **proprietary software**. All rights reserved.

---

<p align="center">
  <strong>Built with ❤️ for the Indian finance community</strong>
  <br/>
  <sub>DhanPath — Your money, your control, your device.</sub>
</p>
