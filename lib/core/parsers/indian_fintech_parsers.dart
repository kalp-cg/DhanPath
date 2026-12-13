import '../../models/transaction_model.dart';
import 'bank_parser_base.dart';

/// Shared DLT/TRAI-aware sender token matcher.
/// Strips optional 2-letter DLT prefix (`XX-`) and trailing `-S`/`-T`/`-P`/`-G`.
bool _matchesSenderTokens(String sender, List<String> tokens) {
  final upper = sender.trim().toUpperCase();
  if (upper.isEmpty) return false;
  final stripped = upper
      .replaceFirst(RegExp(r'^[A-Z0-9]{2}-'), '')
      .replaceFirst(RegExp(r'-[STGP]$'), '');
  final compact = stripped.replaceAll(RegExp(r'[^A-Z0-9]'), '');

  for (final token in tokens) {
    final t = token.toUpperCase();
    if (stripped == t || compact == t) return true;
    if (t.length >= 5) {
      if (stripped.contains(t) || upper.contains(t)) return true;
    } else {
      // Short 3-4 letter codes (CUB, SCBL, KGB, DBS, SVC, SRC, JKB, DLB)
      if (stripped.startsWith(t) ||
          stripped.endsWith(t) ||
          RegExp('(?:^|[^A-Z0-9])$t(?:[^A-Z0-9]|\$)').hasMatch(upper)) {
        return true;
      }
    }
  }
  return false;
}

/// Parameterized clean base for Indian banks, SFBs, co-op banks, wallets, and
/// fintech cards so each brand avoids duplicated regex boilerplate.
class _FintechBankParser extends BankParser {
  final String _bankName;
  final List<String> _senderTokens;
  final bool _cardOnly;
  final bool _walletOrPrepaid;

  _FintechBankParser({
    required String bankName,
    required List<String> senderTokens,
    bool cardOnly = false,
    bool walletOrPrepaid = false,
  }) : _bankName = bankName,
       _senderTokens = senderTokens,
       _cardOnly = cardOnly,
       _walletOrPrepaid = walletOrPrepaid;

  @override
  String getBankName() => _bankName;

  @override
  bool canHandle(String sender) => _matchesSenderTokens(sender, _senderTokens);

  @override
  bool detectIsCard(String message) =>
      _cardOnly || super.detectIsCard(message);

  @override
  TransactionType? extractTransactionType(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('repayment') ||
        (lower.contains('bill payment') && !_walletOrPrepaid) ||
        lower.contains('payment received') ||
        lower.contains('reloaded') ||
        lower.contains('cashback credited') ||
        lower.contains('refund credited')) {
      return TransactionType.income;
    }
    if (_cardOnly) {
      if (lower.contains('credited') &&
          RegExp(r'credited\s+to\s+(?:your|ur|card)').hasMatch(lower)) {
        return TransactionType.income;
      }
      if (lower.contains('spent') ||
          lower.contains('charged') ||
          lower.contains('used') ||
          lower.contains('debited') ||
          lower.contains('paid') ||
          lower.contains('purchase') ||
          lower.contains('txn')) {
        return TransactionType.credit;
      }
    }
    if (_walletOrPrepaid) {
      if (lower.contains('added') ||
          lower.contains('loaded') ||
          lower.contains('reloaded') ||
          lower.contains('received')) {
        return TransactionType.income;
      }
    }
    return super.extractTransactionType(message);
  }

  @override
  String? extractMerchant(String message, String sender) {
    // Common fintech / modern card phrasing: "at SWIGGY on", "on AMAZON for", "to ZOMATO"
    final patterns = [
      RegExp(
        r'\bat\s+([A-Za-z0-9][A-Za-z0-9\s&\.\-_\/]{1,36}?)(?:\s+on\b|\s+for\b|\s+using\b|\s+via\b|\.|\s+Avl|\s+Ref|$)',
        caseSensitive: false,
      ),
      RegExp(
        r'\bpaid\s+(?:to\s+)?([A-Za-z0-9][A-Za-z0-9\s&\.\-_@]{1,36}?)(?:\s+via\b|\s+using\b|\s+on\b|\.|$)',
        caseSensitive: false,
      ),
      RegExp(
        r'\bfor\s+(?:purchase\s+at\s+)?([A-Za-z0-9][A-Za-z0-9\s&\.\-_]{1,36}?)(?:\s+on\b|\.|$)',
        caseSensitive: false,
      ),
    ];

    for (final p in patterns) {
      final m = p.firstMatch(message);
      if (m != null) {
        final raw = m.group(1)!.trim();
        final cleaned = cleanMerchantName(raw);
        if (cleaned.length >= 2 &&
            !RegExp(
              r'^(?:your|card|account|upi|rs|inr)\b',
              caseSensitive: false,
            ).hasMatch(cleaned)) {
          return cleaned;
        }
      }
    }
    return super.extractMerchant(message, sender);
  }

  @override
  String? extractAccountLast4(String message) {
    final extra = [
      RegExp(r'(?:card|cc|ac|a/c|wallet)\s*(?:ending\s*(?:in|with)?\s*)?(?:xx+|x+|\*+)?(\d{4})', caseSensitive: false),
      RegExp(r'\bending\s*(?:in|with)?\s*(\d{4})\b', caseSensitive: false),
    ];
    for (final p in extra) {
      final m = p.firstMatch(message);
      if (m != null) return m.group(1);
    }
    return super.extractAccountLast4(message);
  }
}

// ── Specialized Indian Fintech & Card Parsers ───────────────────────────

class JupiterParser extends _FintechBankParser {
  JupiterParser()
    : super(
        bankName: 'Jupiter',
        senderTokens: ['JUPITR', 'JUPITER', 'JUPBNK', 'JTEDGE'],
      );
}

class SliceParser extends _FintechBankParser {
  SliceParser()
    : super(
        bankName: 'Slice',
        senderTokens: ['SLICE', 'SLICEIT', 'SLICEPAY', 'SLICEBNK', 'SLICEC', 'SLCEIT', 'SLCBNK'],
        cardOnly: true,
      );

  @override
  bool detectIsCard(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('slice savings') || lower.contains('upi')) {
      return lower.contains('card');
    }
    return true;
  }

  @override
  TransactionType? extractTransactionType(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('slice account') || lower.contains('via upi')) {
      return lower.contains('credited') || lower.contains('received')
          ? TransactionType.income
          : TransactionType.expense;
    }
    return super.extractTransactionType(message);
  }
}

class CREDParser extends _FintechBankParser {
  CREDParser()
    : super(
        bankName: 'CRED',
        senderTokens: ['CRED', 'CREDPY', 'CREDCL', 'CREDIN'],
      );
}

class OneCardParser extends _FintechBankParser {
  OneCardParser()
    : super(
        bankName: 'OneCard',
        senderTokens: ['ONECARD', 'ONECDC', 'FPLONE'],
        cardOnly: true,
      );
}

class AmazonPayParser extends _FintechBankParser {
  AmazonPayParser()
    : super(
        bankName: 'Amazon Pay',
        senderTokens: ['AMAZON', 'AMZPAY', 'AMZIND', 'APAY', 'JUSPAY'],
        walletOrPrepaid: true,
      );

  @override
  TransactionType? extractTransactionType(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('credit card')) {
      if (lower.contains('credited') || lower.contains('payment received')) {
        return TransactionType.income;
      }
      return TransactionType.credit;
    }
    return super.extractTransactionType(message);
  }
}

class LazyPayParser extends _FintechBankParser {
  LazyPayParser()
    : super(
        bankName: 'LazyPay',
        senderTokens: ['LAZYPAY', 'LZYPAY'],
        cardOnly: true,
      );
}

class CashfreeParser extends _FintechBankParser {
  CashfreeParser()
    : super(
        bankName: 'Cashfree',
        senderTokens: ['CASHFR', 'CSHFRE'],
      );
}

class PayZappParser extends _FintechBankParser {
  PayZappParser()
    : super(
        bankName: 'PayZapp Wallet',
        senderTokens: ['PAYZAP', 'HDFCPZ'],
        walletOrPrepaid: true,
      );
}

class PhonePeWalletParser extends _FintechBankParser {
  PhonePeWalletParser()
    : super(
        bankName: 'PhonePe Wallet',
        senderTokens: ['PHNEPE', 'PHONEPE', 'PHONPE', 'PPEWAL'],
        walletOrPrepaid: true,
      );
}

class JioPayParser extends _FintechBankParser {
  JioPayParser()
    : super(
        bankName: 'JioPay',
        senderTokens: ['JIOPAY'],
        walletOrPrepaid: true,
      );
}

class JioPaymentsBankParser extends _FintechBankParser {
  JioPaymentsBankParser()
    : super(
        bankName: 'Jio Payments Bank',
        senderTokens: ['JIOBNK', 'JIOPBN'],
      );
}

class NSDLPBParser extends _FintechBankParser {
  NSDLPBParser()
    : super(
        bankName: 'NSDL Payments Bank',
        senderTokens: ['NSDLPB', 'NSDLBK', 'JIFY'],
      );
}

class AmexIndiaParser extends _FintechBankParser {
  AmexIndiaParser()
    : super(
        bankName: 'American Express',
        senderTokens: ['AMEX', 'AMEXEP', 'AMEXIN'],
        cardOnly: true,
      );
}

class PluxeeParser extends _FintechBankParser {
  PluxeeParser()
    : super(
        bankName: 'Pluxee',
        senderTokens: ['PLUXEE', 'SODEXO'],
        walletOrPrepaid: true,
      );

  @override
  bool detectIsCard(String message) => true;

  @override
  TransactionType? extractTransactionType(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('credited') ||
        lower.contains('loaded') ||
        lower.contains('reloaded')) {
      return TransactionType.income;
    }
    return TransactionType.expense;
  }
}

// ── Foreign / Small Finance / Regional / Co-op / Post / Mutual Funds ─────

class StandardCharteredParser extends _FintechBankParser {
  StandardCharteredParser()
    : super(
        bankName: 'Standard Chartered Bank',
        senderTokens: ['SCBEST', 'SCBL', 'SCBANK', 'STANCB'],
      );
}

class DBSBankParser extends _FintechBankParser {
  DBSBankParser()
    : super(
        bankName: 'DBS Bank',
        senderTokens: ['DBSBNK', 'DBSDIG', 'DBSSG', 'DBS'],
      );
}

class EquitasBankParser extends _FintechBankParser {
  EquitasBankParser()
    : super(
        bankName: 'Equitas Small Finance Bank',
        senderTokens: ['EQUITAS', 'EQITAS', 'EQUTAS'],
      );
}

class JanaBankParser extends _FintechBankParser {
  JanaBankParser()
    : super(
        bankName: 'Jana Small Finance Bank',
        senderTokens: ['JANABK', 'JANASF', 'JSFB'],
      );
}

class SuryodayBankParser extends _FintechBankParser {
  SuryodayBankParser()
    : super(
        bankName: 'Suryoday Small Finance Bank',
        senderTokens: ['SURYOD', 'SSFB', 'SURYDY'],
      );
}

class UtkarshBankParser extends _FintechBankParser {
  UtkarshBankParser()
    : super(
        bankName: 'Utkarsh Bank',
        senderTokens: ['UTKRSH', 'UTKARSH', 'UTKBNK'],
      );
}

class CityUnionBankParser extends _FintechBankParser {
  CityUnionBankParser()
    : super(
        bankName: 'City Union Bank',
        senderTokens: ['CUB', 'CITYUB', 'CUBBNK'],
      );
}

class DhanlaxmiBankParser extends _FintechBankParser {
  DhanlaxmiBankParser()
    : super(
        bankName: 'Dhanlaxmi Bank',
        senderTokens: ['DHANBA', 'DHANLX', 'DLB'],
      );
}

class JKBankParser extends _FintechBankParser {
  JKBankParser()
    : super(
        bankName: 'JK Bank',
        senderTokens: ['JKBANK', 'JKBMPL', 'JKBSMS', 'JKB'],
      );
}

class KeralaGraminBankParser extends _FintechBankParser {
  KeralaGraminBankParser()
    : super(
        bankName: 'Kerala Gramin Bank',
        senderTokens: ['KGBANK', 'KLRGB', 'KGB'],
      );
}

class KeralaBankParser extends _FintechBankParser {
  KeralaBankParser()
    : super(
        bankName: 'Kerala Bank',
        senderTokens: ['KERBNK', 'KERALA', 'KELBNK'],
      );
}

class SVCBankParser extends _FintechBankParser {
  SVCBankParser()
    : super(
        bankName: 'SVC Co-operative Bank',
        senderTokens: ['SVCBNK', 'SVCB', 'SVC'],
      );
}

class SaraswatBankParser extends _FintechBankParser {
  SaraswatBankParser()
    : super(
        bankName: 'Saraswat Bank',
        senderTokens: ['SARASWAT', 'SARBNK', 'SRSWAT', 'SRCBNK', 'SRC'],
      );
}

class GreaterBankParser extends _FintechBankParser {
  GreaterBankParser()
    : super(
        bankName: 'Greater Bank',
        senderTokens: ['GRTBNK', 'GREATE', 'GRBANK'],
      );
}

class IndiaPostParser extends _FintechBankParser {
  IndiaPostParser()
    : super(
        bankName: 'Department of Post',
        senderTokens: ['DOPBNK', 'INDPST', 'POSB'],
      );
}

class _MutualFundParser extends _FintechBankParser {
  _MutualFundParser({
    required super.bankName,
    required super.senderTokens,
  });

  @override
  bool isTransactionMessage(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('nav ') &&
        !lower.contains('allotted') &&
        !lower.contains('purchased') &&
        !lower.contains('debited') &&
        !lower.contains('redeemed') &&
        !lower.contains('credited')) {
      return false;
    }
    if (lower.contains('allotted') || lower.contains('redeemed')) {
      return true;
    }
    return super.isTransactionMessage(message);
  }

  @override
  TransactionType? extractTransactionType(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('redeemed') || lower.contains('dividend')) {
      return TransactionType.income;
    }
    if (lower.contains('sip') ||
        lower.contains('allotted') ||
        lower.contains('purchase') ||
        lower.contains('invest')) {
      return TransactionType.investment;
    }
    return super.extractTransactionType(message);
  }

  @override
  String? extractMerchant(String message, String sender) {
    final folioMatch = RegExp(
      r'(?:in|scheme|fund)\s+([A-Za-z0-9\s\-&]{4,40}?)(?:\s+(?:folio|nav|units|on|at|for)|\.|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (folioMatch != null) {
      return cleanMerchantName(folioMatch.group(1)!);
    }
    return getBankName();
  }
}

class HDFCMFParser extends _MutualFundParser {
  HDFCMFParser()
    : super(
        bankName: 'HDFC Mutual Fund',
        senderTokens: ['HDFCMF', 'HDFCAM'],
      );
}

class NaviMFParser extends _MutualFundParser {
  NaviMFParser()
    : super(
        bankName: 'Navi Mutual Fund',
        senderTokens: ['NAVIMF', 'NAVAMC'],
      );
}
