class IpoMandate {
  final int? id;
  final String companyName;
  final double amount;
  final String status; // 'ACTIVE', 'REVOKED', 'ALLOTTED'
  final DateTime appliedDate;
  final DateTime? revokedDate;
  final String? accountNumber;
  final String? upiId;
  final String bankName;
  final String smsBody;
  final bool isDeleted;

  IpoMandate({
    this.id,
    required this.companyName,
    required this.amount,
    required this.status,
    required this.appliedDate,
    this.revokedDate,
    this.accountNumber,
    this.upiId,
    required this.bankName,
    required this.smsBody,
    this.isDeleted = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'company_name': companyName,
      'amount': amount,
      'status': status,
      'applied_date': appliedDate.toIso8601String(),
      'revoked_date': revokedDate?.toIso8601String(),
      'account_number': accountNumber,
      'upi_id': upiId,
      'bank_name': bankName,
      'sms_body': smsBody,
      'is_deleted': isDeleted ? 1 : 0,
    };
  }

  factory IpoMandate.fromMap(Map<String, dynamic> map) {
    return IpoMandate(
      id: map['id'],
      companyName: map['company_name'],
      amount: map['amount'],
      status: map['status'],
      appliedDate: DateTime.parse(map['applied_date']),
      revokedDate: map['revoked_date'] != null
          ? DateTime.parse(map['revoked_date'])
          : null,
      accountNumber: map['account_number'],
      upiId: map['upi_id'],
      bankName: map['bank_name'],
      smsBody: map['sms_body'],
      isDeleted: map['is_deleted'] == 1,
    );
  }

  double get blockedAmount => status == 'ACTIVE' ? amount : 0.0;
}
