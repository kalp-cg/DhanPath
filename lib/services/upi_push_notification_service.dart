import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/transaction_model.dart';
import 'database_helper.dart';
import '../providers/transaction_provider.dart';
import 'smart_notification_engine.dart';
import 'rule_service.dart';
import 'duplicate_detector.dart';
import 'delivery_status.dart';
import 'sms_service.dart';
import '../core/categories.dart';
import '../core/promo_detector.dart';
import '../core/trusted_payment_apps.dart';

class UpiPushNotificationService {
  static final UpiPushNotificationService _instance = UpiPushNotificationService._internal();
  factory UpiPushNotificationService() => _instance;
  UpiPushNotificationService._internal();

  static const MethodChannel _channel = MethodChannel('com.dhanpath.tracker/push_notifications');

  bool _isInitialized = false;
  TransactionProvider? _transactionProvider;

  void setProvider(TransactionProvider provider) {
    _transactionProvider = provider;
  }

  void initialize() {
    if (_isInitialized) return;
    _isInitialized = true;

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onNotificationReceived') {
        // The item waits in the native queue; this is only a nudge.
        await drainPendingNotifications();
      }
    });

    // Drain any notifications queued while app was in background or closed
    drainPendingNotifications();
  }

  /// Tells the headless Android engine (BackgroundIngest) it can shut down.
  Future<void> finishBackgroundSync() async {
    try {
      await _channel.invokeMethod('finishBackgroundPushSync');
    } catch (_) {}
  }

  /// Returns true when Android allows unrestricted background execution for DhanPath.
  Future<bool> isBatteryOptimizationIgnored() async {
    try {
      final ignored = await _channel.invokeMethod<bool>(
        'isBatteryOptimizationIgnored',
      );
      return ignored ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Opens App Info so users on aggressive OEM ROMs can allow Unrestricted battery.
  Future<void> openBatterySettings() async {
    try {
      await _channel.invokeMethod('openAppBatterySettings');
    } catch (e) {
      debugPrint('Error opening app battery settings: $e');
    }
  }

  /// Check if notification listener permission is granted
  Future<bool> isPermissionGranted() async {
    try {
      final granted = await _channel.invokeMethod<bool>('isPermissionGranted');
      return granted ?? false;
    } catch (e) {
      debugPrint('Error checking notification permission: $e');
      return false;
    }
  }

  /// Open Android Notification Access Settings screen
  Future<void> requestPermission() async {
    try {
      await _channel.invokeMethod('requestPermission');
    } catch (e) {
      debugPrint('Error requesting notification permission: $e');
    }
  }

  /// Saves everything captured natively: payment-app alerts and bank SMS that
  /// arrived while DhanPath was closed, in the background or just now.
  /// Returns how many became transactions.
  Future<int> drainPendingNotifications() async {
    final List<Map>? items;
    try {
      items = await _channel.invokeListMethod<Map>('drainPendingNotifications');
    } catch (e) {
      debugPrint('Error draining pending notifications: $e');
      return 0;
    }
    if (items == null || items.isEmpty) return 0;

    var added = 0;
    for (final raw in items) {
      final data = Map<String, dynamic>.from(raw);
      try {
        final saved = data['kind'] == 'sms'
            ? await processIncomingSms(
                sender: data['sender'] as String? ?? '',
                body: data['body'] as String? ?? '',
                receivedAtMs: data['postTime'] as int? ??
                    DateTime.now().millisecondsSinceEpoch,
              )
            : await processNotification(data, reloadProvider: false);
        if (saved) added++;
        // Only now may the native queue forget it. One that threw stays
        // queued and is tried again with the next message or app start.
        await _channel.invokeMethod('ackPendingNotifications', [data['id']]);
      } catch (e) {
        debugPrint('Captured item kept for retry: $e');
      }
    }
    if (added > 0) await _transactionProvider?.loadTransactions();
    return added;
  }

  /// What on this phone could stop an alert. Null when Android does not answer.
  Future<DeliveryStatus?> deliveryStatus() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'getDeliveryStatus',
      );
      return raw == null ? null : DeliveryStatus.fromMap(raw);
    } catch (e) {
      debugPrint('Delivery status unavailable: $e');
      return null;
    }
  }

  Future<void> openNotificationSettings() =>
      _channel.invokeMethod('openNotificationSettings');

  Future<void> openAutostartSettings() =>
      _channel.invokeMethod('openAutostartSettings');

  /// Fetch in-memory diagnostic logs of recently intercepted notifications
  Future<List<Map<String, dynamic>>> getDiagnosticLogs() async {
    try {
      final rawList = await _channel.invokeListMethod<Map>('getDiagnosticLogs');
      if (rawList == null) return [];
      return rawList.map((m) => Map<String, dynamic>.from(m)).toList();
    } catch (e) {
      debugPrint('Error fetching diagnostic logs: $e');
      return [];
    }
  }

  /// Pull all active bank/UPI notifications sitting in the notification center
  Future<int> syncActiveNotifications() async {
    try {
      final hasPermission = await isPermissionGranted();
      if (!hasPermission) {
        debugPrint('Cannot sync notifications: Notification Access permission not granted.');
        return 0;
      }

      int newCount = await drainPendingNotifications();
      int activeAdded = 0;

      final rawList = await _channel.invokeListMethod<Map>('syncActiveNotifications');
      if (rawList != null && rawList.isNotEmpty) {
        for (final raw in rawList) {
          final data = Map<String, dynamic>.from(raw);
          final added = await processNotification(data, reloadProvider: false);
          if (added) activeAdded++;
        }
      }

      if (activeAdded > 0 && _transactionProvider != null) {
        await _transactionProvider!.loadTransactions();
      }

      return newCount + activeAdded;
    } catch (e) {
      debugPrint('Error syncing active notifications: $e');
      return 0;
    }
  }

  /// Process a single notification data map, applying dedup and user rules.
  Future<bool> processNotification(
    Map<String, dynamic> data, {
    bool reloadProvider = true,
    Future<void> Function(Transaction saved)? onTransactionSaved,
  }) async {
    final pkg = data['package'] as String? ?? '';
    final title = data['title'] as String? ?? '';
    final text = data['text'] as String? ?? '';
    final postTime =
        data['postTime'] as int? ?? DateTime.now().millisecondsSinceEpoch;

    final parsed = parseNotification(
      pkg: pkg,
      title: title,
      text: text,
      timestamp: postTime,
    );

    if (parsed == null) {
      debugPrint(
        'Notification filtered or not parsed: pkg=$pkg title="$title" text="$text"',
      );
      return false;
    }

    // Time-based dedup against SQLite database (±15 minute window)
    final db = await DatabaseHelper.instance.database;
    final txnDate = parsed.date;
    final from = txnDate.subtract(const Duration(minutes: 15)).toIso8601String();
    final to = txnDate.add(const Duration(minutes: 15)).toIso8601String();
    final typeStr = parsed.type.name;

    final existing = await db.query(
      'transactions',
      where:
          'amount = ? AND type = ? AND date BETWEEN ? AND ? AND is_deleted = 0',
      columns: ['date', 'reference'],
      whereArgs: [parsed.amount, typeStr, from, to],
    );

    if (DuplicateDetector.matchesAny(
      reference: parsed.reference,
      date: parsed.date,
      candidates: existing,
    )) {
      debugPrint(
        'Duplicate push notification skipped: ₹${parsed.amount} to ${parsed.merchantName}',
      );
      return false;
    }

    final body = await DuplicateDetector.storableBody(
      db,
      body: parsed.smsBody ?? '$title $text',
      date: parsed.date,
    );
    if (body == null) return false;

    // Apply automation rules (including blocking rules) & save transaction
    final eval = await RuleService().evaluateTransaction(
      parsed.copyWith(smsBody: body),
      allowBlock: true,
      resolveCategory: true,
    );
    if (eval.isBlocked) {
      debugPrint(
        'Blocked push transaction by rule "${eval.blockedByRule?.name}": '
        '₹${parsed.amount} to ${parsed.merchantName}',
      );
      return false;
    }
    final processed = eval.transaction;
    final txnId = await DatabaseHelper.instance.create(processed);
    await RuleService().persistPostSaveEffects(txnId, eval);
    debugPrint(
      'Ingested Financial Push: ₹${processed.amount} to ${processed.merchantName} via ${processed.bankName}',
    );

    // Fire out-of-app notification with rule-applied merchant/category
    try {
      if (onTransactionSaved != null) {
        await onTransactionSaved(processed);
      } else {
        await SmartNotificationEngine().onNewTransaction(
          amount: processed.amount,
          merchant: processed.merchantName,
          type: processed.type.name,
          category: processed.category,
          bankName: processed.bankName,
          transactionId: txnId,
        );
      }
    } catch (e) {
      debugPrint('Error triggering notification for push: $e');
    }

    if (reloadProvider && _transactionProvider != null) {
      await _transactionProvider!.loadTransactions();
    }
    return true;
  }

  /// Universal parsing logic for Indian UPI & Bank Push Notifications
  /// Covers Navi, FamPay, SBI, GPay, PhonePe, Paytm, CRED, Jupiter, Slice, BHIM, etc.
  static Transaction? parseNotification({
    required String pkg,
    required String title,
    required String text,
    required int timestamp,
  }) {
    // Only payment and bank apps. Anything else (shopping, games, chat, a
    // spoofing app) can print "₹5,000 credited" without money moving.
    if (!TrustedPaymentApps.isTrusted(pkg)) return null;

    final combined = '$title $text';
    final lower = combined.toLowerCase();

    // 1. Filter out adverts and non-transaction alerts. Verbs are matched as
    // whole words: "prepaid recharge" used to pass as "paid".
    if (PromoDetector.isPromotional(combined)) return null;
    // Failed, requested, pending and upcoming payments: no money moved.
    if (PromoDetector.isNotMoved(combined)) return null;
    // Require proof of a completed payment, not just an amount.
    if (!PromoDetector.hasCompletedVerb(combined) &&
        !RegExp(r'\b(?:added\s+to|successful(?:ly)?|deposited)\b').hasMatch(lower)) {
      return null;
    }
    if (RegExp(r'\b(?:otp|verification code|loan approval)\b').hasMatch(lower)) {
      return null;
    }
    if (RegExp(r'\breminder\b').hasMatch(lower) &&
        !PromoDetector.hasCompletedVerb(combined)) {
      return null;
    }

    // 2. Extract Amount
    // Prioritize explicit currency symbols (₹, Rs, INR) to avoid matching account numbers (e.g. A/c ending 1234 debited by Rs.50)
    final currencyRegex = RegExp(
      r'(?:₹|rs\.?|inr)\s*([0-9]+(?:,[0-9]+)*(?:\.[0-9]{1,2})?)|([0-9]+(?:,[0-9]+)*(?:\.[0-9]{1,2})?)\s*(?:rupees?|rs\.?|inr|₹)',
      caseSensitive: false,
    );

    var match = currencyRegex.firstMatch(combined);

    // Fallback 1: match "paid 100", "sent 100", "debited 100", "payment of 100", etc.
    if (match == null) {
      final verbRegex = RegExp(
        r'(?:paid|sent|payment\s+of|transfer\s+of|debited\s*(?:by|for|of)?|credited\s*(?:by|with)?|money\s+added|added)\s+([0-9]+(?:,[0-9]+)*(?:\.[0-9]{1,2})?)',
        caseSensitive: false,
      );
      match = verbRegex.firstMatch(combined);
    }

    // Fallback 2: match "100 paid", "100 sent", "100 debited", "100 rupees", etc.
    if (match == null) {
      final reverseVerbRegex = RegExp(
        r'([0-9]+(?:,[0-9]+)*(?:\.[0-9]{1,2})?)\s*(?:rupees?|rupaye?|rs\.?|inr|₹|debited|credited|paid|sent|transfer)',
        caseSensitive: false,
      );
      match = reverseVerbRegex.firstMatch(combined);
    }

    if (match == null) return null;

    final rawAmount = (match.group(1) ?? match.group(2) ?? '').replaceAll(',', '');
    final amount = double.tryParse(rawAmount);
    if (amount == null || amount <= 0) return null;

    // 3. Determine Type (Expense vs Income)
    final isIncome = lower.contains('received') ||
        lower.contains('credited') ||
        lower.contains('deposited') ||
        lower.contains('added to') ||
        lower.contains('money added') ||
        lower.contains('received from') ||
        lower.contains('prapt');
    final type = isIncome ? TransactionType.income : TransactionType.expense;

    // 4. Extract Merchant / Recipient
    String merchant = '';

    // Check title first: e.g. "Paid ₹100 to FamPay" or "Payment to FamPay"
    final titleToMatch = RegExp(
      r'(?:to|towards|at|for)\s+([^,\.\n]+)',
      caseSensitive: false,
    ).firstMatch(title);
    if (titleToMatch != null) {
      merchant = titleToMatch.group(1)?.trim() ?? '';
    }

    // Check text for: "to <Recipient>" e.g. "Paid ₹100 using SBI A/c XX1234 to FamPay"
    if (merchant.isEmpty) {
      final textToMatch = RegExp(
        r"""(?:transfer\s+to|to|towards|at)\s+([A-Za-z0-9\s&'\-_]{2,30}?)(?:\s+(?:using|via|on|ref|from|with|for)|[\.\n]|$)""",
        caseSensitive: false,
      ).firstMatch(text);
      if (textToMatch != null) {
        merchant = textToMatch.group(1)?.trim() ?? '';
      }
    }

    // Look for "from <Sender>" if income
    if (merchant.isEmpty && isIncome) {
      final fromMatch = RegExp(
        r"""(?:from)\s+([A-Za-z0-9\s&'\-_]{2,30}?)(?:\s+(?:using|via|on|ref|with|to)|[\.\n]|$)""",
        caseSensitive: false,
      ).firstMatch(combined);
      if (fromMatch != null) {
        merchant = fromMatch.group(1)?.trim() ?? '';
      }
    }

    // Look for "added to <Account>" if added
    if (merchant.isEmpty && lower.contains('added to')) {
      final addedMatch = RegExp(
        r"""(?:added\s+to)\s+([A-Za-z0-9\s&'\-_]{2,30}?)""",
        caseSensitive: false,
      ).firstMatch(combined);
      if (addedMatch != null) {
        merchant = addedMatch.group(1)?.trim() ?? '';
      }
    }

    // Fallbacks
    if (merchant.isEmpty) {
      if (lower.contains('fampay') || lower.contains('fam')) {
        merchant = 'FamPay';
      } else if (lower.contains('navi')) {
        merchant = 'Navi';
      } else if (lower.contains('sbi')) {
        merchant = 'SBI Transfer';
      } else {
        merchant = isIncome ? 'UPI Credit' : 'UPI Payment';
      }
    }

    merchant = _cleanMerchantName(merchant);

    // 5. Bank / App Name Mapping
    final bankName = _mapPackageToBankName(pkg, combined);

    // 6. Category mapping
    final category = _categorizePush(merchant, combined, isIncome);

    return Transaction(
      id: null,
      amount: amount,
      merchantName: merchant,
      category: category,
      type: type,
      date: DateTime.fromMillisecondsSinceEpoch(timestamp),
      bankName: bankName,
      reference: DuplicateDetector.pushReference,
      smsBody: combined,
    );
  }

  static String _cleanMerchantName(String name) {
    var clean = name.trim();
    clean = clean.replaceAll(RegExp(r'\s+'), ' ');
    clean = clean.replaceAll(RegExp(r'[\.,\-]+$'), '');
    if (clean.length > 25) {
      clean = clean.substring(0, 25);
    }
    return clean;
  }

  static String _mapPackageToBankName(String pkg, String content) {
    final lowerPkg = pkg.toLowerCase();
    final lower = content.toLowerCase();

    if (lowerPkg.contains('navi') || lower.contains('navi')) return 'Navi UPI';
    if (lowerPkg.contains('fam') || lower.contains('fampay')) return 'FamPay';
    if (lowerPkg.contains('sbi') || lower.contains('sbi') || lower.contains('state bank')) return 'SBI UPI';
    if (lowerPkg.contains('hdfc') || lower.contains('hdfc')) return 'HDFC UPI';
    if (lowerPkg.contains('icici') || lower.contains('icici')) return 'ICICI UPI';
    if (lowerPkg.contains('axis') || lower.contains('axis')) return 'Axis UPI';
    if (lowerPkg.contains('kotak') || lower.contains('kotak')) return 'Kotak UPI';
    if (lowerPkg.contains('jupiter') || lower.contains('jupiter')) return 'Jupiter UPI';
    if (lowerPkg.contains('slice') || lower.contains('slice')) return 'Slice UPI';
    if (lowerPkg.contains('fi.money') || lower.contains('fi money')) return 'Fi Money';

    switch (pkg) {
      case 'com.google.android.apps.nbu.paisa.user':
        return 'Google Pay';
      case 'com.phonepe.app':
        return 'PhonePe';
      case 'net.one97.paytm':
        return 'Paytm';
      case 'in.org.npci.upiapp':
        return 'BHIM UPI';
      case 'com.sbi.lotusintouch':
        return 'YONO SBI';
      case 'com.csam.icici.bank.imobile':
        return 'ICICI Bank';
      case 'com.axis.mobile':
        return 'Axis Bank';
      case 'com.dreamplug.androidapp':
        return 'CRED';
      default:
        return 'UPI';
    }
  }

  static String _categorizePush(String merchant, String text, bool isIncome) {
    if (isIncome) return Categories.income;
    return Categories.fromMerchant(merchant) ??
        Categories.fromMerchant(text) ??
        Categories.uncategorized;
  }

}
