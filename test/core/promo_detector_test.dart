import 'package:flutter_test/flutter_test.dart';
import 'package:dhanpath/core/parsers/bank_parser_factory.dart';
import 'package:dhanpath/core/promo_detector.dart';
import 'package:dhanpath/services/upi_push_notification_service.dart';

void main() {
  const ts = 1763452800000;

  // Real messages from the owner's inbox that were stored as expenses.
  const hdfcPromo1 =
      'Shop at merchant outlets with HDFC Bank Digital Rupee. Make 10 payments of Rs.20+ in July & get Rs.100 CashBack.\nT&C: https://1.hdfc.bank.in/HDFCBK/s/MAMLmxA8';
  const hdfcPromo2 =
      'Pay via HDFC Bank Digital Rupee at canteens, grocery & more on UPI QR & get Rs100 CashBack on 10 payments of Rs 20+ https://1.hdfc.bank.in/HDFCBK/s/GRWVjBoY\nTC';
  const rechargePromo =
      "Rs. 6. Don't miss out on Rs. 6 instant discount on prepaid recharge, no hidden fees.";

  // Real transactions that must keep working.
  const cashbackCredit =
      'Credit Alert!\nRs.20.00 credited to HDFC Bank A/c XX5410 on 21-08-26 from VPA bhimcashback@hdfcbank (UPI 103890820444)\n';
  const upiDebit =
      'Sent Rs.250.00\nFrom HDFC Bank A/C *5410\nTo SWIGGY\nOn 12/11/26\nRef 631245789012\nNot You?\nCall 18002586161/SMS BLOCK UPI to 7308080808';

  group('PromoDetector', () {
    test('adverts are promotional', () {
      expect(PromoDetector.isPromotional(hdfcPromo1), isTrue);
      expect(PromoDetector.isPromotional(hdfcPromo2), isTrue);
      expect(PromoDetector.isPromotional(rechargePromo), isTrue);
      expect(PromoDetector.isPromotional('Exclusive offer! Get flat 20% discount on your next recharge'), isTrue);
    });

    test('completed transactions are not', () {
      expect(PromoDetector.isPromotional(cashbackCredit), isFalse);
      expect(PromoDetector.isPromotional(upiDebit), isFalse);
      expect(PromoDetector.isPromotional('Cashback of Rs 25 credited to your Paytm wallet'), isFalse);
    });

    test('"prepaid" and "present" do not count as payment verbs', () {
      expect(PromoDetector.hasCompletedVerb('special offer on prepaid plans for present users'), isFalse);
      expect(PromoDetector.hasCompletedVerb('You paid Rs 50'), isTrue);
    });
  });

  test('bank SMS path rejects adverts and keeps real transactions', () {
    expect(BankParserFactory.parseTransaction(hdfcPromo1, 'VM-HDFCBK-S', ts), isNull);
    expect(BankParserFactory.parseTransaction(hdfcPromo2, 'AD-HDFCBK-S', ts), isNull);
    expect(BankParserFactory.parseTransaction(cashbackCredit, 'VM-HDFCBK-S', ts), isNotNull);
  });

  test('push path rejects the recharge advert', () {
    for (final pkg in ['net.one97.paytm', 'com.phonepe.app', 'com.google.android.apps.nbu.paisa.user']) {
      expect(
        UpiPushNotificationService.parseNotification(
          pkg: pkg,
          title: 'Rs. 6',
          text: "Don't miss out on Rs. 6 instant discount on prepaid recharge, no hidden fees.",
          timestamp: ts,
        ),
        isNull,
        reason: pkg,
      );
    }
  });
}
