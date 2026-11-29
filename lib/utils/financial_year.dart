class FinancialYearRange {
  const FinancialYearRange({
    required this.startDate,
    required this.endDate,
    required this.label,
  });

  final DateTime startDate;
  final DateTime endDate;
  final String label;
}

FinancialYearRange financialYearFor(DateTime date, {int yearsAgo = 0}) {
  final currentStartYear = date.month >= 4 ? date.year : date.year - 1;
  final startYear = currentStartYear - yearsAgo;
  final endYear = startYear + 1;
  final endSuffix = (endYear % 100).toString().padLeft(2, '0');

  return FinancialYearRange(
    startDate: DateTime(startYear, 4, 1),
    endDate: DateTime(endYear, 3, 31),
    label: 'FY $startYear–$endSuffix',
  );
}
