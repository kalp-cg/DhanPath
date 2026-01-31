# SMS Parser Upgrade Plan

## Goal
To reach parity with the Kotlin codebase by implementing "smart" validation logic and adding support for all major missing banks.

## Phase 1: Core Intelligence Upgrade (The Brain)
Before adding more banks, we must make the parser smarter to avoid false positives (e.g. confusing year "2025" with account number "2025").

### [compiled_patterns.dart](file:///d:/pennywiseai-tracker/pennywise_flutter/lib/services/compiled_patterns.dart)
- **[NEW] Date Patterns**: Regex to detect dates like `12/05/2025`, `05-Nov-2025` to validate against account numbers.
- **[NEW] RRN Patterns**: Regex for Reference Numbers (12 digits) to ensure they aren't mistaken for accounts.
- **[NEW] Strict Card Patterns**: Keywords like `ending`, `card xx` that strictly denote cards.

### [bank_parser.dart](file:///d:/pennywiseai-tracker/pennywise_flutter/lib/services/bank_parser.dart)
- **[NEW] `isValidAccountLast4(String last4, String fullMessage)`**:
  - Rejects if `last4` matches a year context (e.g. "on 2025").
  - Rejects if `last4` is part of a date or RRN.
- **[NEW] `detectIsCard(String message)`**:
  - Strict logic: If message contains "Account" or "A/c", it is **NOT** a card transaction (unless specific card keywords override).
- **[NEW] `isValidMerchantName(String name)`**:
  - Rejects generic names like "UPI", "VIA", "INFO".

## Phase 2: Massive Bank Expansion (The Reach)
Adding support for missing key banks.

### New Parsers in `bank_parser.dart`
| Category | Banks |
| :--- | :--- |
| **Payments Banks** | Airtel Payments Bank, Jio Payments Bank, Paytm Payments Bank, IPPB |
| **International** | Standard Chartered, Citi Bank, HSBC, DBS, AMEX |
| **Small Finance** | AU Small Finance, Equitas, Ujjivan, Utkarsh |
| **Regional** | South Indian, Karnataka, Saraswat, City Union, JK Bank |
| **Others** | Dhanlaxmi, Indian Overseas, UCO, Central Bank of India |

## Verification Plan
1. **Regression Test**: Ensure HDFC "To MERCHANT On" logic still works.
2. **False Positive Test**: Test with SMS containing "on 31/01/2025" to ensure "2025" isn't picked as account.
3. **Card Test**: Test with "Credited to A/c XX1234" to ensure `isFromCard` is false.
