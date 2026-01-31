class SubscriptionModel {
  final int? id;
  final String name;
  final double amount;
  final DateTime dueDate;
  final String category;
  final String? iconColor;
  final int? dayOfMonth;

  SubscriptionModel({
    this.id,
    required this.name,
    required this.amount,
    required this.dueDate,
    required this.category,
    this.iconColor,
    this.dayOfMonth,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'amount': amount,
      'dueDate': dueDate.millisecondsSinceEpoch,
      'category': category,
      'iconColor': iconColor,
      'dayOfMonth': dayOfMonth,
    };
  }

  factory SubscriptionModel.fromMap(Map<String, dynamic> map) {
    return SubscriptionModel(
      id: map['id'],
      name: map['name'],
      amount: map['amount'],
      dueDate: DateTime.fromMillisecondsSinceEpoch(map['dueDate']),
      category: map['category'],
      iconColor: map['iconColor'],
      dayOfMonth: map['dayOfMonth'],
    );
  }

  String getDaysUntilDue() {
    final now = DateTime.now();
    final difference = dueDate.difference(now).inDays;
    
    if (difference == 0) {
      return 'Due today';
    } else if (difference == 1) {
      return 'Due in 1 day';
    } else if (difference > 1) {
      return 'Due in $difference days';
    } else {
      return 'Overdue';
    }
  }
}
