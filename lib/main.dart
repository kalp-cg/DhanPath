import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'theme/app_theme.dart';
import 'providers/transaction_provider.dart';
import 'providers/theme_provider.dart';
import 'screens/home_screen.dart';
import 'screens/transactions_screen.dart';
import 'screens/analytics_screen.dart';
import 'screens/add_transaction_screen.dart';
import 'screens/app_lock_screen.dart';
import 'services/secure_storage_service.dart';
import 'services/notification_service.dart';
import 'widgets/bottom_nav_bar.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize notification service
  await NotificationService().initialize();
  
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => TransactionProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
      ],
      child: const PennywiseApp(),
    ),
  );
}

class PennywiseApp extends StatelessWidget {
  const PennywiseApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    
    return MaterialApp(
      title: 'PennyWise Tracker',
      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
             textScaler: const TextScaler.linear(1.0),
          ),
          child: child!,
        );
      },
      theme: AppTheme.lightTheme.copyWith(
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: CupertinoPageTransitionsBuilder(),
            TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          },
        ),
      ),
      darkTheme: AppTheme.darkTheme.copyWith(
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: CupertinoPageTransitionsBuilder(),
            TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          },
        ),
      ),
      themeMode: themeProvider.themeMode,
      home: const AppLockGuard(),
    );
  }
}

/// Widget that checks if app lock is enabled and shows lock screen if needed
class AppLockGuard extends StatefulWidget {
  const AppLockGuard({super.key});

  @override
  State<AppLockGuard> createState() => _AppLockGuardState();
}

class _AppLockGuardState extends State<AppLockGuard> with WidgetsBindingObserver {
  final _secureStorage = SecureStorageService();
  bool _isLocked = true;
  bool _isLoading = true;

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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Lock app when resuming from background (if lock is enabled)
    if (state == AppLifecycleState.resumed) {
      _checkAndLock();
    }
  }

  Future<void> _checkLockStatus() async {
    final lockEnabled = await _secureStorage.isAppLockEnabled();
    final pinSet = await _secureStorage.isPinSet();
    
    setState(() {
      _isLocked = lockEnabled && pinSet;
      _isLoading = false;
    });
  }

  Future<void> _checkAndLock() async {
    final lockEnabled = await _secureStorage.isAppLockEnabled();
    final pinSet = await _secureStorage.isPinSet();
    
    if (lockEnabled && pinSet && mounted) {
      setState(() => _isLocked = true);
    }
  }

  void _onUnlock() {
    setState(() => _isLocked = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_isLocked) {
      return AppLockScreen(
        isSettingUp: false,
        onSuccess: _onUnlock,
      );
    }

    return const MainScreen();
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;

  // Use AutomaticKeepAliveClientMixin compatible screens or simple caching
  final List<Widget> _screens = const [
    HomeScreen(),
    TransactionsScreen(),
    AnalyticsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // IndexedStack keeps all screens alive for instant switching
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: BottomNavBar(
        currentIndex: _currentIndex,
        onTap: (index) {
          if (index != _currentIndex) {
            setState(() {
              _currentIndex = index;
            });
          }
        },
      ),
    );
  }
}
