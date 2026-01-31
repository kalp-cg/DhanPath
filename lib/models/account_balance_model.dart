class AccountBalance {
  final int? id;
  final String bankName;
  final String accountNumber; // Last 4 digits
  final double balance;
  final DateTime timestamp;
  final String? smsBody;

  AccountBalance({
    this.id,
    required this.bankName,
    required this.accountNumber,
    required this.balance,
    required this.timestamp,
    this.smsBody,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'bank_name': bankName,
      'account_number': accountNumber,
      'balance': balance,
      'timestamp': timestamp.toIso8601String(),
      'sms_body': smsBody,
    };
  }

  factory AccountBalance.fromMap(Map<String, dynamic> map) {
    return AccountBalance(
      id: map['id'],
      bankName: map['bank_name'],
      accountNumber: map['account_number'],
      balance: map['balance'],
      timestamp: DateTime.parse(map['timestamp']),
      smsBody: map['sms_body'],
    );
  }
}
