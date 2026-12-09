import 'dart:convert';
import 'package:crypto/crypto.dart';
import '../core/categories.dart';

enum TransactionType {
  income,
  expense,
  credit,
  transfer,
  investment,
  // Persisted by name in the DB; renaming would orphan existing rows.
  // ignore: constant_identifier_names
  balance_update,
}

class Transaction {
  final int? id;
  final double amount;
  final String merchantName;
  final String category;
  final TransactionType type;
  final DateTime date;
  final String? description;
  final String? smsBody;
  final String? bankName;
  final String? accountNumber;
  final bool isRecurring;
  final bool isDeleted;
  final String? reference;
  final double? balance;
  final double? creditLimit;
  final bool isFromCard;
  final String currency;
  final String? fromAccount;
  final String? toAccount;
  final String? transactionHash;
  final String? receiptPath;
  final int? transferPairId;
  final String? transferFromBank;
  final String? transferToBank;
  final String? reimbursementStatus;
  final int? groupId;
  final bool excludedFromAnalytics;

  Transaction({
    this.id,
    required this.amount,
    required this.merchantName,
    required this.category,
    required this.type,
    required this.date,
    this.description,
    this.smsBody,
    this.bankName,
    this.accountNumber,
    this.isRecurring = false,
    this.isDeleted = false,
    this.reference,
    this.balance,
    this.creditLimit,
    this.isFromCard = false,
    this.currency = "INR",
    this.fromAccount,
    this.toAccount,
    this.transactionHash,
    this.receiptPath,
    this.transferPairId,
    this.transferFromBank,
    this.transferToBank,
    this.reimbursementStatus,
    this.groupId,
    this.excludedFromAnalytics = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'amount': amount,
      'merchant_name': merchantName,
      // Every write uses the canonical vocabulary so budgets always match.
      'category': Categories.normalize(category),
      'type': type.name, // Store enum as string
      'date': date.toIso8601String(),
      'description': description,
      'sms_body': smsBody,
      'bank_name': bankName,
      'account_number': accountNumber,
      'is_recurring': isRecurring ? 1 : 0,
      'is_deleted': isDeleted ? 1 : 0,
      'reference': reference,
      'balance': balance,
      'credit_limit': creditLimit,
      'is_from_card': isFromCard ? 1 : 0,
      'currency': currency,
      'from_account': fromAccount,
      'to_account': toAccount,
      'transaction_hash': transactionHash,
      'receipt_path': receiptPath,
      'transfer_pair_id': transferPairId,
      'transfer_from_bank': transferFromBank,
      'transfer_to_bank': transferToBank,
      'reimbursement_status': reimbursementStatus,
      'group_id': groupId,
      'excluded_from_analytics': excludedFromAnalytics ? 1 : 0,
    };
  }

  factory Transaction.fromMap(Map<String, dynamic> map) {
    return Transaction(
      id: map['id'],
      amount: map['amount'],
      merchantName: map['merchant_name'],
      category: map['category'],
      type: TransactionType.values.firstWhere(
        (e) => e.name == map['type'],
        orElse: () => TransactionType.expense,
      ),
      date: DateTime.parse(map['date']),
      description: map['description'],
      smsBody: map['sms_body'],
      bankName: map['bank_name'],
      accountNumber: map['account_number'],
      isRecurring: map['is_recurring'] == 1,
      isDeleted: map['is_deleted'] == 1,
      reference: map['reference'],
      balance: map['balance']?.toDouble(),
      creditLimit: map['credit_limit']?.toDouble(),
      isFromCard: map['is_from_card'] == 1,
      currency: map['currency'] ?? "INR",
      fromAccount: map['from_account'],
      toAccount: map['to_account'],
      transactionHash: map['transaction_hash'],
      receiptPath: map['receipt_path'] as String?,
      transferPairId: (map['transfer_pair_id'] as num?)?.toInt(),
      transferFromBank: map['transfer_from_bank'] as String?,
      transferToBank: map['transfer_to_bank'] as String?,
      reimbursementStatus: map['reimbursement_status'] as String?,
      groupId: (map['group_id'] as num?)?.toInt(),
      excludedFromAnalytics:
          (map['excluded_from_analytics'] as num?)?.toInt() == 1,
    );
  }

  // Generate transaction hash for deduplication (matching Kotlin implementation)
  String generateTransactionId() {
    final normalizedAmount = amount.toStringAsFixed(2);
    final smsBodyForHash = smsBody ?? '';
    final data = "$bankName|$normalizedAmount|$smsBodyForHash";
    final bytes = utf8.encode(data);
    final digest = sha256.convert(bytes);
    return digest.toString().substring(0, 16);
  }

  /// Creates a copy of this transaction with modified fields
  Transaction copyWith({
    int? id,
    double? amount,
    String? merchantName,
    String? category,
    TransactionType? type,
    DateTime? date,
    String? description,
    String? smsBody,
    String? bankName,
    String? accountNumber,
    bool? isRecurring,
    bool? isDeleted,
    String? reference,
    double? balance,
    double? creditLimit,
    bool? isFromCard,
    String? currency,
    String? fromAccount,
    String? toAccount,
    String? transactionHash,
    String? receiptPath,
    int? transferPairId,
    String? transferFromBank,
    String? transferToBank,
    String? reimbursementStatus,
    int? groupId,
    bool? excludedFromAnalytics,
    bool clearReceiptPath = false,
    bool clearTransferPair = false,
    bool clearReimbursementStatus = false,
    bool clearGroupId = false,
  }) {
    return Transaction(
      id: id ?? this.id,
      amount: amount ?? this.amount,
      merchantName: merchantName ?? this.merchantName,
      category: category ?? this.category,
      type: type ?? this.type,
      date: date ?? this.date,
      description: description ?? this.description,
      smsBody: smsBody ?? this.smsBody,
      bankName: bankName ?? this.bankName,
      accountNumber: accountNumber ?? this.accountNumber,
      isRecurring: isRecurring ?? this.isRecurring,
      isDeleted: isDeleted ?? this.isDeleted,
      reference: reference ?? this.reference,
      balance: balance ?? this.balance,
      creditLimit: creditLimit ?? this.creditLimit,
      isFromCard: isFromCard ?? this.isFromCard,
      currency: currency ?? this.currency,
      fromAccount: clearTransferPair ? null : (fromAccount ?? this.fromAccount),
      toAccount: clearTransferPair ? null : (toAccount ?? this.toAccount),
      transactionHash: transactionHash ?? this.transactionHash,
      receiptPath: clearReceiptPath ? null : (receiptPath ?? this.receiptPath),
      transferPairId: clearTransferPair
          ? null
          : (transferPairId ?? this.transferPairId),
      transferFromBank: clearTransferPair
          ? null
          : (transferFromBank ?? this.transferFromBank),
      transferToBank: clearTransferPair
          ? null
          : (transferToBank ?? this.transferToBank),
      reimbursementStatus: clearReimbursementStatus
          ? null
          : (reimbursementStatus ?? this.reimbursementStatus),
      groupId: clearGroupId ? null : (groupId ?? this.groupId),
      excludedFromAnalytics:
          excludedFromAnalytics ?? this.excludedFromAnalytics,
    );
  }
}
