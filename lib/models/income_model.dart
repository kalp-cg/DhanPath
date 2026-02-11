/// Income model for tracking various income sources
enum IncomeCategory {
  salary,
  freelance,
  investment,
  rental,
  business,
  refund,
  cashback,
  gift,
  bonus,
  other,
}

class Income {
  final int? id;
  final double amount;
  final String source;
  final IncomeCategory category;
  final DateTime date;
  final String? description;
  final String? smsBody;
  final String? bankName;
  final String? accountNumber;
  final String? reference;
  final bool isRecurring;
  final String? recurringFrequency; // 'monthly', 'weekly', 'yearly'
  final DateTime? nextExpectedDate;
  final String currency;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime updatedAt;

  Income({
    this.id,
    required this.amount,
    required this.source,
    required this.category,
    required this.date,
    this.description,
    this.smsBody,
    this.bankName,
    this.accountNumber,
    this.reference,
    this.isRecurring = false,
    this.recurringFrequency,
    this.nextExpectedDate,
    this.currency = 'INR',
    this.isDeleted = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) : createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'amount': amount,
      'source': source,
      'category': category.name,
      'date': date.toIso8601String(),
      'description': description,
      'sms_body': smsBody,
      'bank_name': bankName,
      'account_number': accountNumber,
      'reference': reference,
      'is_recurring': isRecurring ? 1 : 0,
      'recurring_frequency': recurringFrequency,
      'next_expected_date': nextExpectedDate?.toIso8601String(),
      'currency': currency,
      'is_deleted': isDeleted ? 1 : 0,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory Income.fromMap(Map<String, dynamic> map) {
    return Income(
      id: map['id'],
      amount: map['amount'],
      source: map['source'],
      category: IncomeCategory.values.firstWhere(
        (e) => e.name == map['category'],
        orElse: () => IncomeCategory.other,
      ),
      date: DateTime.parse(map['date']),
      description: map['description'],
      smsBody: map['sms_body'],
      bankName: map['bank_name'],
      accountNumber: map['account_number'],
      reference: map['reference'],
      isRecurring: map['is_recurring'] == 1,
      recurringFrequency: map['recurring_frequency'],
      nextExpectedDate: map['next_expected_date'] != null
          ? DateTime.parse(map['next_expected_date'])
          : null,
      currency: map['currency'] ?? 'INR',
      isDeleted: map['is_deleted'] == 1,
      createdAt: DateTime.parse(map['created_at']),
      updatedAt: DateTime.parse(map['updated_at']),
    );
  }

  Income copyWith({
    int? id,
    double? amount,
    String? source,
    IncomeCategory? category,
    DateTime? date,
    String? description,
    String? smsBody,
    String? bankName,
    String? accountNumber,
    String? reference,
    bool? isRecurring,
    String? recurringFrequency,
    DateTime? nextExpectedDate,
    String? currency,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Income(
      id: id ?? this.id,
      amount: amount ?? this.amount,
      source: source ?? this.source,
      category: category ?? this.category,
      date: date ?? this.date,
      description: description ?? this.description,
      smsBody: smsBody ?? this.smsBody,
      bankName: bankName ?? this.bankName,
      accountNumber: accountNumber ?? this.accountNumber,
      reference: reference ?? this.reference,
      isRecurring: isRecurring ?? this.isRecurring,
      recurringFrequency: recurringFrequency ?? this.recurringFrequency,
      nextExpectedDate: nextExpectedDate ?? this.nextExpectedDate,
      currency: currency ?? this.currency,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  String get categoryDisplayName {
    switch (category) {
      case IncomeCategory.salary:
        return 'Salary';
      case IncomeCategory.freelance:
        return 'Freelance';
      case IncomeCategory.investment:
        return 'Investment';
      case IncomeCategory.rental:
        return 'Rental Income';
      case IncomeCategory.business:
        return 'Business';
      case IncomeCategory.refund:
        return 'Refund';
      case IncomeCategory.cashback:
        return 'Cashback';
      case IncomeCategory.gift:
        return 'Gift';
      case IncomeCategory.bonus:
        return 'Bonus';
      case IncomeCategory.other:
        return 'Other';
    }
  }
}
