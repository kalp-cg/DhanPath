class CompiledPatterns {
  static final RegExp _amountRs = RegExp(
    r'Rs\.?\s*([0-9,]+(?:\.\d{2})?)',
    caseSensitive: false,
  );
  static final RegExp _amountInr = RegExp(
    r'INR\s*([0-9,]+(?:\.\d{2})?)',
    caseSensitive: false,
  );
  static final RegExp _amountRupee = RegExp(r'₹\s*([0-9,]+(?:\.\d{2})?)');

  static List<RegExp> get amountPatterns => [
    _amountRs,
    _amountInr,
    _amountRupee,
  ];

  static final RegExp _acWithMask = RegExp(
    r'(?:A/c|Account|Acct)(?:\s+No)?\.?\s+(?:XX+|\*+)?(\d{3,4})',
    caseSensitive: false,
  );
  static final RegExp _cardWithMask = RegExp(
    r'Card\s+(?:XX+|\*+)?(\d{4})',
    caseSensitive: false,
  );
  static final RegExp _hdfcBankAc = RegExp(
    r'HDFC\s+Bank\s+([X\*]*\d+)',
    caseSensitive: false,
  );

  static List<RegExp> get accountPatterns => [
    _acWithMask,
    _cardWithMask,
    _hdfcBankAc,
  ];

  // Merchant Extraction Pattern
  static final RegExp _spentAt = RegExp(
    r'(?:spent|debited)\s+(?:on\s+card\s+.*?)?\s*at\s+([^.]+)',
    caseSensitive: false,
  );
  static final RegExp _toMerchant = RegExp(
    r'to\s+([^\.]+)',
    caseSensitive: false,
  );
  static final RegExp _infoMerchant = RegExp(
    r'Info:\s*([^\.]+)',
    caseSensitive: false,
  );
  static final RegExp _vpaMerchant = RegExp(
    r'VPA\s+([^\s@]+)@',
    caseSensitive: false,
  );

  static List<RegExp> get merchantPatterns => [
    _spentAt,
    _toMerchant,
    _infoMerchant,
    _vpaMerchant,
  ];

  // Balance
  static final RegExp _avlBal = RegExp(
    r'(?:Avl|Available)\s+Bal(?:ance)?[:\s]+(?:Rs\.?|INR)?\s*([0-9,]+(?:\.\d{2})?)',
    caseSensitive: false,
  );

  static RegExp get avlBal => _avlBal;
}
