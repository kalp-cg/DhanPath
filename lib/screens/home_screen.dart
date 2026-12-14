import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/transaction_provider.dart';
import '../models/transaction_model.dart';
import '../services/amount_privacy_service.dart';
import '../services/smart_ledger_service.dart';
import '../services/spending_insights_engine.dart';
import '../services/sms_service.dart';
import '../services/split_bill_service.dart';
import '../utils/category_icons.dart';
import '../widgets/dhanpath_logo.dart';
import 'awaaz_screen.dart';
import '../services/upi_push_notification_service.dart';
import 'transaction_detail_screen.dart';
import 'transactions_screen.dart';
import 'add_transaction_screen.dart';
import 'quick_expense_screen.dart';
import 'pdf_upload_screen.dart';
import 'settings_screen.dart';
import 'monthly_budget_screen.dart';
import 'split_bills_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final SmsService _smsService = SmsService();
  final UpiPushNotificationService _pushService = UpiPushNotificationService();
  bool _isSyncing = false;
  bool _hasNotificationAccess = true;
  bool _alertsBlocked = false;
  bool _notifBannerSnoozed = false;
  double _owedToMe = 0;
  double _iOwe = 0;
  List<String> _sectionOrder = ['hero', 'actions', 'splits', 'week', 'recent'];
  Set<String> _hiddenSections = <String>{};

  static const _prefSectionOrder = 'home_section_order';
  static const _prefHiddenSections = 'home_hidden_sections';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AmountPrivacyService.instance.init();
    _loadSectionPrefs();
    _initSmsService();
    _checkNotificationAccess();
    _refreshSplitSummary();
    SplitBillService.changes.addListener(_onSplitsChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<TransactionProvider>(
        context,
        listen: false,
      ).loadTransactions();
    });
  }

  Future<void> _loadSectionPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final order = prefs.getStringList(_prefSectionOrder);
      final hidden = prefs.getStringList(_prefHiddenSections);
      if (!mounted) return;
      setState(() {
        if (order != null && order.isNotEmpty) {
          _sectionOrder = order;
        }
        if (hidden != null) {
          _hiddenSections = hidden.toSet();
        }
      });
    } catch (_) {}
  }

  Future<void> _saveSectionPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefSectionOrder, _sectionOrder);
      await prefs.setStringList(_prefHiddenSections, _hiddenSections.toList());
    } catch (_) {}
  }

  String _sectionLabel(String key) => switch (key) {
    'hero' => 'Monthly Spend & Budget Card',
    'actions' => 'Quick Action Strip',
    'splits' => 'Splits & Udhaar Banner',
    'week' => 'This Week Spend Bars',
    'recent' => 'Recent Activity Card',
    _ => key,
  };

  void _openCustomizeHomeSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFFFBFAF6),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.88,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'CUSTOMIZE HOME',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: Color(0xFF14532D),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: AmountPrivacyService.instance.shakeEnabled,
                    activeThumbColor: const Color(0xFF14532D),
                    title: const Text(
                      'Shake device to hide/show ₹ amounts',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onChanged: (v) async {
                      await AmountPrivacyService.instance.setShakeEnabled(v);
                      setSheetState(() {});
                    },
                  ),
                  const Divider(),
                  ...List.generate(_sectionOrder.length, (i) {
                    final key = _sectionOrder[i];
                    final visible = !_hiddenSections.contains(key);
                    return Row(
                      children: [
                        Checkbox(
                          value: visible,
                          activeColor: const Color(0xFF14532D),
                          onChanged: (v) {
                            setState(() {
                              if (v == true) {
                                _hiddenSections.remove(key);
                              } else {
                                _hiddenSections.add(key);
                              }
                            });
                            setSheetState(() {});
                            _saveSectionPrefs();
                          },
                        ),
                        Expanded(
                          child: Text(
                            _sectionLabel(key),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (i > 0)
                          IconButton(
                            icon: const Icon(Icons.arrow_upward, size: 18),
                            onPressed: () {
                              setState(() {
                                final item = _sectionOrder.removeAt(i);
                                _sectionOrder.insert(i - 1, item);
                              });
                              setSheetState(() {});
                              _saveSectionPrefs();
                            },
                          ),
                        if (i < _sectionOrder.length - 1)
                          IconButton(
                            icon: const Icon(Icons.arrow_downward, size: 18),
                            onPressed: () {
                              setState(() {
                                final item = _sectionOrder.removeAt(i);
                                _sectionOrder.insert(i + 1, item);
                              });
                              setSheetState(() {});
                              _saveSectionPrefs();
                            },
                          ),
                      ],
                    );
                  }),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _onSplitsChanged() {
    if (mounted) {
      _refreshSplitSummary();
    }
  }

  Future<void> _refreshSplitSummary() async {
    try {
      final totals = await SplitBillService().getTotals();
      if (mounted) {
        setState(() {
          _owedToMe = totals.owedToMe;
          _iOwe = totals.iOwe;
        });
      }
    } catch (_) {
      // Widget tests without SQLite stay at clean zero state.
    }
  }

  @override
  void dispose() {
    SplitBillService.changes.removeListener(_onSplitsChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkNotificationAccess();
      _refreshSplitSummary();
    }
  }

  Future<void> _checkNotificationAccess() async {
    final granted = await _pushService.isPermissionGranted();
    final delivery = await _pushService.deliveryStatus();
    final prefs = await SharedPreferences.getInstance();
    final until = prefs.getInt(_notifBannerSnoozeKey) ?? 0;
    if (mounted) {
      setState(() {
        _hasNotificationAccess = granted;
        _alertsBlocked = delivery?.alertsBlocked ?? false;
        _notifBannerSnoozed = DateTime.now().millisecondsSinceEpoch < until;
      });
    }
  }

  static const _notifBannerSnoozeKey = 'notif_banner_snoozed_until';

  Future<void> _snoozeNotifBanner() async {
    setState(() => _notifBannerSnoozed = true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      _notifBannerSnoozeKey,
      DateTime.now().add(const Duration(days: 7)).millisecondsSinceEpoch,
    );
  }

  Future<void> _initSmsService() async {
    await _smsService.requestPermissions();
    _checkNotificationAccess();
    try {
      final found = await _smsService.catchUpMissed();
      if (found > 0 && mounted) {
        await context.read<TransactionProvider>().loadTransactions();
      }
    } catch (e) {
      debugPrint('SMS catch-up error: $e');
    }
  }

  Future<void> _syncAll() async {
    if (_isSyncing) return;
    setState(() => _isSyncing = true);

    int smsCount = 0;
    int pushCount = 0;

    try {
      // 1. Sync SMS Inbox
      final hasSmsPermission = await _smsService.requestPermissions();
      if (hasSmsPermission) {
        final smsRes = await _smsService.scanInbox();
        smsCount = smsRes.transactionsFound;
      }

      // 2. Sync Active Notification Center (SBI, GPay, PhonePe, Paytm, BHIM)
      final hasNotif = await _pushService.isPermissionGranted();
      if (hasNotif) {
        pushCount = await _pushService.syncActiveNotifications();
      }

      if (mounted) {
        await Provider.of<TransactionProvider>(
          context,
          listen: false,
        ).loadTransactions();
        await _refreshSplitSummary();
        if (!mounted) return;

        if (!hasNotif) {
          final msg = smsCount > 0
              ? 'Synced $smsCount SMS transactions. Enable Notification Sync for SBI & UPI!'
              : 'SMS up to date. Enable Notification Sync to capture SBI & UPI micro-spends!';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(msg),
              duration: const Duration(seconds: 4),
              action: SnackBarAction(
                label: 'Enable',
                onPressed: () => _pushService.requestPermission(),
              ),
            ),
          );
        } else {
          final total = smsCount + pushCount;
          final msg = total > 0
              ? 'Synced $total transactions ($smsCount from SMS, $pushCount from Notification Center)'
              : 'All transactions from SMS & Notification Center are up to date';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
          );
        }
      }
    } catch (e) {
      debugPrint('Sync error: $e');
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String _formatAmount(double? amount) {
    if (amount == null) return '—';
    if (amount >= 10000000) {
      return '${(amount / 10000000).toStringAsFixed(1)}Cr';
    }
    if (amount >= 100000) {
      return '${(amount / 100000).toStringAsFixed(1)}L';
    }
    if (amount >= 1000) {
      return NumberFormat('#,##,###').format(amount.round());
    }
    return amount.toStringAsFixed(amount == amount.roundToDouble() ? 0 : 2);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final monthBadge = DateFormat('MMM').format(now).toUpperCase();

    const canvasBg = Color(0xFFF5F2EB);
    const cardBg = Color(0xFFFBFAF6);
    const heroGreen = Color(0xFF14532D);
    const saffronOrange = Color(0xFFD97706);
    const textDark = Color(0xFF1C1917);
    const textMuted = Color(0xFF66605B);
    const borderColor = Color(0xFFD9D3C5);

    return Scaffold(
      backgroundColor: canvasBg,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: AmountPrivacyService.instance,
          builder: (context, _) {
            final privacy = AmountPrivacyService.instance;
            return Consumer<TransactionProvider>(
              builder: (context, provider, child) {
                final todaySpent = provider.todaySpent;
                final monthSpent = provider.currentMonthBreakdown.expenses;
                final lastMonthSoFar = provider.lastMonthBreakdown.expenses;
                final monthBudget = provider.monthlyBudget;
                const heroLine = TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                );
                final recentTxns = provider.transactions.take(5).toList();
                // Until the ledger has loaded, show a dash, not a false ₹0.
                String maskAmt(String val) => provider.hasLoadedOnce
                    ? privacy.maskText(val)
                    : '₹—';

                return RefreshIndicator(
                  color: heroGreen,
                  backgroundColor: cardBg,
                  onRefresh: _syncAll,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // ─── 1. TOP HEADER ───
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(minWidth: 120),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _getGreeting(),
                                    style: const TextStyle(
                                      color: textMuted,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  const DhanPathLogo(fontSize: 24),
                                ],
                              ),
                            ),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                // ── Sync SMS Button ──
                                GestureDetector(
                                  onTap: _isSyncing ? null : _syncAll,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: cardBg,
                                      border: Border.all(
                                        color: borderColor,
                                        width: 1.0,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _isSyncing
                                            ? const SizedBox(
                                                width: 13,
                                                height: 13,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                      color: heroGreen,
                                                    ),
                                              )
                                            : const Icon(
                                                Icons.sync_rounded,
                                                size: 15,
                                                color: heroGreen,
                                              ),
                                        const SizedBox(width: 4),
                                        Text(
                                          _isSyncing ? '...' : 'Sync',
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            color: heroGreen,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),

                                // ── Hide Amounts Eye & Customize Home ──
                                InkWell(
                                  onTap: () => AmountPrivacyService.instance
                                      .toggleHidden(),
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: cardBg,
                                      border: Border.all(
                                        color: borderColor,
                                        width: 1.0,
                                      ),
                                    ),
                                    child: Icon(
                                      privacy.hideAmounts
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                      size: 16,
                                      color: heroGreen,
                                    ),
                                  ),
                                ),
                                InkWell(
                                  onTap: _openCustomizeHomeSheet,
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: cardBg,
                                      border: Border.all(
                                        color: borderColor,
                                        width: 1.0,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.tune_outlined,
                                      size: 16,
                                      color: textDark,
                                    ),
                                  ),
                                ),

                                // Month & Settings badge
                                GestureDetector(
                                  onTap: () async {
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => const SettingsScreen(),
                                      ),
                                    );
                                    await _refreshSplitSummary();
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: cardBg,
                                      border: Border.all(
                                        color: borderColor,
                                        width: 1.0,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          monthBadge,
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            color: textDark,
                                            letterSpacing: 0.5,
                                          ),
                                        ),
                                        const SizedBox(width: 3),
                                        const Icon(
                                          Icons.settings_outlined,
                                          size: 13,
                                          color: textDark,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),

                        // ─── NOTIFICATION ACCESS BANNER (For SBI & UPI micro-spends) ───
                        if ((_alertsBlocked || !_hasNotificationAccess) &&
                            !_notifBannerSnoozed) ...[
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.only(left: 12),
                            decoration: BoxDecoration(
                              color: cardBg,
                              border: Border.all(
                                color: saffronOrange,
                                width: 1.2,
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.notifications_active_outlined,
                                  color: saffronOrange,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _alertsBlocked
                                        ? 'Payment alerts are turned off'
                                        : 'Catch UPI spends that send no SMS',
                                    maxLines: 2,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                      color: textDark,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () async {
                                    if (_alertsBlocked) {
                                      await _pushService
                                          .openNotificationSettings();
                                    } else {
                                      await _pushService.requestPermission();
                                    }
                                    _checkNotificationAccess();
                                  },
                                  style: TextButton.styleFrom(
                                    foregroundColor: saffronOrange,
                                    shape: const RoundedRectangleBorder(),
                                  ),
                                  child: const Text(
                                    'ENABLE',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Hide for a week',
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: textMuted,
                                  ),
                                  onPressed: _snoozeNotifBanner,
                                ),
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: 20),

                        // ─── DYNAMICALLY ORDERED HOME SECTIONS ───
                        for (final key in _sectionOrder)
                          if (!_hiddenSections.contains(key))
                            ...switch (key) {
                              'hero' => <Widget>[
                                Container(
                                  padding: const EdgeInsets.all(22),
                                  decoration: const BoxDecoration(
                                    color: heroGreen,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'SPENT IN ${DateFormat('MMMM').format(DateTime.now()).toUpperCase()}',
                                        style: const TextStyle(
                                          color: Colors.white70,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.8,
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        maskAmt(
                                          '₹${_formatAmount(monthSpent)}',
                                        ),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 44,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -1.0,
                                          height: 1.1,
                                        ),
                                      ),
                                      const SizedBox(height: 18),
                                      if (monthBudget != null) ...[
                                        if (provider.dailyBudgetLeft != null &&
                                            provider.dailyBudgetLimit !=
                                                null) ...[
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 6,
                                            ),
                                            color: const Color(0xFF0D3B20),
                                            child: Text(
                                              provider.dailyBudgetLeft! > 0
                                                  ? 'You can spend ${maskAmt('₹${_formatAmount(provider.dailyBudgetLeft)}')} today'
                                                  : "Today's ${maskAmt('₹${_formatAmount(provider.dailyBudgetLimit)}')} pace used",
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 12),
                                        ],
                                        _buildSegmentedProgressBar(
                                          spent: monthSpent,
                                          limit: monthBudget,
                                          spentColor: saffronOrange,
                                          remainColor: const Color(0xFF0D3B20),
                                        ),
                                        const SizedBox(height: 16),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Flexible(
                                              child: Text(
                                                'Today ${maskAmt('₹${_formatAmount(todaySpent)}')}',
                                                style: heroLine,
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Flexible(
                                              child: Text(
                                                monthSpent <= monthBudget
                                                    ? '${maskAmt('₹${_formatAmount(monthBudget - monthSpent)}')} left of ${maskAmt('₹${_formatAmount(monthBudget)}')}'
                                                    : '${maskAmt('₹${_formatAmount(monthSpent - monthBudget)}')} over ${maskAmt('₹${_formatAmount(monthBudget)}')}',
                                                style: heroLine,
                                                textAlign: TextAlign.end,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ] else ...[
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Flexible(
                                              child: Text(
                                                'Today ${maskAmt('₹${_formatAmount(todaySpent)}')}',
                                                style: heroLine,
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Flexible(
                                              child: Text(
                                                'Last month by today ${maskAmt('₹${_formatAmount(lastMonthSoFar)}')}',
                                                style: heroLine,
                                                textAlign: TextAlign.end,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 10),
                                        TextButton(
                                          onPressed: () {
                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    const MonthlyBudgetScreen(),
                                              ),
                                            );
                                          },
                                          style: TextButton.styleFrom(
                                            foregroundColor: Colors.white,
                                            padding: EdgeInsets.zero,
                                            minimumSize: const Size(0, 36),
                                          ),
                                          child: const Text(
                                            'SET A MONTHLY BUDGET',
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 18),
                              ],
                              'actions' => <Widget>[
                                Row(
                                  children: [
                                    _buildQuickAction(
                                      context,
                                      icon: Icons.add,
                                      label: 'Add',
                                      onTap: () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                const AddTransactionScreen(),
                                          ),
                                        );
                                      },
                                    ),
                                    const SizedBox(width: 12),
                                    _buildQuickAction(
                                      context,
                                      icon: Icons.mic_none_rounded,
                                      label: 'Awaaz',
                                      onTap: () => AwaazScreen.open(context),
                                    ),
                                    const SizedBox(width: 12),
                                    _buildQuickAction(
                                      context,
                                      icon: Icons.description_outlined,
                                      label: 'Statement',
                                      onTap: () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                const PdfUploadScreen(),
                                          ),
                                        );
                                      },
                                    ),
                                    const SizedBox(width: 12),
                                    _buildQuickAction(
                                      context,
                                      icon: Icons.money_rounded,
                                      label: 'Cash',
                                      onTap: () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                const QuickExpenseScreen(),
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 18),
                              ],
                              'splits' =>
                                (_owedToMe > 0 || _iOwe > 0)
                                    ? <Widget>[
                                        GestureDetector(
                                          onTap: () async {
                                            await Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    const SplitBillsScreen(),
                                              ),
                                            );
                                            await _refreshSplitSummary();
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 12,
                                            ),
                                            decoration: BoxDecoration(
                                              color: cardBg,
                                              border: Border.all(
                                                color: borderColor,
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                const Icon(
                                                  Icons.call_split_rounded,
                                                  size: 18,
                                                  color: heroGreen,
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Text(
                                                    _owedToMe > 0 && _iOwe > 0
                                                        ? 'Owed ${maskAmt('₹${_formatAmount(_owedToMe)}')} · You owe ${maskAmt('₹${_formatAmount(_iOwe)}')}'
                                                        : _owedToMe > 0
                                                        ? 'Friends owe you ${maskAmt('₹${_formatAmount(_owedToMe)}')}'
                                                        : 'You owe ${maskAmt('₹${_formatAmount(_iOwe)}')} in splits',
                                                    style: const TextStyle(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: textDark,
                                                    ),
                                                  ),
                                                ),
                                                const Text(
                                                  'Settle →',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w800,
                                                    color: heroGreen,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 18),
                                      ]
                                    : const <Widget>[],
                              'week' => <Widget>[
                                _buildThisWeekCard(provider),
                                const SizedBox(height: 18),
                                ..._buildInsightsCard(provider),
                              ],
                              'recent' => <Widget>[
                                _buildRecentTransactionsCard(
                                  context,
                                  recentTxns,
                                ),
                                const SizedBox(height: 24),
                              ],
                              _ => const <Widget>[],
                            },
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  // ─── Segmented Progress Bar ───
  Widget _buildSegmentedProgressBar({
    required double spent,
    required double limit,
    required Color spentColor,
    required Color remainColor,
  }) {
    const totalSegments = 18;
    final ratio = limit > 0
        ? (spent / limit).clamp(0.0, 1.0)
        : (spent > 0 ? 1.0 : 0.0);
    final filledSegments = (ratio * totalSegments).round();

    return Row(
      children: List.generate(totalSegments, (index) {
        final isFilled = index < filledSegments;
        return Expanded(
          child: Container(
            height: 10,
            margin: EdgeInsets.only(right: index < totalSegments - 1 ? 2.5 : 0),
            color: isFilled ? spentColor : remainColor,
          ),
        );
      }),
    );
  }

  // ─── Quick Action Box ───
  Widget _buildQuickAction(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    const cardBg = Color(0xFFFBFAF6);
    const borderColor = Color(0xFFD9D3C5);
    const heroGreen = Color(0xFF14532D);
    const textDark = Color(0xFF1C1917);

    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Column(
          children: [
            Container(
              height: 56,
              decoration: BoxDecoration(
                color: cardBg,
                border: Border.all(color: borderColor, width: 1.0),
              ),
              child: Center(child: Icon(icon, color: heroGreen, size: 24)),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: textDark,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── This Week Card ───
  Widget _buildThisWeekCard(TransactionProvider provider) {
    const cardBg = Color(0xFFFBFAF6);
    const borderColor = Color(0xFFD9D3C5);
    const textDark = Color(0xFF1C1917);
    const textMuted = Color(0xFF66605B);
    const heroGreen = Color(0xFF14532D);
    const saffronOrange = Color(0xFFD97706);

    final now = DateTime.now();
    final weekStart = now.subtract(Duration(days: now.weekday - 1));
    final weekDays = List.generate(7, (i) => weekStart.add(Duration(days: i)));
    final dayTotals = List.generate(7, (i) {
      final day = weekDays[i];
      return provider.transactions
          .where(
            (t) =>
                SmartLedgerService.countsInAnalytics(t) &&
                t.type == TransactionType.expense &&
                t.date.year == day.year &&
                t.date.month == day.month &&
                t.date.day == day.day,
          )
          .fold<double>(0.0, (sum, t) => sum + t.amount);
    });

    final weekTotal = dayTotals.fold<double>(0.0, (sum, d) => sum + d);
    final maxSpend = dayTotals.fold<double>(
      100.0,
      (max, d) => d > max ? d : max,
    );
    final dayLabels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final currentDayIndex = now.weekday - 1;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cardBg,
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'THIS WEEK',
                style: TextStyle(
                  color: textMuted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
              Text(
                AmountPrivacyService.instance.maskText(
                  '₹${_formatAmount(weekTotal)}',
                ),
                style: const TextStyle(
                  color: textDark,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // 7 Day Bars
          SizedBox(
            height: 100,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(7, (i) {
                final isToday = i == currentDayIndex;
                final barHeight = (dayTotals[i] / maxSpend * 50).clamp(
                  6.0,
                  50.0,
                );
                final barColor = isToday ? saffronOrange : heroGreen;

                return Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        height: barHeight,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        color: barColor,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        dayLabels[i],
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: isToday
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: isToday ? textDark : textMuted,
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  /// Up to two data-backed insights, a win before a warning. Hidden while
  /// amounts are masked, since every insight quotes an amount.
  List<Widget> _buildInsightsCard(TransactionProvider provider) {
    if (AmountPrivacyService.instance.hideAmounts) return const [];
    final insights = SpendingInsightsEngine.build(
      provider.allTransactions,
      symbol: '₹',
    ).take(2).toList();
    if (insights.isEmpty) return const [];

    const cardBg = Color(0xFFFBFAF6);
    const borderColor = Color(0xFFD9D3C5);
    const textDark = Color(0xFF1C1917);
    const textMuted = Color(0xFF66605B);
    const heroGreen = Color(0xFF14532D);
    const saffronOrange = Color(0xFFD97706);

    return [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: cardBg,
          border: Border.all(color: borderColor, width: 1.0),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'INSIGHTS',
              style: TextStyle(
                color: textMuted,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
            for (final insight in insights) ...[
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 3,
                    height: 36,
                    color: insight.kind == InsightKind.win
                        ? heroGreen
                        : saffronOrange,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          insight.title,
                          style: const TextStyle(
                            color: textDark,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          insight.body,
                          style: const TextStyle(
                            color: textMuted,
                            fontSize: 12.5,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 18),
    ];
  }

  // ─── Recent Transactions Card ───
  Widget _buildRecentTransactionsCard(
    BuildContext context,
    List<Transaction> txns,
  ) {
    const cardBg = Color(0xFFFBFAF6);
    const borderColor = Color(0xFFD9D3C5);
    const textDark = Color(0xFF1C1917);
    const textMuted = Color(0xFF66605B);
    const sageTint = Color(0xFFDEE7DF);
    const heroGreen = Color(0xFF14532D);

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with View All
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Flexible(
                  child: Text(
                    'RECENT TRANSACTIONS',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: textMuted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const TransactionsScreen(),
                      ),
                    );
                  },
                  child: const Text(
                    'View all →',
                    style: TextStyle(
                      color: heroGreen,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: borderColor),

          if (txns.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Column(
                  children: [
                    const Icon(
                      Icons.receipt_long_outlined,
                      size: 36,
                      color: textMuted,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'No transactions yet',
                      style: TextStyle(
                        color: textDark,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Tap + to add an expense or sync SMS',
                      style: TextStyle(color: textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: txns.length,
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, color: borderColor),
              itemBuilder: (context, index) {
                final t = txns[index];
                final isIncome = t.type == TransactionType.income;
                final catIcon = CategoryIcons.getIcon(t.category);
                final amountPrefix = isIncome ? '+ ' : '- ';
                final amountColor = isIncome ? heroGreen : textDark;
                final dateLabel = DateFormat('MMM d').format(t.date);

                return InkWell(
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => TransactionDetailScreen(transaction: t),
                      ),
                    );
                    await _refreshSplitSummary();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        // Square Sage Tint Icon Container
                        Container(
                          width: 42,
                          height: 42,
                          color: sageTint,
                          child: Center(
                            child: Icon(
                              isIncome ? Icons.arrow_downward_rounded : catIcon,
                              color: heroGreen,
                              size: 20,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),

                        // Title & Subtitle
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t.merchantName.isNotEmpty
                                    ? t.merchantName
                                    : t.category,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: textDark,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '$dateLabel · ${t.bankName ?? 'UPI'}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Amount
                        Text(
                          '$amountPrefix${AmountPrivacyService.instance.maskText('₹${_formatAmount(t.amount)}')}',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: amountColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
