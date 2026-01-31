/// Compiled regex patterns for SMS parsing
/// Ported from Kotlin parser-core/CompiledPatterns.kt

class CompiledPatterns {
  // =====================================
  // AMOUNT PATTERNS
  // =====================================
  static final amountRs = RegExp(r'Rs\.?\s*([0-9,]+(?:\.[0-9]{1,2})?)', caseSensitive: false);
  static final amountINR = RegExp(r'INR\s*([0-9,]+(?:\.[0-9]{1,2})?)', caseSensitive: false);
  static final amountRupee = RegExp(r'₹\s*([0-9,]+(?:\.[0-9]{1,2})?)');
  static final amountPatterns = [amountRs, amountINR, amountRupee];

  // =====================================
  // REFERENCE PATTERNS
  // =====================================
  static final refGeneric = RegExp(r'(?:Ref|Reference|Txn|Transaction)(?:\s+No)?[:\s]+([A-Z0-9]+)', caseSensitive: false);
  static final refUPI = RegExp(r'UPI[:\s]+([0-9]+)', caseSensitive: false);
  static final refNumber = RegExp(r'Reference\s+Number[:\s]+([A-Z0-9]+)', caseSensitive: false);
  static final refNo = RegExp(r'Ref\s+No\.?\s+([A-Z0-9]+)', caseSensitive: false);
  static final refPatterns = [refGeneric, refUPI, refNumber, refNo];

  // =====================================
  // ACCOUNT PATTERNS
  // =====================================
  static final accountWithMask = RegExp(r'(?:A/c|Account|Acct)(?:\s+No)?\.?\s+(?:XX+|\*+)?(\d{3,4})', caseSensitive: false);
  static final cardWithMask = RegExp(r'Card\s+(?:XX+|\*+)?(\d{4})', caseSensitive: false);
  static final accountXX = RegExp(r'(?:A/c|Ac)\s*XX(\d{4})', caseSensitive: false);
  static final accountPatterns = [accountWithMask, cardWithMask, accountXX];

  // =====================================
  // BALANCE PATTERNS
  // =====================================
  static final balanceRs = RegExp(r'(?:Bal|Balance|Avl Bal|Available Balance)[:\s]+Rs\.?\s*([0-9,]+(?:\.[0-9]{1,2})?)', caseSensitive: false);
  static final balanceINR = RegExp(r'(?:Bal|Balance|Avl Bal|Available Balance)[:\s]+INR\s*([0-9,]+(?:\.[0-9]{1,2})?)', caseSensitive: false);
  static final balanceAvl = RegExp(r'Avl\s+Bal\s+([0-9,]+(?:\.[0-9]{1,2})?)', caseSensitive: false);
  static final balancePatterns = [balanceRs, balanceINR, balanceAvl];

  // =====================================
  // MERCHANT PATTERNS (Generic)
  // =====================================
  static final merchantTo = RegExp(r'(?:credited\s+to|paid\s+to|sent\s+to|transferred\s+to)\s+([A-Za-z\s]+?)(?:\s+via|\s+on|\s+Ref|\s+UPI|\.)', caseSensitive: false);
  static final merchantFrom = RegExp(r'(?:from|by)\s+([A-Za-z\s]+?)(?:\s+on|\s+Ref|\s+UPI|\.)', caseSensitive: false);
  static final merchantAt = RegExp(r'\bat\s+([A-Za-z0-9\s&\-\.]+?)(?:\s+on|\s+Ref|\.)', caseSensitive: false);
  static final merchantVPA = RegExp(r'VPA\s+([^@\s]+)@', caseSensitive: false);
  static final merchantVPAWithName = RegExp(r'VPA\s+[^@]+@[^\s]+\s*\(([^)]+)\)', caseSensitive: false);
  static final merchantPatterns = [merchantTo, merchantFrom, merchantAt, merchantVPA, merchantVPAWithName];

  // =====================================
  // HDFC SPECIFIC PATTERNS
  // =====================================
  static final hdfcSenders = ['HDFCBK', 'HDFCBANK', 'HDFC', 'HDFCB'];
  static final hdfcDltPatterns = [
    RegExp(r'^[A-Z]{2}-HDFCBK'),
    RegExp(r'^[A-Z]{2}-HDFC'),
    RegExp(r'^HDFC-[A-Z]+$'),
  ];
  static final hdfcSalary = RegExp(r'SALARY[-\s]([^\.]+?)(?:\s+Info|$)', caseSensitive: false);
  static final hdfcInfo = RegExp(r'Info:\s*(?:UPI/)?([^/\.]+?)(?:/|$)', caseSensitive: false);
  static final hdfcSpentAt = RegExp(r'at\s+([^\.]+?)\s+on\s+\d{2}', caseSensitive: false);
  static final hdfcCardAt = RegExp(r'From HDFC Bank Card\s+\w+\s+At\s+([^O]+?)\s+On', caseSensitive: false);
  static final hdfcDebitFor = RegExp(r'debited\s+for\s+([^\.]+?)\s+on\s+\d{2}', caseSensitive: false);

  // =====================================
  // ICICI SPECIFIC PATTERNS
  // =====================================
  static final iciciSenders = ['ICICIB', 'ICICI', 'ICICIBK'];
  static final iciciDltPatterns = [
    RegExp(r'^[A-Z]{2}-ICICIB'),
    RegExp(r'^[A-Z]{2}-ICICI'),
  ];

  // =====================================
  // SBI SPECIFIC PATTERNS
  // =====================================
  static final sbiSenders = ['SBIINB', 'SBI', 'SBIPSG', 'SBISMS'];
  static final sbiDltPatterns = [
    RegExp(r'^[A-Z]{2}-SBIINB'),
    RegExp(r'^[A-Z]{2}-SBI'),
  ];

  // =====================================
  // AXIS SPECIFIC PATTERNS
  // =====================================
  static final axisSenders = ['AXISBK', 'AXIS', 'AXISB'];
  static final axisDltPatterns = [
    RegExp(r'^[A-Z]{2}-AXISBK'),
    RegExp(r'^[A-Z]{2}-AXIS'),
  ];

  // =====================================
  // KOTAK SPECIFIC PATTERNS
  // =====================================
  static final kotakSenders = ['KOTAKB', 'KOTAK', 'KOTAKBK'];
  static final kotakDltPatterns = [
    RegExp(r'^[A-Z]{2}-KOTAKB'),
    RegExp(r'^[A-Z]{2}-KOTAK'),
  ];

  // =====================================
  // BOI (Bank of India) PATTERNS
  // =====================================
  static final boiSenders = ['BOIIND', 'BOI', 'BOISMS'];
  static final boiDltPatterns = [
    RegExp(r'^[A-Z]{2}-BOIIND'),
    RegExp(r'^[A-Z]{2}-BOI'),
    RegExp(r'-BOI$'),
  ];
  static final boiCreditedTo = RegExp(r'credited\s+to\s+([A-Za-z\s]+?)(?:\s+via|\s+on)', caseSensitive: false);
  static final boiCreditedBy = RegExp(r'Credited.*?by\s+UPI\s+ref', caseSensitive: false);

  // =====================================
  // PNB PATTERNS
  // =====================================
  static final pnbSenders = ['PNBSMS', 'PNB', 'PUNBAN'];
  static final pnbDltPatterns = [
    RegExp(r'^[A-Z]{2}-PNBSMS'),
    RegExp(r'^[A-Z]{2}-PNB'),
  ];

  // =====================================
  // CANARA PATTERNS
  // =====================================
  static final canaraSenders = ['CANBNK', 'CANARA', 'CANBKS'];
  static final canaraDltPatterns = [
    RegExp(r'^[A-Z]{2}-CANBNK'),
    RegExp(r'^[A-Z]{2}-CANARA'),
  ];

  // =====================================
  // UNION BANK PATTERNS
  // =====================================
  static final unionSenders = ['UNIONB', 'UBOI', 'UBIINB'];
  static final unionDltPatterns = [
    RegExp(r'^[A-Z]{2}-UNIONB'),
    RegExp(r'^[A-Z]{2}-UBOI'),
  ];

  // =====================================
  // BOB (Bank of Baroda) PATTERNS
  // =====================================
  static final bobSenders = ['BOBTXN', 'BOBSMS', 'BARODA'];
  static final bobDltPatterns = [
    RegExp(r'^[A-Z]{2}-BOBTXN'),
    RegExp(r'^[A-Z]{2}-BOB'),
  ];

  // =====================================
  // YES BANK PATTERNS
  // =====================================
  static final yesSenders = ['YESBK', 'YESBNK', 'YESBANK'];
  static final yesDltPatterns = [
    RegExp(r'^[A-Z]{2}-YESBK'),
    RegExp(r'^[A-Z]{2}-YESB'),
  ];

  // =====================================
  // IDFC FIRST PATTERNS
  // =====================================
  static final idfcSenders = ['IDFCFB', 'IDFC', 'IDFCBK'];
  static final idfcDltPatterns = [
    RegExp(r'^[A-Z]{2}-IDFCFB'),
    RegExp(r'^[A-Z]{2}-IDFC'),
  ];

  // =====================================
  // INDUSIND PATTERNS
  // =====================================
  static final indusindSenders = ['INDUSB', 'INDBNK', 'INDUS'];
  static final indusindDltPatterns = [
    RegExp(r'^[A-Z]{2}-INDUSB'),
    RegExp(r'^[A-Z]{2}-INDBNK'),
  ];

  // =====================================
  // BANDHAN PATTERNS
  // =====================================
  static final bandhanSenders = ['BANDHN', 'BANDHAN'];
  static final bandhanDltPatterns = [
    RegExp(r'^[A-Z]{2}-BANDHN'),
  ];

  // =====================================
  // FEDERAL BANK PATTERNS
  // =====================================
  static final federalSenders = ['FEDBNK', 'FEDERAL', 'FEDSMS'];
  static final federalDltPatterns = [
    RegExp(r'^[A-Z]{2}-FEDBNK'),
    RegExp(r'^[A-Z]{2}-FEDERAL'),
  ];

  // =====================================
  // UPI APP PATTERNS
  // =====================================
  static final phonepeSenders = ['PHONPE', 'PHONEPE'];
  static final gpaySenders = ['GPAY', 'GOOGLEPAY', 'GOOGLE'];
  static final paytmSenders = ['PAYTM', 'PYTM'];
  static final bhimSenders = ['BHIMUPI', 'BHIM'];

  // =====================================
  // INVESTMENT KEYWORDS
  // =====================================
  static final investmentKeywords = [
    'iccl', 'indian clearing corporation', 'nsccl', 'nse clearing',
    'clearing corporation', 'nach', 'ach', 'ecs',
    'groww', 'zerodha', 'upstox', 'kite', 'kuvera',
    'paytm money', 'etmoney', 'coin by zerodha', 'smallcase',
    'angel one', 'angel broking', '5paisa',
    'icici securities', 'icici direct', 'hdfc securities',
    'kotak securities', 'motilal oswal', 'sharekhan',
    'mutual fund', 'sip', 'elss', 'ipo', 'folio', 'demat',
    'stockbroker', 'digital gold', 'sovereign gold',
    'nse', 'bse', 'cdsl', 'nsdl',
  ];

  // =====================================
  // CLEANING PATTERNS
  // =====================================
  static final cleanTrailingParens = RegExp(r'\s*\(.*?\)\s*$');
  static final cleanRefSuffix = RegExp(r'\s+Ref\s+No.*', caseSensitive: false);
  static final cleanDateSuffix = RegExp(r'\s+on\s+\d{2}.*');
  static final cleanUpiSuffix = RegExp(r'\s+UPI.*', caseSensitive: false);
  static final cleanTimeSuffix = RegExp(r'\s+at\s+\d{2}:\d{2}.*');
  static final cleanPvtLtd = RegExp(r'(\s+PVT\.?\s*LTD\.?|\s+PRIVATE\s+LIMITED)$', caseSensitive: false);
  static final cleanLtd = RegExp(r'(\s+LTD\.?|\s+LIMITED)$', caseSensitive: false);

  // =====================================
  // SKIP PATTERNS (Non-transactions)
  // =====================================
  static final skipOTP = RegExp(r'otp|one\s*time\s*password|verification\s*code', caseSensitive: false);
  static final skipPromo = RegExp(r'offer|discount|cashback\s+offer|win\s+', caseSensitive: false);
  static final skipMandate = RegExp(r'e-mandate|upi-mandate|mandate.*successfully\s+created', caseSensitive: false);
  static final skipFutureDebit = RegExp(r'will\s+be\s+debited|mandate\s+set\s+for|upcoming.*mandate', caseSensitive: false);
  static final skipBillAlert = RegExp(r'bill\s+alert|bill.*is\s+due\s+on', caseSensitive: false);
  static final skipPaymentRequest = RegExp(r'has\s+requested|payment\s+request|collect\s+request', caseSensitive: false);
}
