/// Apps whose notifications may become transactions.
///
/// This is an allowlist on purpose. Any installed app can post a notification
/// that says "₹5,000 credited", so reading every app (the old blocklist) put
/// shopping deals, game rewards and spoofed alerts into the ledger. Only
/// payment and bank apps are trusted; bank SMS still arrive via the SMS path.
///
/// Keep in sync with TRUSTED_PACKAGES / TRUSTED_PREFIXES in
/// android/app/src/main/kotlin/com/dhanpath/tracker/PushNotificationInterceptorService.kt
/// (test/services/notification_source_filter_test.dart checks this).
class TrustedPaymentApps {
  static const Map<String, String> packages = {
    // UPI and wallets
    'com.google.android.apps.nbu.paisa.user': 'Google Pay',
    'com.phonepe.app': 'PhonePe',
    'net.one97.paytm': 'Paytm',
    'in.org.npci.upiapp': 'BHIM UPI',
    'com.dreamplug.androidapp': 'CRED',
    'com.mobikwik_new': 'MobiKwik',
    'com.freecharge.android': 'Freecharge',
    'com.fampay.in': 'FamPay',
    'com.naviapp': 'Navi UPI',
    'money.super.payments': 'super.money',
    'com.epifi.paisa': 'Fi Money',
    'money.jupiter': 'Jupiter',
    'indwin.c3.shareapp': 'Slice',
    'com.enstage.wibmo.hdfc': 'PayZapp',
    // Bank apps
    'com.sbi.lotusintouch': 'YONO SBI',
    'com.sbi.SBIFreedomPlus': 'YONO Lite SBI',
    'com.sbi.upi': 'BHIM SBI Pay',
    'com.snapwork.hdfc': 'HDFC Bank',
    'com.csam.icici.bank.imobile': 'ICICI Bank',
    'com.axis.mobile': 'Axis Bank',
    'com.msf.kbank.mobile': 'Kotak Bank',
    'com.bankofbaroda.mconnect': 'Bank of Baroda',
    'com.canarabank.mobility': 'Canara Bank',
    'com.idfcfirstbank.optimus': 'IDFC FIRST Bank',
  };

  /// Publisher namespaces with several apps (Navi ships its UPI module
  /// separately). Each ends with a dot so "com.navigation" never matches.
  static const List<String> prefixes = ['com.navi.', 'com.sbi.'];

  static bool isTrusted(String pkg) =>
      packages.containsKey(pkg) || prefixes.any(pkg.startsWith);

  static String? appName(String pkg) => packages[pkg];
}
