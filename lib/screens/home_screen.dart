import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import '../providers/transaction_provider.dart';
import '../models/transaction_model.dart';
import '../services/sms_service.dart';
import '../widgets/pennywise_components.dart';
import '../theme/app_theme.dart';
import '../utils/category_icons.dart';
import '../services/user_preferences_service.dart';
import 'transaction_detail_screen.dart';
import 'transactions_screen.dart';
import 'add_transaction_screen.dart';
import 'settings_screen.dart';
import 'split_bills_screen.dart';
import 'financial_health_screen.dart';
import 'spending_heatmap_screen.dart';
import 'bill_prediction_screen.dart';
import 'money_flow_screen.dart';
import 'impulse_buy_screen.dart';
import 'ghost_subscription_screen.dart';
import 'savings_goals_screen.dart';
import 'net_worth_screen.dart';
import 'emi_tracking_screen.dart';
import 'quick_expense_screen.dart';
import 'monthly_report_screen.dart';
import 'credit_cards_screen.dart';
import 'recurring_expense_screen.dart';
import 'subscriptions_screen.dart';
import 'cash_flow_screen.dart';
import 'merchant_analytics_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // ─── Static data — created once, never rebuilt on scroll ───
  static const _smartToolItems = [
    _ToolItem(
      icon: Icons.favorite_rounded,
      label: 'Health Score',
      color: Color(0xFF2ECC71),
      screen: FinancialHealthScreen(),
    ),
    _ToolItem(
      icon: Icons.flash_on_rounded,
      label: 'Impulse Check',
      color: Color(0xFFE74C3C),
      screen: ImpulseBuyScreen(),
    ),
    _ToolItem(
      icon: Icons.calendar_month_rounded,
      label: 'Heatmap',
      color: Color(0xFFF39C12),
      screen: SpendingHeatmapScreen(),
    ),
    _ToolItem(
      icon: Icons.receipt_long_rounded,
      label: 'Bill Predict',
      color: Color(0xFF3498DB),
      screen: BillPredictionScreen(),
    ),
    _ToolItem(
      icon: Icons.auto_awesome_rounded,
      label: 'Ghost Subs',
      color: Color(0xFF9B59B6),
      screen: GhostSubscriptionScreen(),
    ),
    _ToolItem(
      icon: Icons.account_tree_rounded,
      label: 'Money Flow',
      color: Color(0xFF1ABC9C),
      screen: MoneyFlowScreen(),
    ),
  ];

  static const _exploreFeatureItems = [
    _ToolItem(
      icon: Icons.assessment_rounded,
      label: 'Monthly Report',
      color: Color(0xFF6C5CE7),
      screen: MonthlyReportScreen(),
    ),
    _ToolItem(
      icon: Icons.savings_rounded,
      label: 'Savings Goals',
      color: Color(0xFF2ECC71),
      screen: SavingsGoalsScreen(),
    ),
    _ToolItem(
      icon: Icons.account_balance_wallet_rounded,
      label: 'Net Worth',
      color: Color(0xFF3498DB),
      screen: NetWorthScreen(),
    ),
    _ToolItem(
      icon: Icons.credit_card_rounded,
      label: 'Credit Cards',
      color: Color(0xFFE67E22),
      screen: CreditCardsScreen(),
    ),
    _ToolItem(
      icon: Icons.payment_rounded,
      label: 'EMI Tracker',
      color: Color(0xFFE74C3C),
      screen: EmiTrackingScreen(),
    ),
    _ToolItem(
      icon: Icons.repeat_rounded,
      label: 'Recurring',
      color: Color(0xFF9B59B6),
      screen: RecurringExpenseScreen(),
    ),
    _ToolItem(
      icon: Icons.subscriptions_rounded,
      label: 'Subscriptions',
      color: Color(0xFFE91E63),
      screen: SubscriptionsScreen(),
    ),
    _ToolItem(
      icon: Icons.waterfall_chart_rounded,
      label: 'Cash Flow',
      color: Color(0xFF00BCD4),
      screen: CashFlowScreen(),
    ),
    _ToolItem(
      icon: Icons.store_rounded,
      label: 'Merchants',
      color: Color(0xFF795548),
      screen: MerchantAnalyticsScreen(),
    ),
  ];

  final SmsService _smsService = SmsService();
  final PageController _pageController = PageController(viewportFraction: 0.92);
  int _currentPage = 0;
  bool _isSyncing = false;
  late String _greeting;
  late String _userName;

  @override
  void initState() {
    super.initState();
    _initSmsService();
    _updateGreeting();
    _userName = CurrencyHelper.userName;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<TransactionProvider>(
        context,
        listen: false,
      ).loadTransactions();
    });
  }

  Future<void> _initSmsService() async {
    final hasPermission = await _smsService.requestPermissions();
    if (hasPermission) {
      _smsService.init();
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _updateGreeting() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) {
      _greeting = 'Good Morning';
    } else if (hour >= 12 && hour < 17) {
      _greeting = 'Good Afternoon';
    } else if (hour >= 17 && hour < 21) {
      _greeting = 'Good Evening';
    } else {
      _greeting = 'Good Night';
    }
  }

  String _formatAmount(double amount) {
    if (amount >= 10000000)
      return '${CurrencyHelper.symbol}${(amount / 10000000).toStringAsFixed(1)}Cr';
    if (amount >= 100000)
      return '${CurrencyHelper.symbol}${(amount / 100000).toStringAsFixed(1)}L';
    if (amount >= 1000)
      return '${CurrencyHelper.symbol}${NumberFormat('#,##,###').format(amount.round())}';
    return '${CurrencyHelper.symbol}${amount.toStringAsFixed(amount == amount.roundToDouble() ? 0 : 2)}';
  }

  Future<void> _syncSms() async {
    if (_isSyncing) return;
    setState(() => _isSyncing = true);

    try {
      bool hasPermission = await _smsService.requestPermissions();
      if (!hasPermission) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('SMS permission required to scan messages'),
              action: SnackBarAction(
                label: 'Settings',
                onPressed: () {
                  // Open device app settings so user can grant SMS permission
                  openAppSettings();
                },
              ),
            ),
          );
        }
        return;
      }

      int count = await _smsService.scanInbox();
      if (mounted) {
        Provider.of<TransactionProvider>(
          context,
          listen: false,
        ).loadTransactions();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Found $count transactions'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: ${e.toString()}')));
      }
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  Future<void> _fullResync() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Full Resync'),
        content: const Text(
          'This will reprocess all SMS messages from scratch. '
          'Use this to fix issues caused by updated bank parsers.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Resync All'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() => _isSyncing = true);
      try {
        bool hasPermission = await _smsService.requestPermissions();
        if (!hasPermission) return;
        int count = await _smsService.scanInbox();
        if (mounted) {
          Provider.of<TransactionProvider>(
            context,
            listen: false,
          ).loadTransactions();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Resynced $count transactions')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Error: ${e.toString()}')));
        }
      } finally {
        if (mounted) setState(() => _isSyncing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Consumer<TransactionProvider>(
        builder: (context, provider, child) {
          if (provider.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          final breakdown = provider.currentMonthBreakdown;
          final recentTransactions = provider.transactions.take(5).toList();
          final now = DateTime.now();

          // Calculate stats
          final todayExpenses = provider.transactions
              .where(
                (t) =>
                    t.type == TransactionType.expense &&
                    t.date.year == now.year &&
                    t.date.month == now.month &&
                    t.date.day == now.day,
              )
              .fold(0.0, (sum, t) => sum + t.amount);

          final weekExpenses = provider.transactions
              .where(
                (t) =>
                    t.type == TransactionType.expense &&
                    t.date.isAfter(now.subtract(const Duration(days: 7))),
              )
              .fold(0.0, (sum, t) => sum + t.amount);

          final thisMonthExpenses = provider.transactions
              .where(
                (t) =>
                    t.type == TransactionType.expense &&
                    t.date.year == now.year &&
                    t.date.month == now.month,
              )
              .fold(0.0, (sum, t) => sum + t.amount);

          return SafeArea(
            child: CustomScrollView(
              // Inherits ClampingScrollPhysics from global _SmoothScrollBehavior
              slivers: [
                // ─── Greeting Header ───
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                    child: Row(
                      children: [
                        // Avatar
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [cs.primary.withOpacity(0.8), cs.primary],
                            ),
                          ),
                          child: Center(
                            child: Text(
                              _userName.isNotEmpty
                                  ? _userName[0].toUpperCase()
                                  : 'U',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: cs.onPrimary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Hey',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: cs.outline,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${_getGreeting()}${_userName.isNotEmpty ? ', $_userName' : ''}',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Sync + Settings
                        if (_isSyncing)
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isDark
                                  ? Colors.white.withOpacity(0.06)
                                  : cs.surfaceContainerHighest.withOpacity(0.5),
                            ),
                            child: const Center(
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            ),
                          )
                        else
                          GestureDetector(
                            onTap: _syncSms,
                            onLongPress: () {
                              HapticFeedback.heavyImpact();
                              _fullResync();
                            },
                            child: Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isDark
                                    ? Colors.white.withOpacity(0.06)
                                    : cs.surfaceContainerHighest.withOpacity(
                                        0.5,
                                      ),
                              ),
                              child: Icon(
                                Icons.sync_rounded,
                                size: 20,
                                color: cs.onSurface.withOpacity(0.6),
                              ),
                            ),
                          ),
                        const SizedBox(width: 8),
                        // Settings
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDark
                                ? Colors.white.withOpacity(0.06)
                                : cs.surfaceContainerHighest.withOpacity(0.5),
                          ),
                          child: IconButton(
                            icon: Icon(
                              Icons.settings_outlined,
                              size: 22,
                              color: cs.onSurface,
                            ),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const SettingsScreen(),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // ─── Balance Card ───
                SliverToBoxAdapter(
                  child: RepaintBoundary(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                      child: _buildBalanceCard(breakdown, cs, isDark),
                    ),
                  ),
                ),

                // ─── Summary Section ───
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                    child: Text(
                      'Overview',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface.withOpacity(0.5),
                      ),
                    ),
                  ),
                ),

                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 0, 0),
                    child: SizedBox(
                      height: 96,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          _buildSummaryChip(
                            icon: Icons.coffee_rounded,
                            label: 'Today',
                            amount: _formatAmount(todayExpenses),
                            color: cs.primary,
                            isDark: isDark,
                          ),
                          const SizedBox(width: 10),
                          _buildSummaryChip(
                            icon: Icons.date_range_rounded,
                            label: 'This Week',
                            amount: _formatAmount(weekExpenses),
                            color: cs.secondary,
                            isDark: isDark,
                          ),
                          const SizedBox(width: 10),
                          _buildSummaryChip(
                            icon: Icons.calendar_today_rounded,
                            label: 'This Month',
                            amount: _formatAmount(thisMonthExpenses),
                            color: cs.error,
                            isDark: isDark,
                          ),
                          const SizedBox(width: 20),
                        ],
                      ),
                    ),
                  ),
                ),

                // ─── Quick Actions ───
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                    child: Text(
                      'Quick Actions',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface.withOpacity(0.5),
                      ),
                    ),
                  ),
                ),

                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                    child: Row(
                      children: [
                        _buildQuickActionCard(
                          icon: Icons.bolt_rounded,
                          label: 'Quick Expense',
                          subtitle: 'Log in 2 taps',
                          color: cs.primary,
                          isDark: isDark,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const QuickExpenseScreen(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        _buildQuickActionCard(
                          icon: Icons.call_split_rounded,
                          label: 'Split Bill',
                          subtitle: 'Divide shared costs',
                          color: cs.secondary,
                          isDark: isDark,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const SplitBillsScreen(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // ─── Smart Tools ───
                SliverToBoxAdapter(child: _buildSmartTools()),
                const SliverToBoxAdapter(child: SizedBox(height: 8)),

                // ─── Explore Features ───
                SliverToBoxAdapter(child: _buildExploreFeatures()),

                // ─── Recent Transactions ───
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Recent',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: cs.onSurface.withOpacity(0.5),
                          ),
                        ),
                        GestureDetector(
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const TransactionsScreen(),
                            ),
                          ),
                          child: Text(
                            'View All',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: cs.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                if (recentTransactions.isEmpty)
                  SliverToBoxAdapter(
                    child: EmptyStateWidget(
                      icon: Icons.receipt_long_outlined,
                      title: 'No transactions yet',
                      subtitle:
                          'Tap the sync button to scan your SMS\nor add a transaction manually',
                      actionText: 'Scan Inbox',
                      onAction: _syncSms,
                    ),
                  )
                else
                  SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) =>
                          _buildTransactionItem(recentTransactions[index]),
                      childCount: recentTransactions.length,
                    ),
                  ),

                const SliverToBoxAdapter(child: SizedBox(height: 100)),
              ],
            ),
          );
        },
      ),
      // ─── FAB ───
      floatingActionButton: FloatingActionButton(
        heroTag: 'add',
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AddTransactionScreen()),
        ),
        elevation: 2,
        child: const Icon(Icons.add_rounded, size: 28),
      ),
    );
  }

  String _getGreeting() {
    // Pure computation — no state mutation during build
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) return 'Good Morning';
    if (hour >= 12 && hour < 17) return 'Good Afternoon';
    if (hour >= 17 && hour < 21) return 'Good Evening';
    return 'Good Night';
  }

  // ─── Balance Card (like screenshot: Total Balance with green accent) ───
  Widget _buildBalanceCard(
    MonthlyBreakdown breakdown,
    ColorScheme cs,
    bool isDark,
  ) {
    final theme = Theme.of(context);
    final netBalance = breakdown.total;
    final percentChange = breakdown.income > 0
        ? ((breakdown.income - breakdown.expenses) / breakdown.income * 100)
        : 0.0;

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [const Color(0xFF1A2E1A), const Color(0xFF0D1F14)]
              : [cs.primary.withOpacity(0.08), cs.primary.withOpacity(0.03)],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? cs.primary.withOpacity(0.2)
              : cs.primary.withOpacity(0.15),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Total Balance',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: cs.onSurface.withOpacity(0.6),
                ),
              ),
              // Percentage badge
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: percentChange >= 0
                      ? cs.primary.withOpacity(0.15)
                      : cs.expense.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      percentChange >= 0
                          ? Icons.trending_up_rounded
                          : Icons.trending_down_rounded,
                      size: 14,
                      color: percentChange >= 0 ? cs.primary : cs.expense,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${percentChange >= 0 ? '+' : ''}${percentChange.toStringAsFixed(1)}%',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: percentChange >= 0 ? cs.primary : cs.expense,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            _formatAmount(netBalance.abs()),
            style: TextStyle(
              fontSize: 36,
              fontWeight: FontWeight.w800,
              color: cs.onSurface,
              letterSpacing: -1,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'MONTHLY LIMIT',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface.withOpacity(0.4),
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _formatAmount(breakdown.income),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface.withOpacity(0.7),
                    ),
                  ),
                ],
              ),
              GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CashFlowScreen()),
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: cs.primary,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Text(
                    'View Details',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: cs.onPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─── Summary Chip (Today / This Week / This Month) ───
  Widget _buildSummaryChip({
    required IconData icon,
    required String label,
    required String amount,
    required Color color,
    required bool isDark,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Container(
      width: 130,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? cs.surface : color.withOpacity(0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withOpacity(0.05)
              : color.withOpacity(0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 20, color: color.withOpacity(0.7)),
          const Spacer(),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: cs.onSurface.withOpacity(0.45),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            amount,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: cs.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  // ─── Quick Action Card ───
  Widget _buildQuickActionCard({
    required IconData icon,
    required String label,
    required String subtitle,
    required Color color,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: isDark ? cs.surface : color.withOpacity(0.05),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? Colors.white.withOpacity(0.06)
                  : color.withOpacity(0.12),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withOpacity(isDark ? 0.2 : 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(height: 12),
              Text(
                label,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11,
                  color: cs.onSurface.withOpacity(0.4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Smart Tools (AI-Powered) ───
  Widget _buildSmartTools() {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            'Insights',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: cs.onSurface.withOpacity(0.5),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 90,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: _smartToolItems.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final tool = _smartToolItems[index];
              return GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => tool.screen),
                  );
                },
                child: Container(
                  width: 80,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? theme.colorScheme.surface
                        : tool.color.withOpacity(0.06),
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withOpacity(0.06)
                          : tool.color.withOpacity(0.12),
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: tool.color.withOpacity(isDark ? 0.2 : 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(tool.icon, color: tool.color, size: 18),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        tool.label,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                          fontSize: 10,
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ─── Explore Features ───
  Widget _buildExploreFeatures() {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            'Explore',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: cs.onSurface.withOpacity(0.5),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 90,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: _exploreFeatureItems.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final f = _exploreFeatureItems[index];
              return GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => f.screen),
                  );
                },
                child: Container(
                  width: 80,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? theme.colorScheme.surface
                        : f.color.withOpacity(0.06),
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withOpacity(0.06)
                          : f.color.withOpacity(0.12),
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: f.color.withOpacity(isDark ? 0.2 : 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(f.icon, color: f.color, size: 18),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        f.label,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                          fontSize: 10,
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ─── Transaction Item (like Kotlin SimpleTransactionItem) ───
  Widget _buildTransactionItem(Transaction t) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final isIncome = t.type == TransactionType.income;
    final color = _getTransactionColor(t.type, cs);
    final prefix = isIncome ? '+' : '-';
    final emoji = CategoryIcons.getIcon(t.category);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          ListItemCard(
            leading: BrandIcon(
              emoji: emoji,
              backgroundColor: color.withOpacity(isDark ? 0.2 : 0.1),
              size: 44,
            ),
            title: t.merchantName.isNotEmpty
                ? t.merchantName
                : (t.bankName ?? 'Unknown'),
            subtitle:
                '${DateFormat('MMM d, h:mm a').format(t.date)} • ${t.category}',
            trailing: Text(
              '$prefix${_formatAmount(t.amount)}',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => TransactionDetailScreen(transaction: t),
              ),
            ),
          ),
          Divider(
            height: 1,
            indent: 60,
            color: isDark
                ? Colors.white.withOpacity(0.05)
                : const Color(0xFFF0F0F0),
          ),
        ],
      ),
    );
  }

  Color _getTransactionColor(TransactionType type, ColorScheme cs) {
    switch (type) {
      case TransactionType.income:
        return cs.income;
      case TransactionType.expense:
        return cs.expense;
      case TransactionType.credit:
        return cs.credit;
      case TransactionType.transfer:
        return cs.transfer;
      case TransactionType.investment:
        return cs.investment;
      default:
        return cs.outline;
    }
  }
}

class _ToolItem {
  final IconData icon;
  final String label;
  final Color color;
  final Widget screen;

  const _ToolItem({
    required this.icon,
    required this.label,
    required this.color,
    required this.screen,
  });
}
