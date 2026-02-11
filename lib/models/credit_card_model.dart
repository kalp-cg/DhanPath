/// Credit Card model for tracking card details and statements
class CreditCard {
  final int? id;
  final String cardName;
  final String bankName;
  final String last4Digits;
  final String cardType; // 'Visa', 'MasterCard', 'Amex', 'Rupay'
  final double creditLimit;
  final double currentBalance;
  final DateTime? statementDate;
  final DateTime? dueDate;
  final double? minimumDue;
  final double? rewardPoints;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  CreditCard({
    this.id,
    required this.cardName,
    required this.bankName,
    required this.last4Digits,
    required this.cardType,
    required this.creditLimit,
    this.currentBalance = 0.0,
    this.statementDate,
    this.dueDate,
    this.minimumDue,
    this.rewardPoints,
    this.isActive = true,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) : createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'card_name': cardName,
      'bank_name': bankName,
      'last_4_digits': last4Digits,
      'card_type': cardType,
      'credit_limit': creditLimit,
      'current_balance': currentBalance,
      'statement_date': statementDate?.toIso8601String(),
      'due_date': dueDate?.toIso8601String(),
      'minimum_due': minimumDue,
      'reward_points': rewardPoints,
      'is_active': isActive ? 1 : 0,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory CreditCard.fromMap(Map<String, dynamic> map) {
    return CreditCard(
      id: map['id'],
      cardName: map['card_name'],
      bankName: map['bank_name'],
      last4Digits: map['last_4_digits'],
      cardType: map['card_type'],
      creditLimit: map['credit_limit'],
      currentBalance: map['current_balance'] ?? 0.0,
      statementDate: map['statement_date'] != null
          ? DateTime.parse(map['statement_date'])
          : null,
      dueDate: map['due_date'] != null ? DateTime.parse(map['due_date']) : null,
      minimumDue: map['minimum_due'],
      rewardPoints: map['reward_points'],
      isActive: map['is_active'] == 1,
      createdAt: DateTime.parse(map['created_at']),
      updatedAt: DateTime.parse(map['updated_at']),
    );
  }

  CreditCard copyWith({
    int? id,
    String? cardName,
    String? bankName,
    String? last4Digits,
    String? cardType,
    double? creditLimit,
    double? currentBalance,
    DateTime? statementDate,
    DateTime? dueDate,
    double? minimumDue,
    double? rewardPoints,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return CreditCard(
      id: id ?? this.id,
      cardName: cardName ?? this.cardName,
      bankName: bankName ?? this.bankName,
      last4Digits: last4Digits ?? this.last4Digits,
      cardType: cardType ?? this.cardType,
      creditLimit: creditLimit ?? this.creditLimit,
      currentBalance: currentBalance ?? this.currentBalance,
      statementDate: statementDate ?? this.statementDate,
      dueDate: dueDate ?? this.dueDate,
      minimumDue: minimumDue ?? this.minimumDue,
      rewardPoints: rewardPoints ?? this.rewardPoints,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  double get availableCredit => creditLimit - currentBalance;
  double get creditUtilization =>
      creditLimit > 0 ? (currentBalance / creditLimit * 100) : 0;

  int? get daysUntilDue {
    if (dueDate == null) return null;
    final now = DateTime.now();
    return dueDate!.difference(now).inDays;
  }

  bool get isDueSoon {
    final days = daysUntilDue;
    return days != null && days <= 3 && days >= 0;
  }

  bool get isOverdue {
    final days = daysUntilDue;
    return days != null && days < 0;
  }
}
