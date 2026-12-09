import 'dart:ffi';
import 'dart:io';

import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/services/database_helper.dart';
import 'package:dhanpath/services/pdf_statement_parser.dart';
import 'package:dhanpath/services/statement_importer_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import 'package:sqlite3/open.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

void main() {
  late Directory tempDir;

  setUpAll(() {
    try {
      open.overrideFor(
        OperatingSystem.linux,
        () => DynamicLibrary.open('libsqlite3.so.0'),
      );
    } catch (_) {}
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('dhanpath_importer_test_');
    await databaseFactory.setDatabasesPath(tempDir.path);
    await DatabaseHelper.instance.close();
    await DatabaseHelper.instance.database;
  });

  tearDown(() async {
    await DatabaseHelper.instance.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('CSV header guessing and Indian debit/credit mapping work end-to-end', () {
    const csv =
        'Txn Date,Narration,Debit Amt,Credit Amt,Closing Balance\n'
        '08/12/2026,UPI/SWIGGY/4421,349.00,,14651.00\n'
        '09/12/2026,NEFT SALARY CREDIT,,50000.00,64651.00\n';

    final sheet = StatementImporterService.parseCsvContent(csv);
    expect(sheet.headers.length, 5);
    expect(sheet.rows.length, 2);
    expect(sheet.guessedMapping.dateColumn, 0);
    expect(sheet.guessedMapping.descriptionColumn, 1);
    expect(sheet.guessedMapping.debitColumn, 2);
    expect(sheet.guessedMapping.creditColumn, 3);
    expect(sheet.guessedMapping.balanceColumn, 4);

    final mapped = StatementImporterService.mapTabularRowsToTransactions(
      rows: sheet.rows,
      mapping: sheet.guessedMapping,
      bankName: 'HDFC Bank',
    );
    expect(mapped.length, 2);
    expect(mapped[0].type, TransactionType.expense);
    expect(mapped[0].amount, 349.0);
    expect(mapped[0].balance, 14651.0);
    expect(mapped[1].type, TransactionType.income);
    expect(mapped[1].amount, 50000.0);
    expect(mapped[1].balance, 64651.0);
  });

  test('UPI wallet PDF fallback parser handles paid and received lines', () {
    const text =
        '08 Dec 2026 Paid to Swiggy ₹349.00\n'
        '09 Dec 2026 Received from Rahul ₹500.00\n';

    final txns = StatementImporterService.extractUpiWalletPdfLines(
      text,
      'Google Pay',
    );
    expect(txns.length, 2);
    expect(txns[0].type, TransactionType.expense);
    expect(txns[0].amount, 349.0);
    expect(txns[1].type, TransactionType.income);
    expect(txns[1].amount, 500.0);
  });

  test('previewTransactions detects duplicates, calculates variance, and commitImport skips duplicates', () async {
    final db = await DatabaseHelper.instance.database;
    await db.insert('accounts', {
      'bank_name': 'HDFC Bank',
      'account_number': '1234',
      'account_type': 'Savings',
      'current_balance': 64000.0,
      'is_active': 1,
    });

    final existing = Transaction(
      amount: 349.0,
      merchantName: 'Swiggy',
      category: 'Food',
      type: TransactionType.expense,
      date: DateTime(2026, 12, 8),
      description: 'UPI/SWIGGY/4421',
      bankName: 'HDFC Bank',
    );
    await DatabaseHelper.instance.create(existing);

    final importer = StatementImporterService();
    const csv =
        'Txn Date,Narration,Debit Amt,Credit Amt,Closing Balance\n'
        '08/12/2026,UPI/SWIGGY/4421,349.00,,63651.00\n'
        '09/12/2026,BIGBASKET GROCERIES,1200.00,,62451.00\n';
    final sheet = StatementImporterService.parseCsvContent(csv);
    final parsed = StatementImporterService.mapTabularRowsToTransactions(
      rows: sheet.rows,
      mapping: sheet.guessedMapping,
      bankName: 'HDFC Bank',
    );

    final preview = await importer.previewTransactions(
      parsed,
      accountNumber: '1234',
    );
    expect(preview.duplicateCount, 1);
    expect(preview.importableCount, 1);
    expect(preview.closingBalanceInStatement, 62451.0);
    expect(preview.closingBalanceVariance, closeTo(-1549.0, 0.01));

    final inserted = await importer.commitImport(preview.candidates);
    expect(inserted, 1);

    final all = await DatabaseHelper.instance.readAllTransactions();
    expect(all.length, 2);
  });

  test('PdfStatementParser handles password-protected PDFs accurately', () async {
    final doc = PdfDocument();
    doc.security.userPassword = 'pan1995';
    doc.pages.add().graphics.drawString(
          '08/12/2026 UPI-ZOMATO 450.00 Dr 12000.00 Cr',
          PdfStandardFont(PdfFontFamily.helvetica, 12),
        );
    final bytes = await doc.save();
    doc.dispose();

    final parser = PdfStatementParser();
    expect(
      () => parser.extractTextFromPdfBytes(bytes),
      throwsA(isA<PdfPasswordRequiredException>()),
    );
    expect(
      () => parser.extractTextFromPdfBytes(bytes, password: 'wrong'),
      throwsA(isA<PdfPasswordRequiredException>()),
    );

    final unlocked = parser.extractTextFromPdfBytes(bytes, password: 'pan1995');
    expect(unlocked, contains('ZOMATO'));
  });
}
