import 'package:flutter_test/flutter_test.dart';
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
}
