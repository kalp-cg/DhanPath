import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:csv/csv.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart' hide Transaction;
import '../core/categories.dart';
import '../models/transaction_model.dart';
import 'database_helper.dart';
import 'pdf_statement_parser.dart';
import 'rule_service.dart';

class TabularColumnMapping {
  final int dateColumn;
  final int descriptionColumn;
  final int? amountColumn; // Single signed or directional column
  final int? debitColumn;
  final int? creditColumn;
  final int? balanceColumn;

  const TabularColumnMapping({
    required this.dateColumn,
    required this.descriptionColumn,
    this.amountColumn,
    this.debitColumn,
    this.creditColumn,
    this.balanceColumn,
  });
}

class ParsedTabularSheet {
  final List<String> headers;
  final List<List<String>> rows;
  final TabularColumnMapping guessedMapping;

  const ParsedTabularSheet({
    required this.headers,
    required this.rows,
    required this.guessedMapping,
  });
}

class StatementCandidate {
  final Transaction transaction;
  final bool isDuplicate;
  final bool selected;

  const StatementCandidate({
    required this.transaction,
    this.isDuplicate = false,
    this.selected = true,
  });
}

class StatementPreviewResult {
  final List<StatementCandidate> candidates;
  final int duplicateCount;
  final double? closingBalanceInStatement;
  final double? closingBalanceVariance;

  const StatementPreviewResult({
    required this.candidates,
    required this.duplicateCount,
    this.closingBalanceInStatement,
    this.closingBalanceVariance,
  });

  int get importableCount =>
      candidates.where((c) => !c.isDuplicate && c.selected).length;
}

class StatementImporterService {
  static const _xlsxChannel = MethodChannel(
    'com.dhanpath.tracker/statement_xlsx',
  );

  /// Parses raw CSV string cleanly into headers, rows, and auto-guessed columns.
  static ParsedTabularSheet parseCsvContent(String csvContent) {
    final normalized = csvContent.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final rawRows = const CsvToListConverter(
      eol: '\n',
      shouldParseNumbers: false,
    ).convert(normalized);

    return _fromRawMatrix(rawRows);
  }

  /// Extracts rows from an `.xlsx` file via Android SDK Zip/SAX bridge.
  Future<ParsedTabularSheet> parseXlsxFile(String filePath) async {
    final raw = await _xlsxChannel.invokeMethod<List<dynamic>>(
      'extractXlsxRows',
      {'filePath': filePath},
    );
    if (raw == null || raw.isEmpty) {
      return const ParsedTabularSheet(
        headers: [],
        rows: [],
        guessedMapping: TabularColumnMapping(dateColumn: 0, descriptionColumn: 1),
      );
    }
    final matrix = raw
        .whereType<List<dynamic>>()
        .map((r) => r.map((c) => c?.toString() ?? '').toList())
        .toList();
    return _fromRawMatrix(matrix);
  }

  static ParsedTabularSheet _fromRawMatrix(List<List<dynamic>> rawRows) {
    final nonEmpty = rawRows
        .map((r) => r.map((c) => c.toString().trim()).toList())
        .where((r) => r.any((cell) => cell.isNotEmpty))
        .toList();

    if (nonEmpty.isEmpty) {
      return const ParsedTabularSheet(
        headers: [],
        rows: [],
        guessedMapping: TabularColumnMapping(dateColumn: 0, descriptionColumn: 1),
      );
    }

    // Find likely header row (first row containing >= 2 non-empty cells and header words)
    int headerIdx = 0;
    for (int i = 0; i < nonEmpty.length && i < 12; i++) {
      final joined = nonEmpty[i].join(' ').toLowerCase();
      if (joined.contains('date') ||
          joined.contains('narration') ||
          joined.contains('particular') ||
          joined.contains('description') ||
          joined.contains('amount') ||
          joined.contains('debit') ||
          joined.contains('withdrawal')) {
        headerIdx = i;
        break;
      }
    }

    final headers = nonEmpty[headerIdx];
    final dataRows = nonEmpty.sublist(headerIdx + 1);
    return ParsedTabularSheet(
      headers: headers,
      rows: dataRows,
      guessedMapping: guessColumns(headers),
    );
  }

  static TabularColumnMapping guessColumns(List<String> headers) {
    int? findCol(List<String> keywords) {
      for (int i = 0; i < headers.length; i++) {
        final h = headers[i].toLowerCase();
        if (keywords.any(h.contains)) return i;
      }
      return null;
    }

    final dateCol = findCol(['txn date', 'value date', 'date', 'time']) ?? 0;
    final descCol =
        findCol([
          'narration',
          'particular',
          'description',
          'remark',
          'merchant',
          'details',
        ]) ??
        (headers.length > 1 ? 1 : 0);
    final debitCol = findCol(['debit', 'withdrawal', 'dr', 'paid out']);
    final creditCol = findCol(['credit', 'deposit', 'cr', 'received']);
    final amountCol =
        (debitCol == null && creditCol == null)
            ? (findCol(['amount', 'amt', 'value', 'inr']) ??
                (headers.length > 2 ? 2 : 0))
            : null;
    final balanceCol = findCol(['closing bal', 'balance', 'bal']);

    return TabularColumnMapping(
      dateColumn: dateCol,
      descriptionColumn: descCol,
      amountColumn: amountCol,
      debitColumn: debitCol,
      creditColumn: creditCol,
      balanceColumn: balanceCol,
    );
  }

  /// Extracts candidate transactions from a tabular CSV/XLSX sheet without
  /// modifying the database.
  static List<Transaction> mapTabularRowsToTransactions({
    required List<List<String>> rows,
    required TabularColumnMapping mapping,
    required String bankName,
  }) {
    final result = <Transaction>[];
    for (final row in rows) {
      String cell(int? idx) =>
          (idx != null && idx >= 0 && idx < row.length) ? row[idx].trim() : '';

      final dateRaw = cell(mapping.dateColumn);
      final parsedDate = parseFlexibleDate(dateRaw);
      if (parsedDate == null) continue;

      final descRaw = cell(mapping.descriptionColumn);
      final description = descRaw.isEmpty ? 'Imported Entry' : descRaw;

      double amount = 0.0;
      TransactionType type = TransactionType.expense;

      if (mapping.debitColumn != null || mapping.creditColumn != null) {
        final debitAmt = parseAmount(cell(mapping.debitColumn)) ?? 0.0;
        final creditAmt = parseAmount(cell(mapping.creditColumn)) ?? 0.0;
        if (creditAmt > 0 && debitAmt <= 0) {
          amount = creditAmt;
          type = TransactionType.income;
        } else if (debitAmt > 0) {
          amount = debitAmt;
          type = TransactionType.expense;
        }
      } else if (mapping.amountColumn != null) {
        final rawAmtStr = cell(mapping.amountColumn);
        final parsedAmt = parseAmount(rawAmtStr);
        if (parsedAmt != null) {
          amount = parsedAmt.abs();
          final lower = rawAmtStr.toLowerCase();
          if (parsedAmt < 0 ||
              lower.contains('dr') ||
              lower.contains('debit')) {
            type = TransactionType.expense;
          } else if (lower.contains('cr') ||
              lower.contains('credit') ||
              rawAmtStr.startsWith('+')) {
            type = TransactionType.income;
          } else {
            type = description.toLowerCase().contains('salary') ||
                    description.toLowerCase().contains('refund') ||
                    description.toLowerCase().contains('cr/')
                ? TransactionType.income
                : TransactionType.expense;
          }
        }
      }

      if (amount <= 0) continue;

      final bal = parseAmount(cell(mapping.balanceColumn));
      final merchant = _cleanMerchantFromDescription(description);
      final category = Categories.resolve(
        current: Categories.uncategorized,
        merchant: merchant,
        type: type,
      );

      final hashData =
          '$bankName|${parsedDate.toIso8601String().substring(0, 10)}|${amount.toStringAsFixed(2)}|$description|${bal?.toStringAsFixed(2) ?? ''}';
      final hash = sha256
          .convert(utf8.encode(hashData))
          .toString()
          .substring(0, 16);

      result.add(
        Transaction(
          amount: amount,
          merchantName: merchant,
          category: category,
          type: type,
          date: parsedDate,
          balance: bal,
          description: description,
          bankName: bankName,
          transactionHash: hash,
        ),
      );
    }
    return result;
  }

  /// Extracts transactions from a PDF statement (supports GPay/PhonePe/Paytm
  /// text lines in addition to bank PDF rows).
  Future<List<Transaction>> parsePdfFile({
    required String filePath,
    required String bankName,
    String? password,
  }) async {
    final bytes = await File(filePath).readAsBytes();
    final pdfParser = PdfStatementParser();
    final text = pdfParser.extractTextFromPdfBytes(bytes, password: password);
    if (text.trim().isEmpty) return const [];

    final direct = pdfParser.extractTransactionsFromText(text, bankName);
    if (direct.isNotEmpty) return direct;

    // Fallback UPI wallet statement lines (e.g. GPay / PhonePe / Paytm PDF lines):
    // "08 Dec 2026 Paid to Swiggy ₹349.00" or "Dec 08, 2026 Received from Rahul ₹500"
    return extractUpiWalletPdfLines(text, bankName);
  }

  static List<Transaction> extractUpiWalletPdfLines(
    String rawText,
    String bankName,
  ) {
    final lines = rawText.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty);
    final txns = <Transaction>[];
    final pattern = RegExp(
      r'^(\d{1,2}\s+[A-Za-z]{3,9}\s+\d{2,4}|\d{1,2}[-/]\d{1,2}[-/]\d{2,4})\s+(.+?)\s+(?:₹|Rs\.?|INR)?\s*([\d,]+(?:\.\d{1,2})?)\s*$',
      caseSensitive: false,
    );

    for (final line in lines) {
      final m = pattern.firstMatch(line);
      if (m == null) continue;
      final date = parseFlexibleDate(m.group(1)!);
      if (date == null) continue;
      final desc = m.group(2)!.trim();
      final amt = parseAmount(m.group(3)!);
      if (amt == null || amt <= 0) continue;

      final lower = desc.toLowerCase();
      final isIncome = lower.contains('received') ||
          lower.contains('credit') ||
          lower.contains('refund') ||
          lower.contains('cashback');
      final type = isIncome ? TransactionType.income : TransactionType.expense;
      final merchant = _cleanMerchantFromDescription(desc);
      final category = Categories.resolve(
        current: Categories.uncategorized,
        merchant: merchant,
        type: type,
      );
      final hashData =
          '$bankName|${date.toIso8601String().substring(0, 10)}|${amt.toStringAsFixed(2)}|$desc';
      final hash = sha256
          .convert(utf8.encode(hashData))
          .toString()
          .substring(0, 16);

      txns.add(
        Transaction(
          amount: amt,
          merchantName: merchant,
          category: category,
          type: type,
          date: date,
          description: desc,
          bankName: bankName,
          transactionHash: hash,
        ),
      );
    }
    return txns;
  }

  /// Dry-run preview checking duplicates & closing balance variance without
  /// touching the database.
  Future<StatementPreviewResult> previewTransactions(
    List<Transaction> parsed, {
    String? accountNumber,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final candidates = <StatementCandidate>[];
    int dupes = 0;

    for (final t in parsed) {
      bool isDupe = false;
      if (t.transactionHash != null) {
        final byHash = await db.query(
          'transactions',
          columns: ['id'],
          where: 'transaction_hash = ? AND is_deleted = 0',
          whereArgs: [t.transactionHash],
          limit: 1,
        );
        if (byHash.isNotEmpty) isDupe = true;
      }
      if (!isDupe) {
        final dayStart = DateTime(t.date.year, t.date.month, t.date.day)
            .toIso8601String();
        final dayEnd = DateTime(
          t.date.year,
          t.date.month,
          t.date.day,
          23,
          59,
          59,
          999,
        ).toIso8601String();
        final sameDay = await db.query(
          'transactions',
          columns: ['id'],
          where:
              'amount = ? AND type = ? AND date BETWEEN ? AND ? AND is_deleted = 0',
          whereArgs: [t.amount, t.type.name, dayStart, dayEnd],
          limit: 1,
        );
        if (sameDay.isNotEmpty) isDupe = true;
      }

      if (isDupe) dupes++;
      candidates.add(
        StatementCandidate(
          transaction: t,
          isDuplicate: isDupe,
          selected: !isDupe,
        ),
      );
    }

    final closingBal = parsed.map((t) => t.balance).whereType<double>().lastOrNull;
    double? variance;
    if (closingBal != null && accountNumber != null && accountNumber.isNotEmpty) {
      final accs = await db.query(
        'accounts',
        where: 'account_number = ?',
        whereArgs: [accountNumber],
        limit: 1,
      );
      final stored =
          (accs.firstOrNull?['current_balance'] as num?)?.toDouble();
      if (stored != null) {
        variance = closingBal - stored;
      }
    }

    return StatementPreviewResult(
      candidates: candidates,
      duplicateCount: dupes,
      closingBalanceInStatement: closingBal,
      closingBalanceVariance: variance,
    );
  }

  /// Commits selected non-duplicate transactions through [RuleService].
  Future<int> commitImport(List<StatementCandidate> candidates) async {
    final db = await DatabaseHelper.instance.database;
    int imported = 0;

    for (final c in candidates) {
      if (c.isDuplicate || !c.selected) continue;
      final eval = await RuleService().evaluateTransaction(
        c.transaction,
        allowBlock: true,
        resolveCategory: true,
      );
      if (eval.isBlocked) continue;
      final id = await db.insert(
        'transactions',
        eval.transaction.toMap(),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      if (id > 0) {
        await RuleService().persistPostSaveEffects(id, eval, executor: db);
        imported++;
      }
    }
    return imported;
  }

  static double? parseAmount(String raw) {
    final cleaned = raw
        .trim()
        .replaceAll(RegExp(r'(?:INR|Rs\.?|₹|DR|CR|\s)', caseSensitive: false), '')
        .replaceAll(',', '');
    if (cleaned.isEmpty) return null;
    if (cleaned.startsWith('(') && cleaned.endsWith(')')) {
      final inner = double.tryParse(cleaned.substring(1, cleaned.length - 1));
      return inner != null ? -inner : null;
    }
    return double.tryParse(cleaned);
  }

  static DateTime? parseFlexibleDate(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;
    final iso = DateTime.tryParse(s);
    if (iso != null) return DateTime(iso.year, iso.month, iso.day);

    final parts = s
        .replaceAll(RegExp(r'[,/\-]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .split(' ');
    if (parts.length < 3) return null;

    const months = {
      'jan': 1,
      'feb': 2,
      'mar': 3,
      'apr': 4,
      'may': 5,
      'jun': 6,
      'jul': 7,
      'aug': 8,
      'sep': 9,
      'oct': 10,
      'nov': 11,
      'dec': 12,
    };

    int? day = int.tryParse(parts[0]);
    int? month = int.tryParse(parts[1]);
    if (month == null && parts[1].length >= 3) {
      month = months[parts[1].substring(0, 3).toLowerCase()];
    }
    int? year = int.tryParse(parts[2]);

    // Handle "Dec 08 2026"
    if (day == null && parts[0].length >= 3) {
      final m0 = months[parts[0].substring(0, 3).toLowerCase()];
      final d1 = int.tryParse(parts[1]);
      if (m0 != null && d1 != null) {
        month = m0;
        day = d1;
      }
    }

    if (day == null || month == null || year == null) return null;
    if (year < 100) year += 2000;
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    return DateTime(year, month, day);
  }

  static String _cleanMerchantFromDescription(String desc) {
    final upiMatch = RegExp(r'UPI/(?:DR|CR)/[^/]+/([^/]+)', caseSensitive: false)
        .firstMatch(desc);
    if (upiMatch != null) return upiMatch.group(1)!.trim();
    final paidMatch = RegExp(
      r'^(?:paid\s+to|received\s+from|sent\s+to)\s+(.+)$',
      caseSensitive: false,
    ).firstMatch(desc);
    if (paidMatch != null) return paidMatch.group(1)!.trim();
    return desc.length > 36 ? desc.substring(0, 36).trim() : desc.trim();
  }
}
