class Budget {
  final int? id;
  final String category;
  final double monthlyLimit;
  final int month; // 1-12
  final int year;
  final bool isActive;

  Budget({
    this.id,
    required this.category,
    required this.monthlyLimit,
    required this.month,
    required this.year,
    this.isActive = true,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'category': category,
      'monthly_limit': monthlyLimit,
      'month': month,
      'year': year,
      'is_active': isActive ? 1 : 0,
    };
  }

  factory Budget.fromMap(Map<String, dynamic> map) {
    return Budget(
      id: map['id'],
      category: map['category'],
      monthlyLimit: map['monthly_limit'],
      month: map['month'],
      year: map['year'],
      isActive: map['is_active'] == 1,
    );
  }
}
