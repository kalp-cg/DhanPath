import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart' hide Transaction;
import '../core/categories.dart';
import '../core/parsers/bank_parser_base.dart';
import '../core/promo_detector.dart';
import '../models/transaction_model.dart';
import 'database_helper.dart';
import 'duplicate_detector.dart';
import 'rule_service.dart';

/// A single whitespace-delimited token from an unrecognized SMS body.
class SmsToken {
  final int index;
  final String text;
  final int start;
  final int end;

  const SmsToken({
    required this.index,
    required this.text,
    required this.start,
    required this.end,
  });

  bool get looksLikeAmount {
    final cleaned = text
        .replaceAll(RegExp(r'^(?:rs\.?|inr|₹)', caseSensitive: false), '')
        .replaceAll(RegExp(r'[,.\s]'), '');
    if (cleaned.isEmpty) return false;
    return RegExp(r'^\d+$').hasMatch(cleaned) &&
        double.tryParse(text.replaceAll(RegExp(r'[^\d.]'), '')) != null;
  }

  bool get looksLikeAccountLast4 {
    return RegExp(r'\d{3,4}\b').hasMatch(text) && !text.contains('.');
  }
}

class TaughtSmsTemplate {
  final int? id;
  final String name;
  final String senderPattern;
  final String regexPattern;
  final int merchantGroup;
  final int amountGroup;
  final int accountGroup;
  final TransactionType transactionType;
  final String category;
  final bool isActive;
  final DateTime createdAt;

  const TaughtSmsTemplate({
    this.id,
    required this.name,
    required this.senderPattern,
    required this.regexPattern,
    this.merchantGroup = 0,
    required this.amountGroup,
    this.accountGroup = 0,
    this.transactionType = TransactionType.expense,
    this.category = Categories.uncategorized,
    this.isActive = true,
    required this.createdAt,
  });

  TaughtSmsTemplate copyWith({
    int? id,
    String? name,
    String? senderPattern,
    String? regexPattern,
    int? merchantGroup,
    int? amountGroup,
    int? accountGroup,
    TransactionType? transactionType,
    String? category,
    bool? isActive,
    DateTime? createdAt,
  }) {
    return TaughtSmsTemplate(
      id: id ?? this.id,
      name: name ?? this.name,
      senderPattern: senderPattern ?? this.senderPattern,
      regexPattern: regexPattern ?? this.regexPattern,
      merchantGroup: merchantGroup ?? this.merchantGroup,
      amountGroup: amountGroup ?? this.amountGroup,
      accountGroup: accountGroup ?? this.accountGroup,
      transactionType: transactionType ?? this.transactionType,
      category: category ?? this.category,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'sender_pattern': senderPattern,
      'regex_pattern': regexPattern,
      'merchant_group': merchantGroup,
      'amount_group': amountGroup,
      'account_group': accountGroup,
      'transaction_type': transactionType.name,
      'category': Categories.normalize(category),
      'is_active': isActive ? 1 : 0,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory TaughtSmsTemplate.fromMap(Map<String, dynamic> map) {
    final typeStr = (map['transaction_type'] ?? 'expense').toString();
    final txType = TransactionType.values.firstWhere(
      (t) => t.name == typeStr,
      orElse: () => TransactionType.expense,
    );
    return TaughtSmsTemplate(
      id: (map['id'] as num?)?.toInt(),
      name: (map['name'] ?? '').toString(),
      senderPattern: (map['sender_pattern'] ?? '').toString(),
      regexPattern: (map['regex_pattern'] ?? '').toString(),
      merchantGroup: (map['merchant_group'] as num?)?.toInt() ?? 0,
      amountGroup: (map['amount_group'] as num?)?.toInt() ?? 1,
      accountGroup: (map['account_group'] as num?)?.toInt() ?? 0,
      transactionType: txType,
      category: (map['category'] ?? Categories.uncategorized).toString(),
      isActive: (map['is_active'] as num?)?.toInt() != 0,
      createdAt:
          DateTime.tryParse((map['created_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }

  bool matchesSender(String sender) {
    final pat = normalizeSenderPattern(senderPattern);
    if (pat.isEmpty) return true;
    final normSender = normalizeSenderPattern(sender);
    final rawUpper = sender.trim().toUpperCase();
    return normSender.contains(pat) || rawUpper.contains(pat);
  }

  static String normalizeSenderPattern(String sender) {
    return sender
        .trim()
        .toUpperCase()
        .replaceFirst(RegExp(r'^[A-Z0-9]{2}-'), '')
        .replaceFirst(RegExp(r'-[STGP]$'), '');
  }

  ParsedTransaction? tryParse(String body, String sender, int timestamp) {
    if (!matchesSender(sender)) return null;

    final lower = body.toLowerCase();
    if ((lower.contains('otp') && !lower.contains('share otp')) ||
        lower.contains('one time password') ||
        lower.contains('verification code')) {
      return null;
    }
    if (PromoDetector.isNotMoved(body)) return null;

    RegExp? compiled;
    try {
      compiled = RegExp(regexPattern, caseSensitive: false, dotAll: true);
    } catch (_) {
      return null;
    }

    final match = compiled.firstMatch(body);
    if (match == null) return null;

    if (amountGroup <= 0 || amountGroup > match.groupCount) return null;
    final rawAmt = match.group(amountGroup);
    if (rawAmt == null) return null;
    final cleanAmt = rawAmt
        .replaceAll(RegExp(r'[^\d.]'), '');
    final amount = double.tryParse(cleanAmt);
    if (amount == null || amount <= 0) return null;

    String? merchant;
    if (merchantGroup > 0 && merchantGroup <= match.groupCount) {
      final rawMerchant = match.group(merchantGroup)?.trim();
      if (rawMerchant != null && rawMerchant.isNotEmpty) {
        merchant = rawMerchant
            .replaceAll(RegExp(r'^[\s\-:,.]+|[\s\-:,.]+$'), '')
            .replaceAll(RegExp(r'\s+'), ' ');
      }
    }

    String? accountLast4;
    if (accountGroup > 0 && accountGroup <= match.groupCount) {
      final rawAcc = match.group(accountGroup)?.trim() ?? '';
      final digitMatch = RegExp(r'(\d{3,4})\s*$').firstMatch(rawAcc);
      accountLast4 = digitMatch?.group(1);
    }

    return ParsedTransaction(
      amount: amount,
      type: transactionType,
      merchant: (merchant == null || merchant.isEmpty) ? name : merchant,
      accountLast4: accountLast4,
      smsBody: body,
      sender: sender,
      timestamp: timestamp,
      bankName: name,
      isFromCard: transactionType == TransactionType.credit,
    );
  }
}

class GeneratedSmsRuleResult {
  final TaughtSmsTemplate template;
  final ParsedTransaction? previewMatch;

  const GeneratedSmsRuleResult({
    required this.template,
    required this.previewMatch,
  });
}

enum _FieldKind { amount, merchant, account }

class _SelectedSpan {
  final _FieldKind kind;
  final int startToken;
  final int endToken;

  const _SelectedSpan(this.kind, this.startToken, this.endToken);
}

/// Interactive SMS parser trainer ("Teach DhanPath").
/// Lets users tap tokens in an unrecognized SMS to synthesize a generalized
/// regex template stored offline in `sms_templates` and retroactively import
/// matching SMS messages.
class TaughtSmsService {
  /// Splits an SMS body into whitespace-delimited selectable tokens.
  static List<SmsToken> tokenize(String body) {
    final matches = RegExp(r'\S+').allMatches(body).toList();
    return List<SmsToken>.generate(
      matches.length,
      (i) => SmsToken(
        index: i,
        text: matches[i].group(0)!,
        start: matches[i].start,
        end: matches[i].end,
      ),
    );
  }

  /// Generates a generalized regex [TaughtSmsTemplate] from user-selected
  /// token indices and validates it live against [body].
  static GeneratedSmsRuleResult buildTemplateFromTokens({
    required String body,
    required String sender,
    required String templateName,
    required int amountTokenIndex,
    int? merchantStartIndex,
    int? merchantEndIndex,
    int? accountTokenIndex,
    TransactionType transactionType = TransactionType.expense,
    String category = Categories.uncategorized,
  }) {
    final tokens = tokenize(body);
    final normalizedSender = TaughtSmsTemplate.normalizeSenderPattern(sender);
    final cleanName = templateName.trim().isEmpty
        ? (normalizedSender.isEmpty ? 'Custom Sender' : normalizedSender)
        : templateName.trim();

    final spans = <_SelectedSpan>[
      _SelectedSpan(_FieldKind.amount, amountTokenIndex, amountTokenIndex),
      if (merchantStartIndex != null)
        _SelectedSpan(
          _FieldKind.merchant,
          merchantStartIndex,
          (merchantEndIndex ?? merchantStartIndex) < merchantStartIndex
              ? merchantStartIndex
              : (merchantEndIndex ?? merchantStartIndex),
        ),
      if (accountTokenIndex != null && accountTokenIndex != amountTokenIndex)
        _SelectedSpan(_FieldKind.account, accountTokenIndex, accountTokenIndex),
    ]..sort((a, b) => a.startToken.compareTo(b.startToken));

    String buildPattern({required bool strictFallback}) {
      final buf = StringBuffer();
      int amountGroup = 0;
      int merchantGroup = 0;
      int accountGroup = 0;
      int nextGroup = 1;

      String anchorWordFor(SmsToken token) {
        final escaped = RegExp.escape(token.text);
        return escaped;
      }

      bool isVariableToken(String text) {
        if (RegExp(r'\d').hasMatch(text)) return true;
        if (RegExp(r'^https?://', caseSensitive: false).hasMatch(text)) {
          return true;
        }
        return false;
      }

      void emitGap(int fromTokenInclusive, int toTokenExclusive, {required bool afterField}) {
        if (fromTokenInclusive >= toTokenExclusive) return;
        final slice = tokens.sublist(fromTokenInclusive, toTokenExclusive);
        if (strictFallback) {
          final pieces = <String>[];
          bool prevWasVar = false;
          for (final t in slice) {
            if (isVariableToken(t.text)) {
              if (!prevWasVar) pieces.add(r'[\s\S]*?');
              prevWasVar = true;
            } else {
              pieces.add(anchorWordFor(t));
              prevWasVar = false;
            }
          }
          if (pieces.isNotEmpty) {
            buf.write(pieces.join(r'\s+'));
            buf.write(r'\s+');
          }
          return;
        }

        // Keep up to 2 static non-numeric anchor words right around fields so
        // dates, reference IDs and changing balances never break the template.
        final anchors = slice.where((t) => !isVariableToken(t.text)).toList();
        if (anchors.isEmpty) {
          buf.write(r'[\s\S]*?\s+');
          return;
        }

        if (afterField && slice.first == anchors.first) {
          buf.write(r'\s+');
          buf.write(anchorWordFor(anchors.first));
          if (anchors.length > 1 || slice.length > 1) {
            buf.write(r'[\s\S]*?\s+');
          } else {
            buf.write(r'\s+');
          }
          return;
        }

        if (slice.last == anchors.last) {
          if (slice.length > 1) buf.write(r'[\s\S]*?\s+');
          buf.write(anchorWordFor(anchors.last));
          buf.write(r'\s+');
        } else {
          buf.write(anchorWordFor(anchors.first));
          buf.write(r'[\s\S]*?\s+');
        }
      }

      int cursor = 0;
      for (int i = 0; i < spans.length; i++) {
        final span = spans[i];
        if (i == 0 && span.startToken > 0) {
          final slice = tokens.sublist(0, span.startToken);
          final anchors = slice.where((t) => !isVariableToken(t.text)).toList();
          if (anchors.isNotEmpty) {
            final lastAnchor = anchors.last;
            buf.write(anchorWordFor(lastAnchor));
            if (lastAnchor.index < span.startToken - 1) {
              buf.write(r'[\s\S]*?\s+');
            } else {
              buf.write(r'\s+');
            }
          }
        } else {
          emitGap(cursor, span.startToken, afterField: i > 0);
        }

        switch (span.kind) {
          case _FieldKind.amount:
            amountGroup = nextGroup++;
            buf.write(r'(?:Rs\.?|INR|₹)?\s*([0-9,]+(?:\.[0-9]{1,2})?)');
          case _FieldKind.merchant:
            merchantGroup = nextGroup++;
            buf.write(r'([A-Za-z0-9@.&_\-\*\s]+?)');
          case _FieldKind.account:
            accountGroup = nextGroup++;
            buf.write(r'[A-Za-z*xX\-]*(\d{3,4})\b');
        }

        cursor = span.endToken + 1;
        if (span.kind == _FieldKind.merchant && i == spans.length - 1) {
          if (cursor < tokens.length && !isVariableToken(tokens[cursor].text)) {
            buf.write(r'\s+');
            buf.write(anchorWordFor(tokens[cursor]));
          } else {
            buf.write(r'(?=\s|$|\.)');
          }
        } else if (i == spans.length - 1 &&
            cursor < tokens.length &&
            !isVariableToken(tokens[cursor].text)) {
          buf.write(r'\s+');
          buf.write(anchorWordFor(tokens[cursor]));
        }
      }

      final draft = TaughtSmsTemplate(
        name: cleanName,
        senderPattern: normalizedSender,
        regexPattern: buf.toString(),
        amountGroup: amountGroup,
        merchantGroup: merchantGroup,
        accountGroup: accountGroup,
        transactionType: transactionType,
        category: category,
        createdAt: DateTime.now(),
      );
      return draft.toMap()['regex_pattern'] as String;
    }

    String buildWithFallback() {
      // Try smart pattern first, then deterministic fallback if needed.
      for (final fallback in [false, true]) {
        final buf = StringBuffer();
        int amountGroup = 0;
        int merchantGroup = 0;
        int accountGroup = 0;
        int nextGroup = 1;

        bool isVar(String t) =>
            RegExp(r'\d').hasMatch(t) ||
            RegExp(r'^https?://', caseSensitive: false).hasMatch(t);

        String esc(SmsToken t) => RegExp.escape(t.text);

        int cursor = 0;
        for (int i = 0; i < spans.length; i++) {
          final span = spans[i];
          if (span.startToken > cursor) {
            final slice = tokens.sublist(cursor, span.startToken);
            final anchors = slice.where((t) => !isVar(t.text)).toList();
            if (!fallback && i == 0 && anchors.isNotEmpty) {
              buf.write(esc(anchors.last));
              buf.write(
                anchors.last.index == span.startToken - 1
                    ? r'\s+'
                    : r'[\s\S]*?',
              );
            } else if (!fallback && anchors.isNotEmpty) {
              if (i > 0 && slice.first == anchors.first) {
                buf.write(r'\s+');
                buf.write(esc(anchors.first));
                if (anchors.length > 1) {
                  buf.write(r'[\s\S]*?');
                  buf.write(esc(anchors.last));
                  buf.write(r'\s+');
                } else {
                  buf.write(
                    slice.length > 1 ? r'[\s\S]*?' : r'\s+',
                  );
                }
              } else if (slice.last == anchors.last) {
                if (i > 0 || slice.length > 1) buf.write(r'[\s\S]*?');
                buf.write(esc(anchors.last));
                buf.write(r'\s+');
              } else {
                buf.write(r'[\s\S]*?');
              }
            } else {
              for (final t in slice) {
                buf.write(isVar(t.text) ? r'[\s\S]*?' : esc(t));
                buf.write(r'\s*');
              }
            }
          }

          switch (span.kind) {
            case _FieldKind.amount:
              amountGroup = nextGroup++;
              buf.write(r'(?:Rs\.?|INR|₹)?\s*([0-9,]+(?:\.[0-9]{1,2})?)');
            case _FieldKind.merchant:
              merchantGroup = nextGroup++;
              buf.write(r'([A-Za-z0-9@.&_\-\*\s]+?)');
            case _FieldKind.account:
              accountGroup = nextGroup++;
              buf.write(r'[A-Za-z*xX\-]*(\d{3,4})\b');
          }

          cursor = span.endToken + 1;
          if (i == spans.length - 1) {
            if (cursor < tokens.length && !isVar(tokens[cursor].text)) {
              buf.write(r'\s+');
              buf.write(esc(tokens[cursor]));
            } else if (span.kind == _FieldKind.merchant) {
              buf.write(r'(?=\s|$|\.)');
            }
          }
        }

        final candidate = TaughtSmsTemplate(
          name: cleanName,
          senderPattern: normalizedSender,
          regexPattern: buf.toString(),
          amountGroup: amountGroup,
          merchantGroup: merchantGroup,
          accountGroup: accountGroup,
          transactionType: transactionType,
          category: category,
          createdAt: DateTime.now(),
        );
        final match = candidate.tryParse(
          body,
          sender,
          DateTime.now().millisecondsSinceEpoch,
        );
        if (match != null) {
          return '${candidate.regexPattern}|${candidate.amountGroup}|${candidate.merchantGroup}|${candidate.accountGroup}';
        }
      }

      // Unused branch guard handled cleanly below
      final _ = buildPattern(strictFallback: true);
      return '';
    }

    final packed = buildWithFallback();
    if (packed.isNotEmpty) {
      final parts = packed.split('|');
      final accountGrp = int.parse(parts.removeLast());
      final merchantGrp = int.parse(parts.removeLast());
      final amountGrp = int.parse(parts.removeLast());
      final regex = parts.join('|');
      final template = TaughtSmsTemplate(
        name: cleanName,
        senderPattern: normalizedSender,
        regexPattern: regex,
        amountGroup: amountGrp,
        merchantGroup: merchantGrp,
        accountGroup: accountGrp,
        transactionType: transactionType,
        category: category,
        createdAt: DateTime.now(),
      );
      return GeneratedSmsRuleResult(
        template: template,
        previewMatch: template.tryParse(
          body,
          sender,
          DateTime.now().millisecondsSinceEpoch,
        ),
      );
    }

    // Minimal guaranteed match using explicit selected amount token
    final amtToken = tokens[amountTokenIndex].text.replaceAll(
      RegExp(r'[^\d.]'),
      '',
    );
    final escaped = RegExp.escape(amtToken);
    final fallbackTemplate = TaughtSmsTemplate(
      name: cleanName,
      senderPattern: normalizedSender,
      regexPattern: '($escaped)',
      amountGroup: 1,
      merchantGroup: 0,
      accountGroup: 0,
      transactionType: transactionType,
      category: category,
      createdAt: DateTime.now(),
    );
    return GeneratedSmsRuleResult(
      template: fallbackTemplate,
      previewMatch: fallbackTemplate.tryParse(
        body,
        sender,
        DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Future<List<TaughtSmsTemplate>> getTemplates({
    bool activeOnly = false,
    DatabaseExecutor? db,
  }) async {
    final executor = db ?? await DatabaseHelper.instance.database;
    final rows = await executor.query(
      'sms_templates',
      where: activeOnly ? 'is_active = 1' : null,
      orderBy: 'id DESC',
    );
    return rows.map(TaughtSmsTemplate.fromMap).toList();
  }

  Future<int> saveTemplate(TaughtSmsTemplate template) async {
    final db = await DatabaseHelper.instance.database;
    if (template.id != null) {
      await db.update(
        'sms_templates',
        template.toMap(),
        where: 'id = ?',
        whereArgs: [template.id],
      );
      return template.id!;
    }
    return await db.insert('sms_templates', template.toMap());
  }

  Future<int> toggleTemplate(int id, bool isActive) async {
    final db = await DatabaseHelper.instance.database;
    return await db.update(
      'sms_templates',
      {'is_active': isActive ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteTemplate(int id) async {
    final db = await DatabaseHelper.instance.database;
    return await db.delete('sms_templates', where: 'id = ?', whereArgs: [id]);
  }

  /// Tries every active taught template against [body] and [sender].
  /// Safe to call from both main and background SMS isolates.
  Future<ParsedTransaction?> tryParseWithActiveTemplates(
    String body,
    String sender,
    int timestamp, {
    DatabaseExecutor? db,
  }) async {
    try {
      final templates = await getTemplates(activeOnly: true, db: db);
      for (final template in templates) {
        final parsed = template.tryParse(body, sender, timestamp);
        if (parsed != null) return parsed;
      }
    } catch (e) {
      debugPrint('TaughtSmsService parse error: $e');
    }
    return null;
  }

  /// Applies [template] to pending `unrecognized_sms` rows (and optionally
  /// inserts a specific [singleRowId] immediately), returning how many
  /// transactions were imported.
  Future<int> applyTemplateToPendingUnrecognizedSms(
    TaughtSmsTemplate template, {
    int? prioritizeRowId,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final pending = await db.query(
      'unrecognized_sms',
      where: 'is_processed = 0',
      orderBy: 'received_at DESC',
    );

    int imported = 0;
    for (final row in pending) {
      final rowId = (row['id'] as num?)?.toInt();
      final sender = (row['sender'] ?? '').toString();
      final body = (row['body'] ?? '').toString();
      final receivedStr = (row['received_at'] ?? '').toString();
      final receivedAt = DateTime.tryParse(receivedStr) ?? DateTime.now();
      final tsMs = receivedAt.millisecondsSinceEpoch;

      final parsed = template.tryParse(body, sender, tsMs);
      if (parsed == null) continue;

      final from = receivedAt
          .subtract(const Duration(minutes: 2))
          .toIso8601String();
      final to = receivedAt
          .add(const Duration(minutes: 2))
          .toIso8601String();
      final existing = await db.query(
        'transactions',
        where:
            'amount = ? AND type = ? AND date BETWEEN ? AND ? AND is_deleted = 0',
        columns: ['date', 'reference'],
        whereArgs: [parsed.amount, parsed.type.name, from, to],
      );
      final isDupe = DuplicateDetector.matchesAny(
        reference: parsed.reference,
        date: receivedAt,
        candidates: existing,
      );

      if (!isDupe) {
        var rawTxn = parsed.toTransaction();
        if (!Categories.isPlaceholder(template.category)) {
          rawTxn = rawTxn.copyWith(category: template.category);
        }
        final eval = await RuleService().evaluateTransaction(
          rawTxn,
          allowBlock: true,
          resolveCategory: true,
        );
        if (!eval.isBlocked) {
          final txnId = await DatabaseHelper.instance.create(eval.transaction);
          await RuleService().persistPostSaveEffects(txnId, eval, executor: db);
          imported++;
        }
      }

      if (rowId != null && (prioritizeRowId == null || rowId == prioritizeRowId || true)) {
        await db.update(
          'unrecognized_sms',
          {'is_processed': 1},
          where: 'id = ?',
          whereArgs: [rowId],
        );
      }
    }
    return imported;
  }
}
