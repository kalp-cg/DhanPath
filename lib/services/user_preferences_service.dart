import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/transaction_model.dart';
import 'budget_service.dart';
import 'database_helper.dart';
import 'smart_ledger_service.dart';

/// Stores user profile & currency preferences locally
class UserPreferencesService {
  static final UserPreferencesService _instance =
      UserPreferencesService._internal();
  factory UserPreferencesService() => _instance;
  UserPreferencesService._internal();

  static const String _nameKey = 'user_name';
  static const String _countryKey = 'user_country';
  static const String _currencyCodeKey = 'user_currency_code';
  static const String _currencySymbolKey = 'user_currency_symbol';
  static const String _onboardingCompleteKey = 'onboarding_complete';
  static const String _simpleModeKey = 'simple_mode';

  SharedPreferences? _prefs;

  Future<SharedPreferences> get _preferences async {
    _prefs ??= await SharedPreferences.getInstance();
    return _prefs!;
  }

  // ─── Onboarding Status ───

  Future<bool> isOnboardingComplete() async {
    final prefs = await _preferences;
    return prefs.getBool(_onboardingCompleteKey) ?? false;
  }

  Future<void> setOnboardingComplete(bool value) async {
    final prefs = await _preferences;
    await prefs.setBool(_onboardingCompleteKey, value);
  }

  // ─── Simple Mode ───

  Future<bool> isSimpleMode() async {
    final prefs = await _preferences;
    return prefs.getBool(_simpleModeKey) ?? false;
  }

  Future<void> setSimpleMode(bool value) async {
    final prefs = await _preferences;
    await prefs.setBool(_simpleModeKey, value);
  }

  // ─── User Name ───

  Future<String> getUserName() async {
    final prefs = await _preferences;
    return prefs.getString(_nameKey) ?? '';
  }

  Future<void> setUserName(String name) async {
    final prefs = await _preferences;
    await prefs.setString(_nameKey, name);
  }

  // ─── Country ───

  Future<String> getCountry() async {
    final prefs = await _preferences;
    return prefs.getString(_countryKey) ?? '';
  }

  Future<void> setCountry(String country) async {
    final prefs = await _preferences;
    await prefs.setString(_countryKey, country);
  }

  // ─── Currency ───

  Future<String> getCurrencyCode() async {
    final prefs = await _preferences;
    return prefs.getString(_currencyCodeKey) ?? 'INR';
  }

  Future<void> setCurrencyCode(String code) async {
    final prefs = await _preferences;
    await prefs.setString(_currencyCodeKey, code);
  }

  Future<String> getCurrencySymbol() async {
    final prefs = await _preferences;
    return prefs.getString(_currencySymbolKey) ?? '₹';
  }

  Future<void> setCurrencySymbol(String symbol) async {
    final prefs = await _preferences;
    await prefs.setString(_currencySymbolKey, symbol);
  }

  // ─── Save All at Once (onboarding) ───

  Future<void> saveOnboarding({
    required String name,
    required String country,
    required String currencyCode,
    required String currencySymbol,
  }) async {
    final prefs = await _preferences;
    await prefs.setString(_nameKey, name);
    await prefs.setString(_countryKey, country);
    await prefs.setString(_currencyCodeKey, currencyCode);
    await prefs.setString(_currencySymbolKey, currencySymbol);
    await prefs.setBool(_onboardingCompleteKey, true);
    // Update the static cache
    CurrencyHelper._cachedSymbol = currencySymbol;
  }
}

/// Static helper for quick currency symbol access throughout the app
/// Avoids async calls in UI widgets
class CurrencyHelper {
  static String _cachedSymbol = '₹';
  static String _cachedCode = 'INR';
  static String _cachedName = '';

  /// Must be called once at app startup (before any UI renders)
  static Future<void> initialize() async {
    final prefs = UserPreferencesService();
    _cachedSymbol = await prefs.getCurrencySymbol();
    _cachedCode = await prefs.getCurrencyCode();
    _cachedName = await prefs.getUserName();
  }

  /// Get the user's currency symbol (e.g. ₹, $, €, £)
  static String get symbol => _cachedSymbol;

  /// Get the user's currency code (e.g. INR, USD, EUR, GBP)
  static String get code => _cachedCode;

  /// Get user's display name
  static String get userName => _cachedName;

  /// Format amount with currency symbol
  static String format(double amount, {bool compact = false}) {
    if (compact) {
      if (amount.abs() >= 10000000) {
        return '$_cachedSymbol${(amount / 10000000).toStringAsFixed(1)}Cr';
      }
      if (amount.abs() >= 100000) {
        return '$_cachedSymbol${(amount / 100000).toStringAsFixed(1)}L';
      }
      if (amount.abs() >= 1000) {
        return '$_cachedSymbol${(amount / 1000).toStringAsFixed(1)}K';
      }
    }
    if (amount == amount.roundToDouble() && amount.abs() < 100000) {
      return '$_cachedSymbol${amount.toStringAsFixed(0)}';
    }
    return '$_cachedSymbol${amount.toStringAsFixed(2)}';
  }

  /// Just the symbol prefix for text fields
  static String get prefix => _cachedSymbol;
}

/// Comprehensive country/currency data
class CountryCurrency {
  final String country;
  final String code; // ISO 4217
  final String symbol;
  final String flag; // Emoji flag

  const CountryCurrency({
    required this.country,
    required this.code,
    required this.symbol,
    required this.flag,
  });

  /// All supported countries sorted alphabetically
  static const List<CountryCurrency> all = [
    CountryCurrency(
      country: 'Afghanistan',
      code: 'AFN',
      symbol: '؋',
      flag: '🇦🇫',
    ),
    CountryCurrency(country: 'Albania', code: 'ALL', symbol: 'L', flag: '🇦🇱'),
    CountryCurrency(
      country: 'Algeria',
      code: 'DZD',
      symbol: 'د.ج',
      flag: '🇩🇿',
    ),
    CountryCurrency(
      country: 'Argentina',
      code: 'ARS',
      symbol: '\$',
      flag: '🇦🇷',
    ),
    CountryCurrency(country: 'Armenia', code: 'AMD', symbol: '֏', flag: '🇦🇲'),
    CountryCurrency(
      country: 'Australia',
      code: 'AUD',
      symbol: 'A\$',
      flag: '🇦🇺',
    ),
    CountryCurrency(country: 'Austria', code: 'EUR', symbol: '€', flag: '🇦🇹'),
    CountryCurrency(
      country: 'Azerbaijan',
      code: 'AZN',
      symbol: '₼',
      flag: '🇦🇿',
    ),
    CountryCurrency(
      country: 'Bahrain',
      code: 'BHD',
      symbol: '.د.ب',
      flag: '🇧🇭',
    ),
    CountryCurrency(
      country: 'Bangladesh',
      code: 'BDT',
      symbol: '৳',
      flag: '🇧🇩',
    ),
    CountryCurrency(
      country: 'Belarus',
      code: 'BYN',
      symbol: 'Br',
      flag: '🇧🇾',
    ),
    CountryCurrency(country: 'Belgium', code: 'EUR', symbol: '€', flag: '🇧🇪'),
    CountryCurrency(
      country: 'Bhutan',
      code: 'BTN',
      symbol: 'Nu.',
      flag: '🇧🇹',
    ),
    CountryCurrency(
      country: 'Bolivia',
      code: 'BOB',
      symbol: 'Bs.',
      flag: '🇧🇴',
    ),
    CountryCurrency(country: 'Bosnia', code: 'BAM', symbol: 'KM', flag: '🇧🇦'),
    CountryCurrency(
      country: 'Brazil',
      code: 'BRL',
      symbol: 'R\$',
      flag: '🇧🇷',
    ),
    CountryCurrency(
      country: 'Brunei',
      code: 'BND',
      symbol: 'B\$',
      flag: '🇧🇳',
    ),
    CountryCurrency(
      country: 'Bulgaria',
      code: 'BGN',
      symbol: 'лв',
      flag: '🇧🇬',
    ),
    CountryCurrency(
      country: 'Cambodia',
      code: 'KHR',
      symbol: '៛',
      flag: '🇰🇭',
    ),
    CountryCurrency(
      country: 'Canada',
      code: 'CAD',
      symbol: 'C\$',
      flag: '🇨🇦',
    ),
    CountryCurrency(country: 'Chile', code: 'CLP', symbol: '\$', flag: '🇨🇱'),
    CountryCurrency(country: 'China', code: 'CNY', symbol: '¥', flag: '🇨🇳'),
    CountryCurrency(
      country: 'Colombia',
      code: 'COP',
      symbol: '\$',
      flag: '🇨🇴',
    ),
    CountryCurrency(
      country: 'Costa Rica',
      code: 'CRC',
      symbol: '₡',
      flag: '🇨🇷',
    ),
    CountryCurrency(country: 'Croatia', code: 'EUR', symbol: '€', flag: '🇭🇷'),
    CountryCurrency(
      country: 'Czech Republic',
      code: 'CZK',
      symbol: 'Kč',
      flag: '🇨🇿',
    ),
    CountryCurrency(
      country: 'Denmark',
      code: 'DKK',
      symbol: 'kr',
      flag: '🇩🇰',
    ),
    CountryCurrency(
      country: 'Dominican Republic',
      code: 'DOP',
      symbol: 'RD\$',
      flag: '🇩🇴',
    ),
    CountryCurrency(
      country: 'Ecuador',
      code: 'USD',
      symbol: '\$',
      flag: '🇪🇨',
    ),
    CountryCurrency(country: 'Egypt', code: 'EGP', symbol: 'E£', flag: '🇪🇬'),
    CountryCurrency(country: 'Estonia', code: 'EUR', symbol: '€', flag: '🇪🇪'),
    CountryCurrency(
      country: 'Ethiopia',
      code: 'ETB',
      symbol: 'Br',
      flag: '🇪🇹',
    ),
    CountryCurrency(country: 'Finland', code: 'EUR', symbol: '€', flag: '🇫🇮'),
    CountryCurrency(country: 'France', code: 'EUR', symbol: '€', flag: '🇫🇷'),
    CountryCurrency(country: 'Georgia', code: 'GEL', symbol: '₾', flag: '🇬🇪'),
    CountryCurrency(country: 'Germany', code: 'EUR', symbol: '€', flag: '🇩🇪'),
    CountryCurrency(country: 'Ghana', code: 'GHS', symbol: 'GH₵', flag: '🇬🇭'),
    CountryCurrency(country: 'Greece', code: 'EUR', symbol: '€', flag: '🇬🇷'),
    CountryCurrency(
      country: 'Guatemala',
      code: 'GTQ',
      symbol: 'Q',
      flag: '🇬🇹',
    ),
    CountryCurrency(
      country: 'Hong Kong',
      code: 'HKD',
      symbol: 'HK\$',
      flag: '🇭🇰',
    ),
    CountryCurrency(
      country: 'Hungary',
      code: 'HUF',
      symbol: 'Ft',
      flag: '🇭🇺',
    ),
    CountryCurrency(
      country: 'Iceland',
      code: 'ISK',
      symbol: 'kr',
      flag: '🇮🇸',
    ),
    CountryCurrency(country: 'India', code: 'INR', symbol: '₹', flag: '🇮🇳'),
    CountryCurrency(
      country: 'Indonesia',
      code: 'IDR',
      symbol: 'Rp',
      flag: '🇮🇩',
    ),
    CountryCurrency(country: 'Iran', code: 'IRR', symbol: '﷼', flag: '🇮🇷'),
    CountryCurrency(country: 'Iraq', code: 'IQD', symbol: 'ع.د', flag: '🇮🇶'),
    CountryCurrency(country: 'Ireland', code: 'EUR', symbol: '€', flag: '🇮🇪'),
    CountryCurrency(country: 'Israel', code: 'ILS', symbol: '₪', flag: '🇮🇱'),
    CountryCurrency(country: 'Italy', code: 'EUR', symbol: '€', flag: '🇮🇹'),
    CountryCurrency(
      country: 'Jamaica',
      code: 'JMD',
      symbol: 'J\$',
      flag: '🇯🇲',
    ),
    CountryCurrency(country: 'Japan', code: 'JPY', symbol: '¥', flag: '🇯🇵'),
    CountryCurrency(
      country: 'Jordan',
      code: 'JOD',
      symbol: 'د.ا',
      flag: '🇯🇴',
    ),
    CountryCurrency(
      country: 'Kazakhstan',
      code: 'KZT',
      symbol: '₸',
      flag: '🇰🇿',
    ),
    CountryCurrency(country: 'Kenya', code: 'KES', symbol: 'KSh', flag: '🇰🇪'),
    CountryCurrency(
      country: 'Kuwait',
      code: 'KWD',
      symbol: 'د.ك',
      flag: '🇰🇼',
    ),
    CountryCurrency(country: 'Laos', code: 'LAK', symbol: '₭', flag: '🇱🇦'),
    CountryCurrency(country: 'Latvia', code: 'EUR', symbol: '€', flag: '🇱🇻'),
    CountryCurrency(
      country: 'Lebanon',
      code: 'LBP',
      symbol: 'ل.ل',
      flag: '🇱🇧',
    ),
    CountryCurrency(
      country: 'Lithuania',
      code: 'EUR',
      symbol: '€',
      flag: '🇱🇹',
    ),
    CountryCurrency(
      country: 'Luxembourg',
      code: 'EUR',
      symbol: '€',
      flag: '🇱🇺',
    ),
    CountryCurrency(
      country: 'Malaysia',
      code: 'MYR',
      symbol: 'RM',
      flag: '🇲🇾',
    ),
    CountryCurrency(
      country: 'Maldives',
      code: 'MVR',
      symbol: 'Rf',
      flag: '🇲🇻',
    ),
    CountryCurrency(country: 'Malta', code: 'EUR', symbol: '€', flag: '🇲🇹'),
    CountryCurrency(country: 'Mexico', code: 'MXN', symbol: '\$', flag: '🇲🇽'),
    CountryCurrency(country: 'Moldova', code: 'MDL', symbol: 'L', flag: '🇲🇩'),
    CountryCurrency(
      country: 'Mongolia',
      code: 'MNT',
      symbol: '₮',
      flag: '🇲🇳',
    ),
    CountryCurrency(
      country: 'Morocco',
      code: 'MAD',
      symbol: 'د.م.',
      flag: '🇲🇦',
    ),
    CountryCurrency(country: 'Myanmar', code: 'MMK', symbol: 'K', flag: '🇲🇲'),
    CountryCurrency(country: 'Nepal', code: 'NPR', symbol: 'रू', flag: '🇳🇵'),
    CountryCurrency(
      country: 'Netherlands',
      code: 'EUR',
      symbol: '€',
      flag: '🇳🇱',
    ),
    CountryCurrency(
      country: 'New Zealand',
      code: 'NZD',
      symbol: 'NZ\$',
      flag: '🇳🇿',
    ),
    CountryCurrency(country: 'Nigeria', code: 'NGN', symbol: '₦', flag: '🇳🇬'),
    CountryCurrency(
      country: 'North Macedonia',
      code: 'MKD',
      symbol: 'ден',
      flag: '🇲🇰',
    ),
    CountryCurrency(country: 'Norway', code: 'NOK', symbol: 'kr', flag: '🇳🇴'),
    CountryCurrency(country: 'Oman', code: 'OMR', symbol: 'ر.ع.', flag: '🇴🇲'),
    CountryCurrency(
      country: 'Pakistan',
      code: 'PKR',
      symbol: '₨',
      flag: '🇵🇰',
    ),
    CountryCurrency(
      country: 'Panama',
      code: 'PAB',
      symbol: 'B/.',
      flag: '🇵🇦',
    ),
    CountryCurrency(
      country: 'Paraguay',
      code: 'PYG',
      symbol: '₲',
      flag: '🇵🇾',
    ),
    CountryCurrency(country: 'Peru', code: 'PEN', symbol: 'S/.', flag: '🇵🇪'),
    CountryCurrency(
      country: 'Philippines',
      code: 'PHP',
      symbol: '₱',
      flag: '🇵🇭',
    ),
    CountryCurrency(country: 'Poland', code: 'PLN', symbol: 'zł', flag: '🇵🇱'),
    CountryCurrency(
      country: 'Portugal',
      code: 'EUR',
      symbol: '€',
      flag: '🇵🇹',
    ),
    CountryCurrency(country: 'Qatar', code: 'QAR', symbol: 'ر.ق', flag: '🇶🇦'),
    CountryCurrency(
      country: 'Romania',
      code: 'RON',
      symbol: 'lei',
      flag: '🇷🇴',
    ),
    CountryCurrency(country: 'Russia', code: 'RUB', symbol: '₽', flag: '🇷🇺'),
    CountryCurrency(
      country: 'Rwanda',
      code: 'RWF',
      symbol: 'FRw',
      flag: '🇷🇼',
    ),
    CountryCurrency(
      country: 'Saudi Arabia',
      code: 'SAR',
      symbol: 'ر.س',
      flag: '🇸🇦',
    ),
    CountryCurrency(
      country: 'Serbia',
      code: 'RSD',
      symbol: 'дин.',
      flag: '🇷🇸',
    ),
    CountryCurrency(
      country: 'Singapore',
      code: 'SGD',
      symbol: 'S\$',
      flag: '🇸🇬',
    ),
    CountryCurrency(
      country: 'Slovakia',
      code: 'EUR',
      symbol: '€',
      flag: '🇸🇰',
    ),
    CountryCurrency(
      country: 'Slovenia',
      code: 'EUR',
      symbol: '€',
      flag: '🇸🇮',
    ),
    CountryCurrency(
      country: 'South Africa',
      code: 'ZAR',
      symbol: 'R',
      flag: '🇿🇦',
    ),
    CountryCurrency(
      country: 'South Korea',
      code: 'KRW',
      symbol: '₩',
      flag: '🇰🇷',
    ),
    CountryCurrency(country: 'Spain', code: 'EUR', symbol: '€', flag: '🇪🇸'),
    CountryCurrency(
      country: 'Sri Lanka',
      code: 'LKR',
      symbol: 'Rs',
      flag: '🇱🇰',
    ),
    CountryCurrency(country: 'Sweden', code: 'SEK', symbol: 'kr', flag: '🇸🇪'),
    CountryCurrency(
      country: 'Switzerland',
      code: 'CHF',
      symbol: 'CHF',
      flag: '🇨🇭',
    ),
    CountryCurrency(
      country: 'Taiwan',
      code: 'TWD',
      symbol: 'NT\$',
      flag: '🇹🇼',
    ),
    CountryCurrency(
      country: 'Tanzania',
      code: 'TZS',
      symbol: 'TSh',
      flag: '🇹🇿',
    ),
    CountryCurrency(
      country: 'Thailand',
      code: 'THB',
      symbol: '฿',
      flag: '🇹🇭',
    ),
    CountryCurrency(
      country: 'Tunisia',
      code: 'TND',
      symbol: 'د.ت',
      flag: '🇹🇳',
    ),
    CountryCurrency(country: 'Turkey', code: 'TRY', symbol: '₺', flag: '🇹🇷'),
    CountryCurrency(
      country: 'Uganda',
      code: 'UGX',
      symbol: 'USh',
      flag: '🇺🇬',
    ),
    CountryCurrency(country: 'Ukraine', code: 'UAH', symbol: '₴', flag: '🇺🇦'),
    CountryCurrency(
      country: 'United Arab Emirates',
      code: 'AED',
      symbol: 'د.إ',
      flag: '🇦🇪',
    ),
    CountryCurrency(
      country: 'United Kingdom',
      code: 'GBP',
      symbol: '£',
      flag: '🇬🇧',
    ),
    CountryCurrency(
      country: 'United States',
      code: 'USD',
      symbol: '\$',
      flag: '🇺🇸',
    ),
    CountryCurrency(
      country: 'Uruguay',
      code: 'UYU',
      symbol: '\$U',
      flag: '🇺🇾',
    ),
    CountryCurrency(
      country: 'Uzbekistan',
      code: 'UZS',
      symbol: "so'm",
      flag: '🇺🇿',
    ),
    CountryCurrency(
      country: 'Venezuela',
      code: 'VES',
      symbol: 'Bs.S',
      flag: '🇻🇪',
    ),
    CountryCurrency(country: 'Vietnam', code: 'VND', symbol: '₫', flag: '🇻🇳'),
    CountryCurrency(country: 'Zambia', code: 'ZMW', symbol: 'ZK', flag: '🇿🇲'),
    CountryCurrency(
      country: 'Zimbabwe',
      code: 'ZWL',
      symbol: 'Z\$',
      flag: '🇿🇼',
    ),
  ];
}

/// Parsed payload from `dhanpath://add?...` deep links or QS Tile launches.
class DeepLinkAddData {
  final double? amount;
  final String? merchant;
  final String? category;
  final TransactionType? type;
  final String? bank;
  final String? description;

  const DeepLinkAddData({
    this.amount,
    this.merchant,
    this.category,
    this.type,
    this.bank,
    this.description,
  });

  static DeepLinkAddData? tryParse(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme != 'dhanpath' || uri.host != 'add') {
      return null;
    }
    final qp = uri.queryParameters;
    final amtStr = qp['amount']?.trim();
    final parsedAmt = (amtStr != null && amtStr.isNotEmpty)
        ? double.tryParse(amtStr.replaceAll(',', ''))
        : null;
    final typeRaw = qp['type']?.trim().toLowerCase();
    TransactionType? txnType;
    if (typeRaw == 'income') {
      txnType = TransactionType.income;
    } else if (typeRaw == 'expense') {
      txnType = TransactionType.expense;
    }

    return DeepLinkAddData(
      amount: (parsedAmt != null && parsedAmt > 0) ? parsedAmt : null,
      merchant: qp['merchant']?.trim(),
      category: qp['category']?.trim(),
      type: txnType,
      bank: qp['bank']?.trim() ?? qp['mode']?.trim(),
      description: qp['note']?.trim() ?? qp['description']?.trim(),
    );
  }
}

/// Syncs lightweight summary payloads into SharedPreferences so Android Home
/// Screen AppWidgets render accurate Khadi data offline & respect privacy mode.
class WidgetBridge {
  static const _channel = MethodChannel('com.dhanpath.tracker/widgets');

  static String _fmtInr(double value) =>
      '₹${NumberFormat('#,##,##0', 'en_IN').format(value.round())}';

  static Future<void> notifyWidgets() async {
    try {
      await _channel.invokeMethod<bool>('refreshWidgets');
    } catch (_) {
      // Headless / test environments without Android channel safely ignore.
    }
  }

  static Future<void> syncFromDatabase({DateTime? now}) async {
    try {
      final refNow = now ?? DateTime.now();
      final prefs = await SharedPreferences.getInstance();
      final db = await DatabaseHelper.instance.database;

      final monthKey = DateFormat('yyyy-MM').format(refNow);
      final budgetSummary = await BudgetService().getTotalBudgetVsSpending(
        monthKey,
      );
      final budget = budgetSummary['budget'] ?? 0.0;
      final spent = budgetSummary['spent'] ?? 0.0;
      final safe = await BudgetService().calculateSafeToSpend(now: refNow);

      late final Map<String, dynamic> budgetPayload;
      if (budget > 0) {
        final left = (budget - spent);
        final pct = ((spent / budget) * 100).round().clamp(0, 100);
        budgetPayload = {
          'title': safe.hasConfiguredAccounts
              ? 'CYCLE BUDGET · SAFE ${_fmtInr(safe.safeToSpend)}'
              : 'CYCLE BUDGET',
          'headline': left >= 0
              ? '${_fmtInr(left)} left'
              : '${_fmtInr(left.abs())} over',
          'progress': pct,
          'subtitle': 'Spent ${_fmtInr(spent)} of ${_fmtInr(budget)}',
        };
      } else if (safe.hasConfiguredAccounts) {
        budgetPayload = {
          'title': 'SAFE-TO-SPEND',
          'headline': _fmtInr(safe.safeToSpend),
          'progress': 0,
          'subtitle':
              'Liquid ${_fmtInr(safe.liquidTotal)} · Dues ${_fmtInr(safe.unpaidCardDues + safe.upcomingBills)}',
        };
      } else {
        budgetPayload = {
          'title': 'CYCLE BUDGET · SAFE-TO-SPEND',
          'headline': 'No budget set',
          'progress': 0,
          'subtitle': 'Set monthly limits in Plan tab',
        };
      }
      await prefs.setString('widget_budget_payload', jsonEncode(budgetPayload));

      final bills = await db.query(
        'recurring_bills',
        where: 'is_active = 1',
        orderBy: 'day_of_month ASC',
      );
      final unpaidBills = bills.where((b) {
        final lp = b['last_paid'] as String?;
        final parsed = lp != null ? DateTime.tryParse(lp) : null;
        return !(parsed != null &&
            parsed.year == refNow.year &&
            parsed.month == refNow.month);
      }).toList();
      final billLines = unpaidBills
          .take(3)
          .map((b) {
            final name = (b['name'] ?? 'Bill').toString();
            final amt = (b['amount'] as num?)?.toDouble() ?? 0.0;
            final day = (b['day_of_month'] as num?)?.toInt() ?? 1;
            return '$name · Day $day · ${_fmtInr(amt)}';
          })
          .toList();
      await prefs.setString(
        'widget_bills_payload',
        jsonEncode({'count': unpaidBills.length, 'lines': billLines}),
      );

      final txns = await DatabaseHelper.instance.readAllTransactions();
      final recentLines = txns
          .where((t) => SmartLedgerService.countsInAnalytics(t))
          .take(3)
          .map((t) {
            final sign = t.type == TransactionType.income ? '+' : '-';
            final label = t.merchantName.isNotEmpty ? t.merchantName : t.category;
            return '$sign${_fmtInr(t.amount)} · $label';
          })
          .toList();
      await prefs.setString('widget_recent_payload', jsonEncode(recentLines));

      await notifyWidgets();
    } catch (_) {}
  }
}
