import 'package:flutter_test/flutter_test.dart';
import 'package:dhanpath/core/parsers/bank_parser_base.dart';
import 'package:dhanpath/core/parsers/bank_parser_factory.dart';
import 'package:dhanpath/models/transaction_model.dart';

void main() {
  const ts = 1763452800000;

  test('FamPay wallet credit', () {
    final t = BankParserFactory.parseTransaction(
      'Rs 250 was credited to your account with transaction ID FMPIB123456789 Currently, your account balance is Rs 310 on FamPay.',
      'AX-FAMPAY-S',
      ts,
    );
    expect(t, isNotNull);
    expect(t!.amount, 250);
    expect(t.type, TransactionType.income);
    expect(t.balance, 310);
  });

  test('FamApp by Trio received', () {
    final t = BankParserFactory.parseTransaction(
      'You received Rs.150 from RAHUL SHARMA.. with txn ID FMPIB987654321 Your FamX a/c balance is Rs.420 on FamApp by Trio',
      'VM-TRIOTK-S',
      ts,
    );
    expect(t, isNotNull);
    expect(t!.amount, 150);
    expect(t.type, TransactionType.income);
  });

  test('SBI credit with MREF', () {
    final t = BankParserFactory.parseTransaction(
      'Your A/C XXXXX1234 has credit for MREF 5512 3344 21OCT25 of Rs 2,000.00 on 21/10/25 Avl Bal Rs 12,345.67-SBI',
      'VM-CBSSBI-S',
      ts,
    );
    expect(t, isNotNull);
    expect(t!.amount, 2000);
    expect(t.type, TransactionType.income);
    expect(t.balance, 12345.67);
  });

  test('IPO mandate and payout-pending messages are not transactions', () {
    expect(
      BankParserFactory.parseTransaction(
        'Dear Client ABC1 - Rs.500 of your Funds Payout Request will be credited to Bank A/C no.xxxx1234 by 10 Oct 25 on 6:00 PM subject to credit availability',
        'VM-ANGONE-S',
        ts,
      ),
      isNull,
    );
  });

  ParsedTransaction? parse(String sender, String body) =>
      BankParserFactory.parseTransaction(body, sender, ts);

  // sender, body, amount, type, merchant (null: not checked)
  const expense = TransactionType.expense;
  const income = TransactionType.income;
  final moved = <(String, String, double, TransactionType, String?)>[
    (
      'AD-SBIUPI-S',
      'Dear UPI user A/C X4321 debited by 60.0 on date 14Dec26 trf to ASHA TEA STALL Refno 634900000001. If not u? call 1800111109. -SBI',
      60,
      expense,
      'ASHA TEA STALL',
    ),
    (
      'JD-KOTAKB-S',
      'Sent Rs.15.00 from Kotak Bank AC X1234 to ashatea@okaxis on 14-12-26.UPI Ref 634900000002. Not you, https://kotak.com/x',
      15,
      expense,
      'ashatea',
    ),
    (
      'VM-KOTAKD-S',
      'Sent Rs.205.00 from XXXXXX1234 to ASHA R K on 14/12/2026. UPI ref no. 634900000003. Not you? Tap https://kotk.in/x -Kotak',
      205,
      expense,
      'ASHA R K',
    ),
    (
      'AD-INDBNK-S',
      'Sent Rs.1,440.00 from A/c *4512 on 14-12-26 to ASHA FOODS.RRN 634900000004.Avl Bal Rs.4585.65.Not you? SMS BLOCK to 9289592895-Indian Bank',
      1440,
      expense,
      'ASHA FOODS',
    ),
    (
      'JX-UNIONB-S',
      'Union Bank of India A/c*1234 Dr Rs166.00 on 14-12-26 21:26 by MB 6349000005 ASHA STORE, Bal Rs137.57 Not U?Call 18002333',
      166,
      expense,
      null,
    ),
    (
      'JD-CANBNK-S',
      'A/c XX123 Cr INR 1,00,000.00 on 14/12/26 from ASHA TRADERS; IMPS: 634900000006; Bal INR 1,05,000.00-CanaraBank',
      100000,
      income,
      null,
    ),
    (
      'XY-BDNSMS-S',
      'INR 180.00 debited from A/c XXXXXXXXXX1234 towards UPI/DR/D634900000007/Asha Foods Value 14-DEC-2026 . Clear Bal is INR 9999.99. Bandhan Bank',
      180,
      expense,
      'Asha Foods',
    ),
    (
      'VM-SIBSMS-S',
      'UPI debit:Rs.599.00 A/c X7477, 14-12-26 16:25:29 RRN: 634900000008 Bal:Rs.12345.89 Block A/c? Call18004251809-South Indian Bank',
      599,
      expense,
      null,
    ),
    (
      'VA-KBLBNK-T',
      'Your a/c XX1111 debited for Rs.500.00 on 14-12-26 trf to Asha Distributor. UPI:6*********39.For dispute SMS BLOCK 1111 -KarnatakaBank',
      500,
      expense,
      'Asha Distributor',
    ),
    (
      'JK-SCBANK-S',
      'Dear Customer, there is an NEFT credit of INR 48,796.00 in your account 123xxxx7655 on 14/12/2026.Available Balance:INR 97,885.05 -StanChart',
      48796,
      income,
      null,
    ),
    (
      'VM-BOBTXN-S',
      'Rs.1500.00 transferred from A/c ...1234 to:Asha Rao. Total Bal:Rs.15000.00CR. Avlbl Amt:Rs.15000.00(14-12-2026 10:30:00) - Bank of Baroda',
      1500,
      expense,
      'Asha Rao',
    ),
    (
      'VM-DOPBNK-G',
      'Account No. XXXXXXXX5678 DEBIT with amount Rs. 2000.00 on 14-12-2026. Balance: Rs.18000.00. [D12345678]',
      2000,
      expense,
      null,
    ),
    (
      'JK-CUBANK-S',
      'Your account has been successfully debited with 50.00 on 2026-12-14 towards ASHA MEDIA UPI Autopay -CUB',
      50,
      expense,
      null,
    ),
    // "otp" inside a name is not an OTP.
    (
      'VM-KOTAKB-S',
      'Rs. 5000 credited to your Kotak Bank a/c XX1111 via NEFT from HOTPLATE FOODS. UTR Ref. HDFCH00000000000',
      5000,
      income,
      null,
    ),
    // Paid, even though it names the bill that was due.
    (
      'AD-HDFCBK-S',
      'Sent Rs.5000.00 From HDFC Bank A/C *1111 To ASHA FINANCE for EMI due on 05-12-26 Ref 634900000009',
      5000,
      expense,
      null,
    ),
    // The other side's account being credited is not income.
    (
      'VM-SCBANK-S',
      'Your a/c XX3421 is debited for Rs. 302.00 on 14-12-2026 15:49 and credited to a/c XX1465 (UPI Ref no 634900000010).',
      302,
      expense,
      null,
    ),
    (
      'AX-AXISBK-S',
      'Spent INR 131\nAxis Bank Card no. XX0818\n14-12-26 09:43:27 IST\nAsha Foods\nAvl Limit: INR 217162.72\nNot you? SMS BLOCK 0818',
      131,
      expense,
      'Asha Foods',
    ),
    (
      'AD-KGBANK-S',
      'Your a/c no. XXXX12345 is debited for Rs.160.00 on 14/12/26 05:06 PM and credited to a/c no. XXXXX00019 (UPI Ref no 634900000011)-Kerala Gramin Bank',
      160,
      expense,
      null,
    ),
    (
      'VM-FEDSCP-S',
      'Hi! Your txn of ₹450.00 at Asha Store on your Scapia Federal RuPay credit card was successful. Not you? Go to support.- Federal Bank',
      450,
      expense,
      null,
    ),
  ];
  for (final (sender, body, amount, type, merchant) in moved) {
    test('reads $sender "${body.substring(0, 40)}..."', () {
      final t = parse(sender, body);
      expect(t, isNotNull);
      expect(t!.amount, amount);
      expect(t.type, type);
      expect(t.smsBody, body);
      if (merchant != null) expect(t.merchant, merchant);
    });
  }

  test('the account, a helpline or an amount is never shown as the payee', () {
    for (final (sender, body) in const [
      (
        'VM-KOTAKB-S',
        'Rs. 5000 credited to your Kotak Bank a/c XX1111 via NEFT. UTR Ref. HDFCH00000000000',
      ),
      (
        'VM-PNBSMS-S',
        'Your a/c no XX1234 is debited for Rs 1000 on 14-12-26 12:00:00 and a/c XX456 credited (IMPS Ref no 634900000012) .If not done by you, pl. forward this SMS from registered mobile to 9264092640 to report unauthorized txn & block -PNB',
      ),
    ]) {
      final t = parse(sender, body);
      expect(t, isNotNull);
      expect(t!.merchant, isNull);
    }
    expect(
      parse(
        'VM-PNBSMS-S',
        'A/c X0000 debited INR 125.00 Dt 14-12-26 12:00:00 to Asha Foods thru UPI:634900000013.Bal INR 9000.00-PNB',
      )!.merchant,
      'Asha Foods',
    );
  });

  final notMoved = {
    'a limit or balance is not the amount spent': (
      'AX-AXISBK-S',
      'Spent USD 100 Axis Bank Card no. XX0000 14-12-26 23:32:40 IST ASHA STORE Avl Limit: INR 57888.3 Not you? SMS BLOCK 0000',
    ),
    'card bill payment received': (
      'VM-ICICIT-S',
      'Payment of Rs 26,266.00 has been received on your ICICI Bank Credit Card XX9006 through Bharat Bill Payment System on 14-DEC-26.',
    ),
    'card bill paid through CRED': (
      'JK-CREDIN-S',
      'Payment of Rs.50000 has been successfully credited towards your ICICI Bank Credit Card. Your payment was settled in 3 seconds - CRED',
    ),
    'transfer reached the beneficiary': (
      'JM-SBIPSG-S',
      'Dear Customer, Your NEFT of Rs 1,000.00 with UTR SBIN000000000000 DTD 14/12/2026 credited to Beneficiary AC NO. XX1111 at BKID0000000.-SBI',
    ),
    'upcoming auto-debit': (
      'AD-AXISBK-S',
      'INR 587.64 for Asha Broadband will be auto-debited via Axis Bank Card no. XXxxxx by 27-12-26. Please ensure sufficient limit.',
    ),
    'one-time password': (
      'TX-MYAMEX-S',
      'Your Amex SafeKey One-Time Password for INR 213.50, at ASHA CORP- PAID FEATURES is 000000. Valid for 10 mins.',
    ),
    'EMI conversion advert': (
      'VM-ICICIT-S',
      'You can convert your Credit Card xx0000 outstanding bill of Rs.27169.6 into SmartEMI of Rs.3282 for 9 months. Ignore if any amount is already paid.',
    ),
    'payment that could not go through': (
      'JK-CREDIN-S',
      'Payment of Rs.50000 could not be processed. Please try again later.',
    ),
    'OTP that ends with do not share OTP': (
      'AD-SLCEIT-S',
      '573812 is your OTP for txn of Rs. INR 2.07 at Asha Store on slice card ending with 2887. Do not share OTP. - slice',
    ),
    'OTP glued to its code': (
      'VM-KOTAKB-S',
      'OTP123456 to confirm Rs. 5000 debited from your Kotak Bank a/c XX1111. Do not share it with anyone.',
    ),
    'money blocked for an IPO': (
      'AD-IDFCFB-S',
      'Your ASBA application for ASHA LTD is received and Application value of Rs 14972 is blocked in your registered Bank account.',
    ),
    'bill that is due': (
      'AD-HDFCBK-S',
      'EMI of Rs.5000.00 due on 05-01-27 for loan 1234 will be debited from A/c XX1111. Keep balance.',
    ),
  };
  notMoved.forEach((name, sms) {
    test('ignores: $name', () => expect(parse(sms.$1, sms.$2), isNull));
  });
}
