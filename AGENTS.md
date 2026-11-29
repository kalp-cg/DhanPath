# DhanPath

<!-- Global rules: ~/dev-skills/AGENTS.md (auto-loaded, don't duplicate here) -->

## What this is
Offline-first daily budget, automated SMS & UPI notification tracking, and natural voice logging for Indian personal finance.

## Stack
- Flutter (Dart) & Android Native (Kotlin)
- Local SQLite (`sqflite`) & `shared_preferences`
- `provider` state management
- On-device speech recognition & regex parsing

## Commands
| Task | Command |
|---|---|
| install | `flutter pub get` |
| dev | `flutter run` |
| test | `flutter test` |
| build | `flutter build apk --debug` |

## Project rules
- Khadi Paper aesthetic: Canvas (`#F5F2EB`), Card (`#FBFAF6`), Forest Green (`#14532D`), Saffron Accent (`#D97706`), 0px sharp corners.
- Strict 100% on-device privacy: No telemetry, no external network backend.
- Truthful data integrity: Never fabricate financial statistics or fallback categories; render clean zero/empty states instead.
