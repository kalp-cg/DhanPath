/// Compiled regex patterns for SMS parsing
/// Ported from Kotlin parser-core/CompiledPatterns.kt

class CompiledPatterns {
  // =====================================
  // AMOUNT PATTERNS
  // =====================================
  static final amountRs = RegExp(
    r'Rs\.?\s*([0-9,]+(?:\.[0-9]{1,2})?)',
    caseSensitive: false,
  );
  static final amountINR = RegExp(
    r'INR\s*([0-9,]+(?:\.[0-9]{1,2})?)',
    caseSensitive: false,
  );
  static final amountRupee = RegExp(r'₹\s*([0-9,]+(?:\.[0-9]{1,2})?)');
  static final amountDebitedBy = RegExp(
    r'debited\s+by\s+([0-9,]+(?:\.[0-9]{1,2})?)',
    caseSensitive: false,
  );
  static final amountPatterns = [
    amountRs,
    amountINR,
    amountRupee,
    amountDebitedBy,
  ];

  // =====================================
  // REFERENCE PATTERNS
  // =====================================
  static final refGeneric = RegExp(
    r'(?:Ref|Reference|Txn|Transaction)(?:\s+No)?[:\s]+([A-Z0-9]+)',
    caseSensitive: false,
  );
  static final refUPI = RegExp(r'UPI[:\s]+([0-9]+)', caseSensitive: false);
  static final refNumber = RegExp(
    r'Reference\s+Number[:\s]+([A-Z0-9]+)',
    caseSensitive: false,
  );
  static final refNo = RegExp(
    r'Ref\s+No\.?\s+([A-Z0-9]+)',
    caseSensitive: false,
  );
  static final refRefno = RegExp(r'Refno\s+([A-Z0-9]+)', caseSensitive: false);
  static final refPatterns = [refGeneric, refUPI, refNumber, refNo, refRefno];

  // =====================================
  // ACCOUNT PATTERNS
  // =====================================
  static final accountWithMask = RegExp(
    r'(?:A/c|Account|Acct)(?:\s+No)?(?:\s+ending)?\.?\s+(?:XX+|\*+)?(\d{3,4})',
    caseSensitive: false,
  );
  static final cardWithMask = RegExp(
    r'Card\s+(?:XX+|\*+)?(\d{4})',
    caseSensitive: false,
  );
  static final accountXX = RegExp(
    r'(?:A/c|Ac)\s*XX(\d{4})',
    caseSensitive: false,
  );
  static final accountPatterns = [accountWithMask, cardWithMask, accountXX];

  // =====================================
  // BALANCE PATTERNS
  // =====================================
  static final balanceRs = RegExp(
    r'(?:Bal|Balance|Avl Bal|Available Balance)[:\s]+Rs\.?\s*([0-9,]+(?:\.[0-9]{1,2})?)',
    caseSensitive: false,
  );
  static final balanceINR = RegExp(
    r'(?:Bal|Balance|Avl Bal|Available Balance)[:\s]+INR\s*([0-9,]+(?:\.[0-9]{1,2})?)',
    caseSensitive: false,
  );
  static final balanceAvl = RegExp(
    r'Avl\s+Bal\s+([0-9,]+(?:\.[0-9]{1,2})?)',
    caseSensitive: false,
  );
  static final balancePatterns = [balanceRs, balanceINR, balanceAvl];

  // =====================================
  // MERCHANT PATTERNS (Generic)
  // =====================================
  // Updated patterns to catch UPI VPAs better
  static final merchantTo = RegExp(
    r'to\s+([^(\n]+?)(?:\s+\(UPI|\s+on\s+\d{2}|\.\s+Ref|\.\s*$)',
    caseSensitive: false,
  );
  static final merchantFrom = RegExp(
    r'from\s+([^(\n]+?)(?:\s+\(UPI|\s+on\s+\d{2})',
    caseSensitive: false,
  );
  static final merchantAt = RegExp(
    r'at\s+([^\.\n]+?)(?:\s+on|\s+Ref)',
    caseSensitive: false,
  );
  static final merchantVPA = RegExp(r'VPA\s+([^@\s]+)@', caseSensitive: false);
  static final merchantVPAWithName = RegExp(
    r'VPA\s+[^@]+@[^\s]+\s*\(([^)]+)\)',
    caseSensitive: false,
  );
  static final merchantTrfTo = RegExp(
    r'trf\s+to\s+([A-Za-z\s]+?)(?:\s+Ref|\s+UPI|\.|$|\s+Refno)',
    caseSensitive: false,
  );

  static final merchantPatterns = [
    merchantTo,
    merchantFrom,
    merchantAt,
    merchantVPA,
    merchantVPAWithName,
    merchantTrfTo,
  ];

  // =====================================
  // HDFC SPECIFIC PATTERNS
  // =====================================
  static final hdfcSenders = ['HDFCBK', 'HDFCBANK', 'HDFC', 'HDFCB'];
  static final hdfcDltPatterns = [
    RegExp(r'^[A-Z]{2}-HDFCBK'),
    RegExp(r'^[A-Z]{2}-HDFC'),
    RegExp(r'^HDFC-[A-Z]+$'),
  ];
  static final hdfcSalary = RegExp(
    r'SALARY[-\s]([^\.]+?)(?:\s+Info|$)',
    caseSensitive: false,
  );
  static final hdfcInfo = RegExp(
    r'Info:\s*(?:UPI/)?([^/\.]+?)(?:/|$)',
    caseSensitive: false,
  );
  static final hdfcSpentAt = RegExp(
    r'at\s+([^\.]+?)\s+on\s+\d{2}',
    caseSensitive: false,
  );
  static final hdfcCardAt = RegExp(
    r'From HDFC Bank Card\s+\w+\s+At\s+([^O]+?)\s+On',
    caseSensitive: false,
  );
  static final hdfcDebitFor = RegExp(
    r'debited\s+for\s+([^\.]+?)\s+on\s+\d{2}',
    caseSensitive: false,
  );

  // VPA patterns ported from Kotlin
  static final hdfcFromVpa = RegExp(
    r'from\s+VPA\s*([^@\s]+)@[^\s]+\s*\(UPI\s+\d+\)',
    caseSensitive: false,
  );
  static final hdfcVpaWithName = RegExp(
    r'VPA\s+[^@\s]+@[^\s]+\s*\(([^)]+)\)',
    caseSensitive: false,
  );
  static final hdfcVpaPattern = RegExp(
    r'VPA\s+([^@\s]+)@',
    caseSensitive: false,
  );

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
  static final boiCreditedTo = RegExp(
    r'credited\s+to\s+([A-Za-z\s]+?)(?:\s+via|\s+on)',
    caseSensitive: false,
  );
  static final boiCreditedBy = RegExp(
    r'Credited.*?by\s+UPI\s+ref',
    caseSensitive: false,
  );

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
  static final yesSenders = ['YESBK', 'YESBNK', 'YESBANK', 'YES', 'YESB'];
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
  static final indusindSenders = ['INDUSB', 'INDBNK', 'INDUS', 'INDB'];
  static final indusindDltPatterns = [
    RegExp(r'^[A-Z]{2}-INDUSB'),
    RegExp(r'^[A-Z]{2}-INDBNK'),
  ];

  // =====================================
  // BANDHAN PATTERNS
  // =====================================
  static final bandhanSenders = ['BANDHN', 'BANDHAN', 'BANDBN'];
  static final bandhanDltPatterns = [RegExp(r'^[A-Z]{2}-BANDHN')];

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
  static final paytmSenders = ['PAYTM', 'PYTM', 'PAYTMB'];
  static final bhimSenders = ['BHIMUPI', 'BHIM'];

  // =====================================
  // INVESTMENT KEYWORDS
  // =====================================
  static final investmentKeywords = [
    'iccl',
    'indian clearing corporation',
    'nsccl',
    'nse clearing',
    'clearing corporation',
    'nach',
    'ach',
    'ecs',
    'groww',
    'zerodha',
    'upstox',
    'kite',
    'kuvera',
    'paytm money',
    'etmoney',
    'coin by zerodha',
    'smallcase',
    'angel one',
    'angel broking',
    '5paisa',
    'icici securities',
    'icici direct',
    'hdfc securities',
    'kotak securities',
    'motilal oswal',
    'sharekhan',
    'mutual fund',
    'sip',
    'elss',
    'ipo',
    'folio',
    'demat',
    'stockbroker',
    'digital gold',
    'sovereign gold',
    'nse',
    'bse',
    'cdsl',
    'nsdl',
  ];

  // =====================================
  // NEW BANKS SUPPORT (Batch 2 & 3)
  // =====================================
  static final airtelSenders = ['AIRBNK', 'AIRTEL', 'AIRPRB'];
  static final jioSenders = ['JIOPAY', 'JIOBNK', 'JIO'];
  static final ippbSenders = ['IPPB', 'IPPBNK'];

  static final scSenders = ['SCBEST', 'SCBL', 'SCBANK', 'STANCB'];
  static final citiSenders = ['CITIBK', 'CITI', 'CITIB'];
  static final hsbcSenders = ['HSBC', 'HSBCBK'];
  static final dbsSenders = ['DBSBNK', 'DBS', 'DBSSG'];
  static final amexSenders = ['AMEX', 'AMEXEP'];

  static final auSenders = ['AUBANK', 'AUBK', 'AUFIN'];
  static final equitasSenders = ['EQUITAS', 'EQITAS'];
  static final ujjivanSenders = ['UJJIVN', 'UJJVAN'];
  static final utkarshSenders = ['UTKRSH', 'UTKARSH'];

  static final southIndianSenders = ['SIBL', 'SIB'];
  static final karnatakaSenders = ['KARB', 'KARBNK', 'KTKBNK'];
  static final saraswatSenders = ['SRC', 'SARASWAT'];
  static final cityUnionSenders = ['CUB', 'CITYUB'];
  static final jkSenders = ['JKBANK', 'J&K', 'JKB'];
  static final dhanlaxmiSenders = ['DHANBA', 'DHAN'];
  static final indianOverseasSenders = ['IOB', 'IOBA'];
  static final ucoSenders = ['UCO', 'UCOBNK'];
  static final centralSenders = ['CBIN', 'CENTRAL'];
  static final punjabSindSenders = ['PSB', 'PSBANK'];
  static final bomSenders = ['MAHB', 'BOM']; // Bank of Maharashtra
  static final rblSenders = ['RBL', 'RBLBNK', 'RATNAKAR'];
  static final idbiSenders = ['IDBIBK', 'IDBI'];

  // DLT Patterns for generic matching (e.g. BZ-AIRBNK)
  static final genericDltPatterns = [
    RegExp(r'^[A-Z]{2}-AIRBNK'),
    RegExp(r'^[A-Z]{2}-JIOPAY'),
    RegExp(r'^[A-Z]{2}-PAYTMB'),
    RegExp(r'^[A-Z]{2}-IPPB'),
    RegExp(r'^[A-Z]{2}-SCBL'),
    RegExp(r'^[A-Z]{2}-CITI'),
    RegExp(r'^[A-Z]{2}-HSBC'),
    RegExp(r'^[A-Z]{2}-DBS'),
    RegExp(r'^[A-Z]{2}-AUBANK'),
    RegExp(r'^[A-Z]{2}-RBL'),
    RegExp(r'^[A-Z]{2}-IDBIBK'),
  ];

  // =====================================
  // CLEANING PATTERNS
  // =====================================
  static final cleanTrailingParens = RegExp(r'\s*\(.*?\)\s*$');
  static final cleanRefSuffix = RegExp(r'\s+Ref\s+No.*', caseSensitive: false);
  static final cleanDateSuffix = RegExp(r'\s+on\s+\d{2}.*');
  static final cleanUpiSuffix = RegExp(r'\s+UPI.*', caseSensitive: false);
  static final cleanTimeSuffix = RegExp(r'\s+at\s+\d{2}:\d{2}.*');
  static final cleanPvtLtd = RegExp(
    r'(\s+PVT\.?\s*LTD\.?|\s+PRIVATE\s+LIMITED)$',
    caseSensitive: false,
  );
  static final cleanLtd = RegExp(
    r'(\s+LTD\.?|\s+LIMITED)$',
    caseSensitive: false,
  );

  // =====================================
  // SKIP PATTERNS (Non-transactions)
  // =====================================
  static final skipOTP = RegExp(
    r'otp|one\s*time\s*password|verification\s*code',
    caseSensitive: false,
  );
  static final skipPromo = RegExp(
    r'offer|discount|cashback\s+offer|win\s+|click\s+link|click\s+here|tap\s+here|show\s+that\s+you\s+care|enjoy\s+special\s+benefits|download|p\.paytm\.me|bit\.ly|http|https',
    caseSensitive: false,
  );
  static final skipMandate = RegExp(
    r'e-mandate|upi-mandate|mandate.*successfully\s+created',
    caseSensitive: false,
  );
  static final skipFutureDebit = RegExp(
    r'will\s+be\s+debited|mandate\s+set\s+for|upcoming.*mandate',
    caseSensitive: false,
  );
  static final skipBillAlert = RegExp(
    r'bill\s+alert|bill.*is\s+due\s+on',
    caseSensitive: false,
  );
  static final skipPaymentRequest = RegExp(
    r'has\s+requested|payment\s+request|collect\s+request',
    caseSensitive: false,
  );

  // =====================================
  // DATE & VALIDATION PATTERNS (New)
  // =====================================
  // Matches dd/mm/yyyy, dd-mm-yyyy, etc.
  static final dateGeneric = RegExp(r'\d{1,2}[/-]\d{1,2}[/-]\d{2,4}');
  static final dateYearFirst = RegExp(r'\d{4}[/-]\d{1,2}[/-]\d{1,2}');
  static final dateOn = RegExp(
    r'\bon\s+\d{1,2}[/-]\d{1,2}[/-]\d{2,4}',
    caseSensitive: false,
  );
  static final dateDated = RegExp(
    r'\bdated\s+\d{1,2}[/-]\d{1,2}[/-]\d{2,4}',
    caseSensitive: false,
  );

  // RRN (Reference Number) Patterns - to distinguish from accounts
  static final rrnPattern = RegExp(
    r'(?:RRN|Ref)\s*(?:No\.?)?\s*(\d{8,16})',
    caseSensitive: false,
  );

  // Year context - to distinguish year 2024 from account 2024
  static final yearContext = RegExp(
    r'(?:20[2-3][0-9])',
  ); // 2020-2039 provided as standalone
}
