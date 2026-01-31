# SMS Parser Enhancement Tasks

## Completed
- [x] Create compiled_patterns.dart with 50+ regex patterns
- [x] Rewrite bank_parser.dart with 15 bank parsers
- [x] Add BOI (Bank of India) parser with merchant extraction
- [x] Add skip filters for OTP/mandates/promos
- [x] Dart analyze passes (lint warnings only)
- [x] Fix SIP double counting in Home Screen
- [x] Fix HDFC "To [MERCHANT] On" extraction
- [x] Add "Clear All Transactions" to Settings
- [x] Push code to GitHub with granular history

## Phase 2: Core Intelligence Upgrade (DONE)
- [x] **Smart Account Validation**: Added `isValidAccountLast4` to reject years/dates
- [x] **Strict Card Detection**: Added `detectIsCard` with strict "Account" keyword exclusion
- [x] **Merchant Validator**: Added `isValidMerchantName` to reject "UPI", "VIA", etc.
- [x] **Refine Regex**: Added Date, RRN, Year Context patterns to compiled_patterns.dart

## Phase 3: Massive Bank Expansion (DONE)
- [x] **Payments Banks**: Airtel, Jio, Paytm, IPPB
- [x] **International/Private**: Standard Chartered, Citi, HSBC, DBS, AMEX
- [x] **Small Finance**: AU, Equitas, Ujjivan, Utkarsh
- [x] **Regional**: South Indian, Karnataka, Saraswat, City Union, JK Bank
- [x] **Others**: Dhanlaxmi, Indian Overseas, UCO, Central, RBL, IDBI

## Final Verification
- [ ] Verify compilation
- [ ] Run regression tests (HDFC, BOI)
- [ ] Run new bank tests (Airtel, Jio)
- [ ] Run smart logic tests (False positive year detection)
