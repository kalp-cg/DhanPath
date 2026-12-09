import 'package:flutter_test/flutter_test.dart';
import 'package:dhanpath/core/parsers/bank_parser_factory.dart';
import 'package:dhanpath/models/transaction_model.dart';

void main() {
  final ts = DateTime(2026, 12, 8, 12, 0).millisecondsSinceEpoch;

  group('Indian Fintech, Card, Wallet, SFB & MF Parsers', () {
    final samples = <({
      String sender,
      String body,
      String bank,
      double amount,
      TransactionType type,
      String? last4,
      double? balance,
      double? creditLimit,
    })>[
      (
        sender: 'JD-JUPITR-S',
        body:
            'INR 349.00 debited from your Jupiter A/c XX4812 at ZEPTO on 08-12-26. Avl Bal INR 14,200.00',
        bank: 'Jupiter',
        amount: 349.00,
        type: TransactionType.expense,
        last4: '4812',
        balance: 14200.00,
        creditLimit: null,
      ),
      (
        sender: 'AX-SLICEI-S',
        body:
            'Rs. 1,299.00 spent on your slice card ending 7721 at MYNTRA on 08-12-26. Avl Limit: Rs. 48,701.00',
        bank: 'Slice',
        amount: 1299.00,
        type: TransactionType.credit,
        last4: '7721',
        balance: null,
        creditLimit: 48701.00,
      ),
      (
        sender: 'VM-CREDPY-S',
        body:
            'INR 12,500.00 paid to HDFC Card via CRED on 08-12-26. Ref 634219087654.',
        bank: 'CRED',
        amount: 12500.00,
        type: TransactionType.expense,
        last4: null,
        balance: null,
        creditLimit: null,
      ),
      (
        sender: 'AD-ONECDC-S',
        body:
            'Spent Rs. 2,450.00 on OneCard xx9081 at STARBUCKS on 08-Dec-26. Avl credit limit Rs. 1,10,550.00',
        bank: 'OneCard',
        amount: 2450.00,
        type: TransactionType.credit,
        last4: '9081',
        balance: null,
        creditLimit: 110550.00,
      ),
      (
        sender: 'VM-AMZPAY-S',
        body:
            'Rs. 199.00 paid using Amazon Pay balance at UBER on 08-12-26. Avl Bal Rs. 801.00',
        bank: 'Amazon Pay',
        amount: 199.00,
        type: TransactionType.expense,
        last4: null,
        balance: 801.00,
        creditLimit: null,
      ),
      (
        sender: 'AD-LZYPAY-S',
        body:
            'You spent INR 420.00 using LazyPay at SWIGGY on 08-12-26. Avl credit limit: INR 9,580.00',
        bank: 'LazyPay',
        amount: 420.00,
        type: TransactionType.credit,
        last4: null,
        balance: null,
        creditLimit: 9580.00,
      ),
      (
        sender: 'VM-CASHFR-S',
        body:
            'Rs. 999.00 paid to RAZORPAY COURSES via Cashfree on 08-12-26.',
        bank: 'Cashfree',
        amount: 999.00,
        type: TransactionType.expense,
        last4: null,
        balance: null,
        creditLimit: null,
      ),
      (
        sender: 'AD-HDFCPZ-S',
        body:
            'Rs. 320.00 debited from PayZapp wallet xx5544 at DMART on 08-12-26. Bal Rs. 1,680.00',
        bank: 'PayZapp Wallet',
        amount: 320.00,
        type: TransactionType.expense,
        last4: '5544',
        balance: 1680.00,
        creditLimit: null,
      ),
      (
        sender: 'VM-PPEWAL-S',
        body:
            'Paid Rs. 85.00 from PhonePe Wallet to CHAI SUTTA on 08-12-26. Avl Bal Rs. 415.00',
        bank: 'PhonePe Wallet',
        amount: 85.00,
        type: TransactionType.expense,
        last4: null,
        balance: 415.00,
        creditLimit: null,
      ),
      (
        sender: 'JD-JIOPAY-S',
        body:
            'Rs. 299.00 debited from JioPay wallet at JIO RECHARGE on 08-12-26. Bal Rs. 701.00',
        bank: 'JioPay',
        amount: 299.00,
        type: TransactionType.expense,
        last4: null,
        balance: 701.00,
        creditLimit: null,
      ),
      (
        sender: 'JD-JIOBNK-S',
        body:
            'INR 1,500.00 credited to your Jio Payments Bank A/c XX3311 on 08-12-26. Avl Bal INR 5,500.00',
        bank: 'Jio Payments Bank',
        amount: 1500.00,
        type: TransactionType.income,
        last4: '3311',
        balance: 5500.00,
        creditLimit: null,
      ),
      (
        sender: 'AD-NSDLPB-S',
        body:
            'Rs. 600.00 debited from NSDL PB A/c XX2210 at IRCTC on 08-12-26. Avl Bal Rs. 2,400.00',
        bank: 'NSDL Payments Bank',
        amount: 600.00,
        type: TransactionType.expense,
        last4: '2210',
        balance: 2400.00,
        creditLimit: null,
      ),
      (
        sender: 'AX-AMEXIN-S',
        body:
            'Alert: INR 8,400.00 spent on your Amex Card ending 1004 at TAJ HOTELS on 08-12-26. Avl Limit INR 2,41,600.00',
        bank: 'American Express',
        amount: 8400.00,
        type: TransactionType.credit,
        last4: '1004',
        balance: null,
        creditLimit: 241600.00,
      ),
      (
        sender: 'VM-SCBL-S',
        body:
            'INR 2,200.00 debited from SCBL A/c XX8899 at NYKAA on 08-12-26. Bal INR 40,000.00',
        bank: 'Standard Chartered Bank',
        amount: 2200.00,
        type: TransactionType.expense,
        last4: '8899',
        balance: 40000.00,
        creditLimit: null,
      ),
      (
        sender: 'AD-DBSBNK-S',
        body:
            'INR 750.00 debited from digibank by DBS A/c xx6655 via UPI at BLINKIT. Avl Bal INR 19,250.00',
        bank: 'DBS Bank',
        amount: 750.00,
        type: TransactionType.expense,
        last4: '6655',
        balance: 19250.00,
        creditLimit: null,
      ),
      (
        sender: 'JD-EQUITAS-S',
        body:
            'Rs. 1,100.00 debited from A/c XX7123 via UPI to BIGBASKET. Bal Rs. 8,900.00',
        bank: 'Equitas Small Finance Bank',
        amount: 1100.00,
        type: TransactionType.expense,
        last4: '7123',
        balance: 8900.00,
        creditLimit: null,
      ),
      (
        sender: 'AD-JANABK-S',
        body:
            'INR 5,000.00 credited to your A/c XX1456 on 08-12-26. Clear Bal Rs. 25,000.00',
        bank: 'Jana Small Finance Bank',
        amount: 5000.00,
        type: TransactionType.income,
        last4: '1456',
        balance: 25000.00,
        creditLimit: null,
      ),
      (
        sender: 'VM-SURYOD-S',
        body:
            'Rs. 450.00 debited from A/c XX3219 at RELIANCE SMART. Avl Bal Rs. 1,550.00',
        bank: 'Suryoday Small Finance Bank',
        amount: 450.00,
        type: TransactionType.expense,
        last4: '3219',
        balance: 1550.00,
        creditLimit: null,
      ),
      (
        sender: 'VM-UTKRSH-S',
        body:
            'INR 2,000.00 credited to A/c XX9901 on 08-12-26. Bal INR 12,000.00',
        bank: 'Utkarsh Bank',
        amount: 2000.00,
        type: TransactionType.income,
        last4: '9901',
        balance: 12000.00,
        creditLimit: null,
      ),
      (
        sender: 'AD-CUBBNK-S',
        body:
            'Rs. 900.00 debited from A/c XX4310 via UPI at SARAVANA BHAVAN. Avl Bal Rs. 15,100.00',
        bank: 'City Union Bank',
        amount: 900.00,
        type: TransactionType.expense,
        last4: '4310',
        balance: 15100.00,
        creditLimit: null,
      ),
      (
        sender: 'VM-DHANBA-S',
        body:
            'Rs. 1,250.00 debited from A/c xx8765 at LULU MALL. Bal Rs. 10,000.00',
        bank: 'Dhanlaxmi Bank',
        amount: 1250.00,
        type: TransactionType.expense,
        last4: '8765',
        balance: 10000.00,
        creditLimit: null,
      ),
      (
        sender: 'AD-JKBANK-S',
        body:
            'INR 3,500.00 debited from your JK Bank A/c xx2244 at AIRTEL. Avl Bal INR 21,500.00',
        bank: 'JK Bank',
        amount: 3500.00,
        type: TransactionType.expense,
        last4: '2244',
        balance: 21500.00,
        creditLimit: null,
      ),
      (
        sender: 'JD-KGBANK-S',
        body:
            'Rs. 250.00 debited from A/c XX5521 to VPA kseb@sbi on 08-12-26. Bal Rs. 6,750.00',
        bank: 'Kerala Gramin Bank',
        amount: 250.00,
        type: TransactionType.expense,
        last4: '5521',
        balance: 6750.00,
        creditLimit: null,
      ),
      (
        sender: 'AD-KERBNK-S',
        body:
            'Rs. 800.00 credited to your A/c XX1122 on 08-12-26. Bal Rs. 4,800.00',
        bank: 'Kerala Bank',
        amount: 800.00,
        type: TransactionType.income,
        last4: '1122',
        balance: 4800.00,
        creditLimit: null,
      ),
      (
        sender: 'VM-SVCBNK-S',
        body:
            'INR 1,800.00 debited from SVC A/c XX6789 at MEDPLUS. Avl Bal INR 9,200.00',
        bank: 'SVC Co-operative Bank',
        amount: 1800.00,
        type: TransactionType.expense,
        last4: '6789',
        balance: 9200.00,
        creditLimit: null,
      ),
      (
        sender: 'AD-SRSWAT-S',
        body:
            'Rs. 650.00 debited from Saraswat A/c XX3344 at APOLLO PHARMACY. Bal Rs. 11,350.00',
        bank: 'Saraswat Bank',
        amount: 650.00,
        type: TransactionType.expense,
        last4: '3344',
        balance: 11350.00,
        creditLimit: null,
      ),
      (
        sender: 'VM-GRTBNK-S',
        body:
            'INR 5,000.00 debited from A/c XX1199 for RENT on 08-12-26. Bal INR 35,000.00',
        bank: 'Greater Bank',
        amount: 5000.00,
        type: TransactionType.expense,
        last4: '1199',
        balance: 35000.00,
        creditLimit: null,
      ),
      (
        sender: 'AD-HDFCMF-S',
        body:
            'SIP purchase of Rs. 5,000.00 allotted in HDFC Flexi Cap Fund Folio 123456/78.',
        bank: 'HDFC Mutual Fund',
        amount: 5000.00,
        type: TransactionType.investment,
        last4: null,
        balance: null,
        creditLimit: null,
      ),
      (
        sender: 'JD-NAVIMF-S',
        body:
            'SIP purchase of INR 2,500.00 allotted in Navi Nifty 50 Index Fund Folio 98765.',
        bank: 'Navi Mutual Fund',
        amount: 2500.00,
        type: TransactionType.investment,
        last4: null,
        balance: null,
        creditLimit: null,
      ),
      (
        sender: 'VM-PLUXEE-S',
        body:
            'INR 285.00 spent on your Pluxee Meal Card ending 4455 at HALDIRAMS on 08-12-26. Avl Bal INR 1,715.00',
        bank: 'Pluxee',
        amount: 285.00,
        type: TransactionType.expense,
        last4: '4455',
        balance: 1715.00,
        creditLimit: null,
      ),
      (
        sender: 'AD-DOPBNK-S',
        body:
            'Rs. 1,000.00 credited to POSB A/c XX8800 on 08-12-26. Bal Rs. 15,000.00',
        bank: 'Department of Post',
        amount: 1000.00,
        type: TransactionType.income,
        last4: '8800',
        balance: 15000.00,
        creditLimit: null,
      ),
    ];

    for (final s in samples) {
      test('parses ${s.bank} from ${s.sender}', () {
        final parsed = BankParserFactory.parseTransaction(s.body, s.sender, ts);
        expect(parsed, isNotNull, reason: 'Failed for ${s.bank}: ${s.body}');
        expect(parsed!.bankName, s.bank);
        expect(parsed.amount, closeTo(s.amount, 0.01));
        expect(parsed.type, s.type);
        if (s.last4 != null) expect(parsed.accountLast4, s.last4);
        expect(parsed.balance, s.balance);
        if (s.creditLimit != null) expect(parsed.creditLimit, s.creditLimit);
      });
    }

    test('rejects OTP and promo texts on new parsers', () {
      expect(
        BankParserFactory.parseTransaction(
          'Your OTP is 451290 for Rs. 500 transaction on OneCard',
          'AD-ONECDC-S',
          ts,
        ),
        isNull,
      );
      expect(
        BankParserFactory.parseTransaction(
          'Get Rs. 250 cashback offer when you spend Rs. 1000 on Slice card',
          'AX-SLICEI-S',
          ts,
        ),
        isNull,
      );
      expect(
        BankParserFactory.getParser('AD-CLUBTXN-S')?.getBankName(),
        isNot('City Union Bank'),
      );
    });
  });
}
