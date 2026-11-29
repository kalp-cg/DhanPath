# DhanPath

Offline-first expense tracker and daily budget manager for India. Optional SMS and payment-app notification capture helps reduce manual logging while financial records stay on the device.

DhanPath answers one practical question every day:
"How much can I spend today?"

## What DhanPath Is (Current Build)

DhanPath is a personal finance app that:
- reads supported bank SMS and payment-app notifications on device after permission is granted,
- extracts transaction details using local parser rules,
- keeps all data in local SQLite,
- calculates daily budget from recorded transactions,
- shows monthly spending reports,
- provides app lock options (PIN/biometric where supported).

## Core Features Available Now

### 1) Transaction Capture (On Device)
- Reads supported financial SMS and payment-app notifications when the user enables access.
- Parses recognized Indian banking and UPI transaction messages.
- Full resync option is available to reprocess SMS with updated parsers.
- Unrecognized messages can be reviewed in-app; users can also enter records manually.

### 2) Daily Budget Ring
- Home screen shows daily spend status and budget left.
- Budget updates as transactions are added from SMS or manual entries.
- Helps daily spend decisions quickly.

### 3) Transactions and Activity
- Add/edit/delete transactions.
- View transaction history.
- Basic filters and details screen.

### 4) Insights and Reports
- Monthly breakdown views.
- Category-level spending views.
- PDF and CSV exports for recorded transactions.

### 5) Additional Tools
- Savings goals.
- Recurring bills.
- Statement import.
- Voice entry on devices that support on-device speech recognition.
- Password-protected database backups.

### 6) Privacy and Security
- Offline-first architecture.
- Local SQLite storage.
- App lock flow with secure storage and biometric capability where available.

## Navigation (Current)

Bottom navigation tabs:
- Home
- Activity
- Budgets
- Reports

Settings includes accounts, categories, rules, privacy, backup, and help screens.

## Tech Stack

- Flutter / Dart
- Provider (state management)
- SQLite (`sqflite`)
- Telephony/SMS parsing services
- Local notifications
- Secure storage + local auth

## Project Structure

```text
lib/
  main.dart
  models/
  providers/
  services/
  core/
    parsers/
  screens/
  widgets/
  theme/
```

## Getting Started

### Prerequisites
- Flutter SDK installed
- Android SDK / emulator or physical Android device

### Run locally

```bash
flutter pub get
flutter run
```

### Run tests

```bash
flutter test
```

## Android Permissions Used

- `READ_SMS` and `RECEIVE_SMS` for transaction detection
- `POST_NOTIFICATIONS` for reminders/alerts (Android 13+)
- `USE_BIOMETRIC` for biometric unlock
- Other optional permissions as needed by specific tools/screens

## Current Product Positioning

Use this positioning in demos and docs:
- "Offline-first personal finance tracker"
- "On-device SMS parsing + daily budget control"

Avoid claiming as shipped in current build:
- cloud family sync backend,
- parent-child shared finance workspace,
- server-powered conversational AI assistant.

## Demo Flow (90 seconds)

1. Open app and show daily budget ring.
2. Trigger SMS sync and show found transactions.
3. Open transaction history and filters.
4. Show insights/report screen.
5. End on privacy message: "DhanPath does not send your financial records to its own server."

## License

Private/proprietary project. All rights reserved.
