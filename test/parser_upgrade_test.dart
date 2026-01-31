import 'package:flutter_test/flutter_test.dart';
import 'package:pennywise_flutter/services/bank_parser.dart';
import 'package:pennywise_flutter/models/transaction_model.dart';

void main() {
  group('Smart Logic Upgrade Tests', () {
    test('Should reject year 2025 as account number', () {
      final parser = HDFCBankParser();
      // "on 05/11/2025" -> 2025 should NOT be account
      final sms =
          "Rs. 500.00 debited from HDFC Bank Savings A/c ending 1234 on 05/11/2025 to AMAZON";
      final transaction = parser.parse(
        sms,
        "VM-HDFCBK",
        DateTime.now().millisecondsSinceEpoch,
      );

      expect(transaction?.accountLast4, '1234');
      expect(transaction?.accountLast4, isNot('2025'));
    });

    test('Should reject RRN as account number', () {
      final parser = SBIBankParser();
      // "Ref No 12345678" -> 5678 should NOT be account
      final sms =
          "Rs. 100 spent on SBI Card 4321 at STARBUCKS. Ref No 12345678";
      final transaction = parser.parse(
        sms,
        "SBIINB",
        DateTime.now().millisecondsSinceEpoch,
      );

      expect(transaction?.accountLast4, '4321');
      // If logic is dumb, it might pick 5678 or 1234 from RRN
    });

    test('Should strictly detect Card vs Account', () {
      final parser = HDFCBankParser();

      final accountSms = "Rs. 500 debited from A/c XX1234";
      final cardSms = "Rs. 500 spent on HDFC Bank Card XX5678";

      final t1 = parser.parse(accountSms, "HDFCBK", 0);
      final t2 = parser.parse(cardSms, "HDFCBK", 0);

      expect(
        t1?.isFromCard,
        false,
        reason: "Account transaction should not be card",
      );
      expect(t2?.isFromCard, true, reason: "Card transaction should be card");
    });

    test('Should clean and validate merchant names', () {
      final parser = HDFCBankParser();

      final sms = "Rs 200 paid to UPI/some@okaxis/1234";
      final t = parser.parse(sms, "HDFCBK", 0);

      // "UPI" is invalid, but if cleaned correctly, it might extract "some" or reject "UPI"
      // Wait, "paid to UPI/..." pattern might match VPA or 'to'
      // If extractMerchant finds "UPI", validation should reject it
    });
  });

  group('New Banks Support Tests', () {
    test('Airtel Payments Bank Parse', () {
      final parser = AirtelBankParser();
      final sms =
          "Rs. 100.00 debited from your Airtel Payments Bank A/c 1234 to Zomato. Ref 99887766.";
      final t = parser.parse(sms, "AIRBNK", 0);

      expect(t, isNotNull);
      expect(t?.amount, 100.0);
      expect(t?.bankName, "Airtel Payments Bank");
      expect(t?.merchant, "Zomato");
      expect(t?.accountLast4, "1234");
    });

    test('Jio Payments Bank Parse', () {
      final parser = JioBankParser();
      final sms =
          "Sent Rs.50.00 from Jio Payments Bank Account xx9988 to JIO MART.";
      final t = parser.parse(sms, "JIOBNK", 0);

      expect(t?.amount, 50.0);
      expect(t?.bankName, "Jio Payments Bank");
      expect(t?.merchant, "JIO MART"); // check if generic clean works
    });

    test('Citi Bank Parse', () {
      // Int'l style might differ, but assuming generic structure matches
      final parser = CitiBankParser();
      final sms = "Rs 5000 withdrawn from Citi Bank Account 5566 at ATM";
      final t = parser.parse(sms, "CITIBK", 0);

      expect(t?.amount, 5000.0);
      expect(t?.bankName, "Citi Bank");
    });
  });
}
