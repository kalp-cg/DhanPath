import 'package:flutter_test/flutter_test.dart';
import 'dart:io';

import 'package:dhanpath/core/parsers/bank_parser_factory.dart';
import 'package:dhanpath/core/trusted_payment_apps.dart';
import 'package:dhanpath/services/upi_push_notification_service.dart';

void main() {
  final ts = DateTime(2026, 11, 18, 13).millisecondsSinceEpoch;

  test('chat messages that look like payments are not transactions', () {
    for (final pkg in ['com.whatsapp', 'org.telegram.messenger', 'com.google.android.gm']) {
      expect(
        UpiPushNotificationService.parseNotification(
          pkg: pkg,
          title: 'Rahul',
          text: 'I sent you Rs 500 for dinner',
          timestamp: ts,
        ),
        isNull,
        reason: pkg,
      );
    }
  });

  test("DhanPath's own transaction alerts are not re-ingested", () {
    expect(
      UpiPushNotificationService.parseNotification(
        pkg: 'com.dhanpath.tracker',
        title: 'Spent ₹450',
        text: 'Swiggy · Food & Dining · HDFC',
        timestamp: ts,
      ),
      isNull,
    );
  });

  test('payment apps are still parsed', () {
    final t = UpiPushNotificationService.parseNotification(
      pkg: 'com.google.android.apps.nbu.paisa.user',
      title: 'Payment successful',
      text: 'You paid ₹120 to Chai Point',
      timestamp: ts,
    );
    expect(t, isNotNull);
    expect(t!.amount, 120);
  });

  group('fake notifications are never transactions', () {
    Object? parse(String pkg, String title, String text) =>
        UpiPushNotificationService.parseNotification(
          pkg: pkg,
          title: title,
          text: text,
          timestamp: ts,
        );

    test('apps that are not payment or bank apps are ignored', () {
      final fakes = {
        'com.example.fakenotification': ['₹5,000 credited', 'Rs 5000 credited to your A/c XX1234'],
        'com.flipkart.android': ['Paid ₹499', 'Your order is confirmed. Paid ₹499'],
        'com.dream11.fantasy': ['You won!', '₹200 has been credited to your wallet'],
        'com.amazon.mShop.android.shopping': ['Refund', '₹250 refund credited'],
        'com.navigation.maps': ['Paid ₹50 toll', 'Paid ₹50 at toll plaza'],
      };
      fakes.forEach((pkg, t) => expect(parse(pkg, t[0], t[1]), isNull, reason: pkg));
    });

    const gpay = 'com.google.android.apps.nbu.paisa.user';

    test('failed, declined and pending payments are ignored', () {
      expect(parse(gpay, 'Payment failed', '₹300 to Ramesh failed. Money debited will be refunded'), isNull);
      expect(parse('com.phonepe.app', 'Payment declined', 'Your payment of ₹1,200 was declined'), isNull);
      expect(parse('net.one97.paytm', 'Payment pending', '₹500 paid to Sharma Store is pending'), isNull);
    });

    test('collect requests and upcoming debits are ignored', () {
      expect(parse(gpay, 'Rahul requested ₹2,000', 'Pay now with UPI PIN'), isNull);
      expect(parse('com.phonepe.app', 'Collect request', 'Enter UPI PIN to receive ₹5,000 from Lucky Draw'), isNull);
      expect(parse('net.one97.paytm', 'Autopay', '₹199 will be debited on 5 Dec for Netflix'), isNull);
      expect(parse('com.dreamplug.androidapp', 'Bill due', 'Your card bill of ₹4,200 is due tomorrow'), isNull);
    });

    test('an amount alone is not enough', () {
      expect(parse(gpay, 'Balance', 'Your balance is ₹12,000'), isNull);
    });

    test('real completed payments still parse', () {
      expect(parse(gpay, 'Paid ₹20.00 to Sharma Tea Stall', 'Payment was successful'), isNotNull);
      expect(parse('com.phonepe.app', 'Received ₹500', 'Received ₹500 from Amit'), isNotNull);
    });

    test('Kotlin and Dart allowlists match', () {
      final kt = File(
        'android/app/src/main/kotlin/com/dhanpath/tracker/PushNotificationInterceptorService.kt',
      ).readAsStringSync();
      String block(String name) {
        final start = kt.indexOf(name);
        return kt.substring(start, kt.indexOf(')', start));
      }

      List<String> quoted(String src) =>
          RegExp(r'"([^"]+)"').allMatches(src).map((m) => m.group(1)!).toList()..sort();

      expect(quoted(block('TRUSTED_PACKAGES = setOf(')),
          TrustedPaymentApps.packages.keys.toList()..sort());
      expect(quoted(block('TRUSTED_PREFIXES = listOf(')),
          List.of(TrustedPaymentApps.prefixes)..sort());
    });
  });

  group('fake SMS are never transactions', () {
    const body = 'Rs.5000.00 debited from A/c XX1234 on 18-11-26 to VPA rahul@okhdfc. Ref 123456789012';

    test('a phone number cannot pose as a bank', () {
      expect(BankParserFactory.parseTransaction(body, '+919876543210', ts), isNull);
      expect(BankParserFactory.parseTransaction(body, '9876543210', ts), isNull);
    });

    test('promotional headers are ignored', () {
      expect(BankParserFactory.parseTransaction(body, 'VM-HDFCBK-P', ts), isNull);
    });

    test('the real bank header still parses', () {
      expect(BankParserFactory.parseTransaction(body, 'VM-HDFCBK-S', ts), isNotNull);
    });

    test('failed transactions are ignored', () {
      expect(
        BankParserFactory.parseTransaction(
          'Your UPI txn of Rs.500 to rahul@okhdfc failed. Amount debited, if any, will be refunded.',
          'VM-HDFCBK',
          ts,
        ),
        isNull,
      );
    });
  });
}
