import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:math' as math;
import '../providers/transaction_provider.dart';
import '../models/transaction_model.dart';
import '../services/sms_service.dart';
import '../widgets/dhanpath_components.dart';
import '../theme/app_theme.dart';
import '../utils/category_icons.dart';
import '../services/user_preferences_service.dart';
import 'transaction_detail_screen.dart';
import 'transactions_screen.dart';
import 'add_transaction_screen.dart';
import 'settings_screen.dart';
import 'quick_expense_screen.dart';
import 'monthly_report_screen.dart';
import 'spending_story_screen.dart';
import 'smart_insights_screen.dart';
import 'spending_heatmap_screen.dart';
import 'weekly_digest_screen.dart';
import 'money_personality_screen.dart';
import 'achievements_screen.dart';
import 'budget_suggest_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final SmsService _smsService = SmsService();
  bool _isSyncing = false;
  late String _userName;

  @override
  void initState() {
    super.initState();
    _initSmsService();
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
    super.dispose();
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

      final result = await _smsService.scanInbox();
      if (mounted) {
        Provider.of<TransactionProvider>(
          context,
          listen: false,
        ).loadTransactions();
        final msg = result.transactionsFound > 0
            ? 'Found ${result.transactionsFound} transactions'
            : 'Scanned ${result.totalSmsRead} SMS — no new transactions';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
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
        // resetScan: true clears the last-scan timestamp so ALL inbox SMS
        // are reprocessed, not just new ones since the last sync.
        final result = await _smsService.scanInbox(resetScan: true);
        if (mounted) {
          Provider.of<TransactionProvider>(
            context,
            listen: false,
          ).loadTransactions();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Resynced: ${result.transactionsFound} transactions '
                'from ${result.totalSmsRead} SMS',
              ),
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
          final todayExpenses = provider.todaySpent;
          final dailyBudget = provider.dailyBudgetLeft;
          final streak = provider.streakDays;

          final weekExpenses = provider.transactions
              .where(
                (t) =>
                    t.type == TransactionType.expense &&
                    t.date.isAfter(now.subtract(const Duration(days: 7))),
              )
              .fold(0.0, (sum, t) => sum + t.amount);

          final thisMonthExpenses = breakdown.expenses;

          return SafeArea(
            child: CustomScrollView(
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
                        // Streak badge
                        if (streak > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF3E0),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: const Color(0xFFFFB74D).withOpacity(0.3),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  '🔥',
                                  style: TextStyle(fontSize: 14),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '$streak',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFFE65100),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(width: 8),
                        // Sync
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

                // ─── Daily Budget Ring (HERO WIDGET) ───
                SliverToBoxAdapter(
                  child: RepaintBoundary(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                      child: _buildDailyBudgetCard(
                        todaySpent: todayExpenses,
                        dailyBudget: dailyBudget,
                        monthlyIncome: breakdown.income,
                        monthlyExpenses: breakdown.expenses,
                        cs: cs,
                        isDark: isDark,
                      ),
                    ),
                  ),
                ),

                // ─── Overview Chips ───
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
                        const SizedBox(width: 10),
                        _buildQuickActionCard(
                          icon: Icons.auto_stories_rounded,
                          label: 'My Story',
                          subtitle: 'Monthly recap',
                          color: const Color(0xFFE17055),
                          isDark: isDark,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const SpendingStoryScreen(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        _buildQuickActionCard(
                          icon: Icons.assessment_rounded,
                          label: 'Report',
                          subtitle: 'Full breakdown',
                          color: const Color(0xFF6C5CE7),
                          isDark: isDark,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const MonthlyReportScreen(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // ─── Discover — New Features Hub ───
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                    child: Text(
                      'Discover',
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
                          _buildDiscoverCard(
                            emoji: '🧠',
                            label: 'AI Insights',
                            color: const Color(0xFF6C5CE7),
                            isDark: isDark,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const SmartInsightsScreen()),
                            ),
                          ),
                          const SizedBox(width: 10),
                          _buildDiscoverCard(
                            emoji: '🗓️',
                            label: 'Heatmap',
                            color: const Color(0xFF00B894),
                            isDark: isDark,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const SpendingHeatmapScreen()),
                            ),
                          ),
                          const SizedBox(width: 10),
                          _buildDiscoverCard(
                            emoji: '📋',
                            label: 'Weekly Digest',
                            color: const Color(0xFFE17055),
                            isDark: isDark,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const WeeklyDigestScreen()),
                            ),
                          ),
                          const SizedBox(width: 10),
                          _buildDiscoverCard(
                            emoji: '💡',
                            label: 'Smart Budget',
                            color: const Color(0xFFFDAC53),
                            isDark: isDark,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const BudgetSuggestScreen()),
                            ),
                          ),
                          const SizedBox(width: 10),
                          _buildDiscoverCard(
                            emoji: '🎭',
                            label: 'Personality',
                            color: const Color(0xFFA29BFE),
                            isDark: isDark,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const MoneyPersonalityScreen()),
                            ),
                          ),
                          const SizedBox(width: 10),
                          _buildDiscoverCard(
                            emoji: '🏆',
                            label: 'Achievements',
                            color: const Color(0xFFFFD700),
                            isDark: isDark,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const AchievementsScreen()),
                            ),
                          ),
                          const SizedBox(width: 20),
                        ],
                      ),
                    ),
                  ),
                ),

                // ─── Recent Transactions ───
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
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

  // ─── Daily Budget Card (HERO WIDGET — the core loop) ───
  Widget _buildDailyBudgetCard({
    required double todaySpent,
    required double dailyBudget,
    required double monthlyIncome,
    required double monthlyExpenses,
    required ColorScheme cs,
    required bool isDark,
  }) {
    final remaining = (dailyBudget - todaySpent).clamp(0.0, double.infinity);
    final progress = dailyBudget > 0
        ? (todaySpent / dailyBudget).clamp(0.0, 1.5)
        : 0.0;
    final isOverBudget = todaySpent > dailyBudget && dailyBudget > 0;
    final netBalance = monthlyIncome - monthlyExpenses;
    final percentChange = monthlyIncome > 0
        ? ((monthlyIncome - monthlyExpenses) / monthlyIncome * 100)
        : 0.0;

    // Ring color: green → yellow → red based on spending
    Color ringColor;
    String statusText;
    if (dailyBudget <= 0) {
      ringColor = cs.outline;
      statusText = 'Set a budget to track';
    } else if (progress <= 0.5) {
      ringColor = const Color(0xFF2ECC71);
      statusText = 'On track';
    } else if (progress <= 0.8) {
      ringColor = const Color(0xFFF39C12);
      statusText = 'Spending up';
    } else if (progress <= 1.0) {
      ringColor = const Color(0xFFE74C3C);
      statusText = 'Almost at limit';
    } else {
      ringColor = const Color(0xFFC0392B);
      statusText = 'Over budget!';
    }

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
        children: [
          Row(
            children: [
              // ── Left: Balance info ──
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Monthly Balance',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: cs.onSurface.withOpacity(0.6),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: percentChange >= 0
                                ? cs.primary.withOpacity(0.15)
                                : cs.error.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${percentChange >= 0 ? '+' : ''}${percentChange.toStringAsFixed(0)}%',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: percentChange >= 0 ? cs.primary : cs.error,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _formatAmount(netBalance.abs()),
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        color: cs.onSurface,
                        letterSpacing: -1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: ringColor,
                      ),
                    ),
                  ],
                ),
              ),
              // ── Right: Daily budget ring ──
              SizedBox(
                width: 100,
                height: 100,
                child: CustomPaint(
                  painter: _DailyBudgetRingPainter(
                    progress: progress.clamp(0.0, 1.0),
                    color: ringColor,
                    backgroundColor: isDark
                        ? Colors.white.withOpacity(0.08)
                        : cs.onSurface.withOpacity(0.06),
                    isOverBudget: isOverBudget,
                  ),
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          dailyBudget > 0 ? _formatAmount(remaining) : '--',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: cs.onSurface,
                          ),
                        ),
                        Text(
                          'left today',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            color: cs.onSurface.withOpacity(0.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // ── Bottom: Income vs Expense row ──
          Row(
            children: [
              Expanded(
                child: _buildMiniStat(
                  label: 'Income',
                  amount: _formatAmount(monthlyIncome),
                  color: cs.primary,
                  icon: Icons.arrow_downward_rounded,
                  isDark: isDark,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildMiniStat(
                  label: 'Expenses',
                  amount: _formatAmount(monthlyExpenses),
                  color: cs.error,
                  icon: Icons.arrow_upward_rounded,
                  isDark: isDark,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMiniStat({
    required String label,
    required String amount,
    required Color color,
    required IconData icon,
    required bool isDark,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withOpacity(0.04)
            : color.withOpacity(0.06),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: cs.onSurface.withOpacity(0.5),
                ),
              ),
              Text(
                amount,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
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

  // ─── Discover Card (New Features Hub) ───
  Widget _buildDiscoverCard({
    required String emoji,
    required String label,
    required Color color,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Container(
        width: 100,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? cs.surface : color.withOpacity(0.05),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark
                ? Colors.white.withOpacity(0.05)
                : color.withOpacity(0.08),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 28)),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: cs.onSurface,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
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
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark ? cs.surface : color.withOpacity(0.05),
            borderRadius: BorderRadius.circular(18),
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
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: color.withOpacity(isDark ? 0.2 : 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(height: 10),
              Text(
                label,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 10,
                  color: cs.onSurface.withOpacity(0.4),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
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

/// Custom painter for the daily budget progress ring
class _DailyBudgetRingPainter extends CustomPainter {
  final double progress; // 0.0 to 1.0
  final Color color;
  final Color backgroundColor;
  final bool isOverBudget;

  _DailyBudgetRingPainter({
    required this.progress,
    required this.color,
    required this.backgroundColor,
    required this.isOverBudget,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - 12) / 2;

    // Background ring
    final bgPaint = Paint()
      ..color = backgroundColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, bgPaint);

    // Progress arc
    final progressPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;

    final sweepAngle = 2 * math.pi * progress;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2, // Start from top
      sweepAngle,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _DailyBudgetRingPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.color != color;
  }
}
