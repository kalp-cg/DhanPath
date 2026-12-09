import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/foundation.dart';
import 'dart:async';
import 'dart:ui' show DartPluginRegistrant;
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import 'core/utils/release_logging.dart';
import 'theme/app_theme.dart';
import 'providers/transaction_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/savings_goals_provider.dart';
import 'providers/recurring_bills_provider.dart';
import 'screens/home_screen.dart';
import 'screens/transactions_screen.dart';
import 'screens/plan_hub_screen.dart';
import 'screens/reports_screen.dart';
// Original missing imports end here
import 'screens/app_lock_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/recurring_bills_screen.dart';
import 'screens/awaaz_screen.dart';
import 'screens/daily_boss_wrap_up_screen.dart';
import 'screens/split_bills_screen.dart';
import 'screens/add_transaction_screen.dart';
import 'services/backup_service.dart';
import 'services/privacy_service.dart';
import 'services/screen_privacy.dart';
import 'services/secure_storage_service.dart';
import 'services/notification_service.dart';
import 'services/smart_notification_engine.dart';
import 'services/user_preferences_service.dart';
import 'services/general_voice_service.dart';
import 'services/upi_push_notification_service.dart';
import 'services/pro_purchase_service.dart';
import 'widgets/voice_logger_sheet.dart';
import 'widgets/bottom_nav_bar.dart';

/// Background entrypoint launched by [PushNotificationInterceptorService] when a
/// UPI/bank push notification arrives while DhanPath is closed or backgrounded.
@pragma('vm:entry-point')
Future<void> backgroundPushEntrypoint() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  silenceLogsInRelease();
  try {
    tz.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
  } catch (_) {}
  try {
    await NotificationService().initialize();
    await UpiPushNotificationService().drainPendingNotifications();
  } catch (e) {
    debugPrint('Background push sync error: $e');
  } finally {
    await UpiPushNotificationService().finishBackgroundSync();
  }
}

void main() async {
  // Global error handler — catches all uncaught async + sync errors
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      silenceLogsInRelease();

      GoogleFonts.config.allowRuntimeFetching = false;
      unawaited(ProPurchaseService.instance.initialize());
      // Remove plaintext exports and statement copies left from earlier runs.
      unawaited(PrivacyService.sweepTemporaryFiles());

      // Catch Flutter framework errors
      FlutterError.onError = (FlutterErrorDetails details) {
        FlutterError.presentError(details);
        debugPrint('\n\u274c FLUTTER ERROR: ${details.exception}');
        debugPrint('${details.stack}');
      };

      // Catch platform errors
      PlatformDispatcher.instance.onError = (error, stack) {
        debugPrint('\n\u274c PLATFORM ERROR: $error');
        debugPrint('$stack');
        return true;
      };

      // Performance: Enable GPU rendering optimizations
      debugProfileBuildsEnabled = false;
      debugProfilePaintsEnabled = false;

      // Initialize timezone data for notifications
      try {
        tz.initializeTimeZones();
        tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
      } catch (e) {
        debugPrint('Timezone init error: $e');
      }

      // Initialize notification service (non-blocking)
      try {
        await NotificationService().initialize();
        final engine = SmartNotificationEngine();
        await engine.scheduleRecurringNotifications();
        engine.runAllChecks(); // fire-and-forget
      } catch (e) {
        debugPrint('Notification init error: $e');
      }

      // Initialize currency preferences
      try {
        await CurrencyHelper.initialize();
      } catch (e) {
        debugPrint('Currency init error: $e');
      }

      // Use edge-to-edge without deprecated bar color APIs (Android 15+).
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setSystemUIOverlayStyle(
        const SystemUiOverlayStyle(
          statusBarIconBrightness: Brightness.dark,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
      );

      // Smooth portrait orientation
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);

      runApp(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => TransactionProvider()),
            ChangeNotifierProvider(create: (_) => ThemeProvider()),
            ChangeNotifierProvider(create: (_) => SavingsGoalsProvider()),
            ChangeNotifierProvider(create: (_) => RecurringBillsProvider()),
          ],
          child: const DhanPathApp(),
        ),
      );
    },
    (error, stack) {
      // Zone-level catch-all for async errors not caught elsewhere
      debugPrint('\n\u274c UNCAUGHT ERROR: $error');
      debugPrint('$stack');
    },
  );
}

/// Root navigator. The resume-lock screen is pushed here so it covers every
/// route (Settings, detail screens, ...), not just the home widget.
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

/// True while the resume-lock route is on screen.
final ValueNotifier<bool> lockRouteVisible = ValueNotifier(false);

class DhanPathApp extends StatelessWidget {
  const DhanPathApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);

    return MaterialApp(
      navigatorKey: rootNavigatorKey,
      title: 'DhanPath',
      debugShowCheckedModeBanner: false,
      // Buttery smooth scrolling
      scrollBehavior: const _SmoothScrollBehavior(),
      theme: AppTheme.lightTheme.copyWith(
        pageTransitionsTheme: PageTransitionsTheme(
          builders: {
            TargetPlatform.android: const _SmoothPageTransitionBuilder(),
            TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          },
        ),
        splashFactory: InkRipple.splashFactory,
      ),
      darkTheme: AppTheme.darkTheme.copyWith(
        pageTransitionsTheme: PageTransitionsTheme(
          builders: {
            TargetPlatform.android: const _SmoothPageTransitionBuilder(),
            TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          },
        ),
        splashFactory: InkRipple.splashFactory,
      ),
      themeMode: themeProvider.themeMode,
      home: const SplashScreenWrapper(),
    );
  }
}

/// Wrapper that shows splash screen first, then navigates to OnboardingGuard
class SplashScreenWrapper extends StatefulWidget {
  const SplashScreenWrapper({super.key});

  @override
  State<SplashScreenWrapper> createState() => _SplashScreenWrapperState();
}

class _SplashScreenWrapperState extends State<SplashScreenWrapper> {
  bool _showSplash = true;

  void _onSplashComplete() {
    setState(() => _showSplash = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_showSplash) {
      return SplashScreen(onComplete: _onSplashComplete);
    }
    return const OnboardingGuard();
  }
}

/// Checks if user has completed onboarding, shows it if not
class OnboardingGuard extends StatefulWidget {
  const OnboardingGuard({super.key});

  @override
  State<OnboardingGuard> createState() => _OnboardingGuardState();
}

class _OnboardingGuardState extends State<OnboardingGuard> {
  bool _isLoading = true;
  bool _needsOnboarding = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    try {
      final done = await UserPreferencesService().isOnboardingComplete();
      if (mounted) {
        setState(() {
          _needsOnboarding = !done;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Onboarding check error: $e');
      if (mounted) {
        setState(() {
          _needsOnboarding = true;
          _isLoading = false;
        });
      }
    }
  }

  void _onOnboardingComplete() {
    setState(() => _needsOnboarding = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_needsOnboarding) {
      return OnboardingScreen(onComplete: _onOnboardingComplete);
    }
    return const AppLockGuard();
  }
}

/// Widget that checks if app lock is enabled and shows lock screen if needed
class AppLockGuard extends StatefulWidget {
  const AppLockGuard({super.key});

  @override
  State<AppLockGuard> createState() => _AppLockGuardState();
}

class _AppLockGuardState extends State<AppLockGuard>
    with WidgetsBindingObserver {
  final _secureStorage = SecureStorageService();
  bool _isLocked = true;
  bool _isLoading = true;
  DateTime? _lastUnlockTime;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkLockStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Set only when the app actually left the screen. Pulling down the
  // notification shade, permission dialogs and the biometric sheet produce
  // inactive -> resumed without hiding the app, and must not lock it.
  bool _wasBackgrounded = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _wasBackgrounded = true;
      return;
    }
    if (state == AppLifecycleState.resumed && _wasBackgrounded) {
      _wasBackgrounded = false;
      final lastUnlock = _lastUnlockTime;
      if (lastUnlock != null &&
          DateTime.now().difference(lastUnlock).inSeconds < 3) {
        return; // Within grace period after unlock, don't re-lock
      }
      _checkAndLock();
    }
  }

  Future<void> _checkLockStatus() async {
    try {
      final lockEnabled = await _secureStorage.isAppLockEnabled();
      final pinSet = await _secureStorage.isPinSet();
      await ScreenPrivacy.setSecure(lockEnabled && pinSet);
      if (mounted) {
        setState(() {
          _isLocked = lockEnabled && pinSet;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('App lock check error: $e');
      if (mounted) {
        setState(() {
          _isLocked = false;
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _checkAndLock() async {
    if (_isLocked || lockRouteVisible.value) return;
    final lockEnabled = await _secureStorage.isAppLockEnabled();
    final pinSet = await _secureStorage.isPinSet();
    final navigator = rootNavigatorKey.currentState;
    if (!lockEnabled || !pinSet || !mounted || navigator == null) return;

    // Push above all routes; replacing the home widget would leave any pushed
    // screen visible on top of the lock screen.
    lockRouteVisible.value = true;
    await navigator.push(
      PageRouteBuilder<void>(
        opaque: true,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: const Duration(milliseconds: 150),
        pageBuilder: (routeContext, _, _) => PopScope(
          canPop: false,
          child: AppLockScreen(
            isSettingUp: false,
            onSuccess: () => _lastUnlockTime = DateTime.now(),
          ),
        ),
      ),
    );
    lockRouteVisible.value = false;
  }

  void _onUnlock() {
    _lastUnlockTime = DateTime.now();
    setState(() => _isLocked = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_isLocked) {
      return AppLockScreen(isSettingUp: false, onSuccess: _onUnlock);
    }

    return const MainScreen();
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> with WidgetsBindingObserver {
  static const _deepLinkChannel = MethodChannel('com.dhanpath.tracker/deep_link');
  int _currentIndex = 0;
  String? _pendingDeepLinkUrl;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationService.tappedPayload.addListener(_onNotificationTap);
    lockRouteVisible.addListener(_onNotificationTap);
    // Cold launch from a notification: payload arrived before this screen.
    WidgetsBinding.instance.addPostFrameCallback((_) => _onNotificationTap());

    _deepLinkChannel.setMethodCallHandler((call) async {
      if (call.method == 'onDeepLink' && call.arguments is String) {
        _openDeepLinkUrl(call.arguments as String);
      }
    });

    GeneralVoiceService().init(
      onTriggered: (initialQuery) {
        if (mounted) _openVoice(initialQuery);
      },
    );

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (mounted) {
        unawaited(BackupService().runScheduledBackupIfDue());
        try {
          final initialDeepLink = await _deepLinkChannel.invokeMethod<String>(
            'getInitialDeepLink',
          );
          if (initialDeepLink != null && mounted) {
            _openDeepLinkUrl(initialDeepLink);
          }
        } catch (_) {}

        if (!mounted) return;
        // Check if app was cold-launched via Wake-Word or "Speak Expense" notification action
        final initialVoice = await GeneralVoiceService().checkInitialTrigger();
        if (initialVoice != null && mounted) _openVoice(initialVoice);

        if (!mounted) return;
        final txnProvider = Provider.of<TransactionProvider>(
          context,
          listen: false,
        );
        txnProvider.refreshMonthlyBudget();
        final notifService = UpiPushNotificationService();
        notifService.setProvider(txnProvider);
        notifService.initialize();

        // Ensure system notification permissions are granted for shade alerts
        try {
          final notifStatus = await Permission.notification.status;
          if (!notifStatus.isGranted) {
            await Permission.notification.request();
          }
        } catch (_) {}
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncOnResume();
    }
  }

  Future<void> _syncOnResume() async {
    await UpiPushNotificationService().drainPendingNotifications();
    if (!mounted) return;
    await Provider.of<TransactionProvider>(
      context,
      listen: false,
    ).loadTransactions();
  }

  @override
  void dispose() {
    NotificationService.tappedPayload.removeListener(_onNotificationTap);
    lockRouteVisible.removeListener(_onNotificationTap);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Shortcut, notification and launcher entry: Awaaz, the voice-first
  /// screen. Words already captured by a wake phrase go to the multi-entry
  /// review sheet instead, which is built for reviewing them.
  void _openVoice(String? initialQuery) {
    if (initialQuery != null && initialQuery.trim().isNotEmpty) {
      VoiceLoggerSheet.show(context, initialQuery: initialQuery);
    } else {
      AwaazScreen.open(context);
    }
  }

  void _openDeepLinkUrl(String rawUrl) {
    if (!mounted) return;
    if (lockRouteVisible.value) {
      _pendingDeepLinkUrl = rawUrl;
      return;
    }
    final parsed = DeepLinkAddData.tryParse(rawUrl);
    if (parsed == null) return;
    _pendingDeepLinkUrl = null;
    rootNavigatorKey.currentState?.push(
      MaterialPageRoute(
        builder: (_) => AddTransactionScreen(
          initialAmount: parsed.amount,
          initialMerchant: parsed.merchant,
          initialCategory: parsed.category,
          initialType: parsed.type,
          initialBank: parsed.bank,
          prefilledDescription: parsed.description,
        ),
      ),
    );
  }

  void _onNotificationTap() {
    if (_pendingDeepLinkUrl != null && !lockRouteVisible.value) {
      final pending = _pendingDeepLinkUrl!;
      _pendingDeepLinkUrl = null;
      _openDeepLinkUrl(pending);
    }
    final payload = NotificationService.tappedPayload.value;
    if (payload == null || !mounted || lockRouteVisible.value) return;
    NotificationService.tappedPayload.value = null;

    final navigator = rootNavigatorKey.currentState;
    navigator?.popUntil((route) => route.isFirst);

    int? tab;
    if (payload.startsWith('txn:')) {
      tab = 1;
    } else {
      switch (payload) {
        case NotificationRoutes.transactions:
          tab = 1;
        case NotificationRoutes.budgets:
          tab = 2;
        case NotificationRoutes.reports:
          tab = 3;
        case NotificationRoutes.recurring:
          tab = 0;
          navigator?.push(
            MaterialPageRoute(builder: (_) => const RecurringBillsScreen()),
          );
        case NotificationRoutes.splits:
          tab = 0;
          navigator?.push(
            MaterialPageRoute(builder: (_) => const SplitBillsScreen()),
          );
        case NotificationRoutes.dailyAudit:
          tab = 0;
          navigator?.push(
            MaterialPageRoute(builder: (_) => const DailyBossWrapUpScreen()),
          );
        case NotificationRoutes.voice:
          tab = 0;
          _openVoice(null);
      }
    }
    if (tab != null && tab != _currentIndex) {
      setState(() => _currentIndex = tab!);
    }
  }

  // Screens cached in IndexedStack — instant switching
  final List<Widget> _screens = [
    const HomeScreen(),
    const TransactionsScreen(),
    const PlanHubScreen(),
    const ReportsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // IndexedStack keeps all screens alive for instant switching
      body: IndexedStack(index: _currentIndex, children: _screens),
      bottomNavigationBar: BottomNavBar(
        currentIndex: _currentIndex,
        onTap: (index) {
          if (index != _currentIndex) {
            HapticFeedback.selectionClick();
            setState(() {
              _currentIndex = index;
            });
          }
        },
      ),
    );
  }
}

/// Buttery smooth scroll physics for the entire app
class _SmoothScrollBehavior extends ScrollBehavior {
  const _SmoothScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    // ClampingScrollPhysics + StretchingOverscrollIndicator = Android 12+ standard.
    // BouncingScrollPhysics conflicts with StretchingOverscrollIndicator causing
    // visual jitter where sections appear to change size during scroll.
    return const ClampingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
  }

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    // Use standard Material glow — StretchingOverscrollIndicator distorts
    // section sizes visually during overscroll, making widgets appear to
    // resize ("jitter"). GlowingOverscrollIndicator adds a subtle glow
    // without distorting content.
    return GlowingOverscrollIndicator(
      axisDirection: details.direction,
      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
      child: child,
    );
  }
}

/// Smooth custom page transitions — fast and responsive
class _SmoothPageTransitionBuilder extends PageTransitionsBuilder {
  const _SmoothPageTransitionBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // Snappy Material 3 curve — fast start, smooth deceleration
    final curvedAnimation = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    // Subtle slide + fade for perceived speed
    return FadeTransition(
      opacity: Tween<double>(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(
          parent: animation,
          curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
        ),
      ),
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.03, 0),
          end: Offset.zero,
        ).animate(curvedAnimation),
        child: child,
      ),
    );
  }
}
