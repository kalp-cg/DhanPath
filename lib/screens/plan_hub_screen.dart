import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/budget_service.dart';
import '../services/subscription_spotter_service.dart';
import 'budgets_screen.dart';
import 'challenges_screen.dart';
import 'credit_cards_screen.dart';
import 'emi_tracker_screen.dart';
import 'loans_screen.dart';
import 'manage_accounts_screen.dart';
import 'monthly_budget_screen.dart';
import 'net_worth_screen.dart';
import 'recurring_bills_screen.dart';
import 'savings_goals_screen.dart';
import 'trips_screen.dart';

class PlanHubScreen extends StatefulWidget {
  const PlanHubScreen({super.key});

  @override
  State<PlanHubScreen> createState() => _PlanHubScreenState();
}

class _PlanHubScreenState extends State<PlanHubScreen> {
  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const saffron = Color(0xFFD97706);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);

  final _budgetService = BudgetService();
  final _subSpotter = SubscriptionSpotterService();

  SafeToSpendSnapshot? _safeToSpend;
  Map<String, double> _budgetSummary = {'budget': 0.0, 'spent': 0.0};
  BudgetCycleConfig _cycleConfig = const BudgetCycleConfig();
  List<DetectedSubscription> _spottedSubs = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final month = DateFormat('yyyy-MM').format(DateTime.now());
    final sts = await _budgetService.calculateSafeToSpend();
    final budgetSum = await _budgetService.getTotalBudgetVsSpending(month);
    final cfg = await BudgetService.getCycleConfig();
    final subs = await _subSpotter.spotSubscriptions();
    if (!mounted) return;
    setState(() {
      _safeToSpend = sts;
      _budgetSummary = budgetSum;
      _cycleConfig = cfg;
      _spottedSubs = subs;
      _loading = false;
    });
  }

  String _fmt(double v) => '₹${NumberFormat('#,##,##0.##').format(v)}';

  @override
  Widget build(BuildContext context) {
    final sts = _safeToSpend;
    final budgetAmt = _budgetSummary['budget'] ?? 0.0;
    final spentAmt = _budgetSummary['spent'] ?? 0.0;
    final ratio = budgetAmt > 0 ? (spentAmt / budgetAmt).clamp(0.0, 1.0) : 0.0;

    return Scaffold(
      backgroundColor: canvasBg,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: heroGreen))
            : RefreshIndicator(
                color: heroGreen,
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          'Plan',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: textDark,
                          ),
                        ),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: borderColor),
                            backgroundColor: cardBg,
                            shape: const RoundedRectangleBorder(
                              borderRadius: BorderRadius.zero,
                            ),
                          ),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const MonthlyBudgetScreen(),
                            ),
                          ).then((_) => _load()),
                          child: const Text(
                            'CYCLES & LIMITS',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: heroGreen,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // ── Safe-to-Spend Hero ──
                    Container(
                      padding: const EdgeInsets.all(18),
                      color: heroGreen,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'SAFE TO SPEND',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: Colors.white70,
                            ),
                          ),
                          const SizedBox(height: 6),
                          if (sts != null && sts.hasConfiguredAccounts) ...[
                            Text(
                              _fmt(sts.safeToSpend),
                              style: TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                color: sts.isPositive
                                    ? Colors.white
                                    : const Color(0xFFFDE68A),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 14,
                              runSpacing: 4,
                              children: [
                                Text(
                                  'Bank/Cash: ${_fmt(sts.liquidTotal)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.white,
                                  ),
                                ),
                                Text(
                                  'Cards Due: -${_fmt(sts.unpaidCardDues)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFFFDE68A),
                                  ),
                                ),
                                Text(
                                  'Bills Due: -${_fmt(sts.upcomingBills)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFFFDE68A),
                                  ),
                                ),
                              ],
                            ),
                          ] else ...[
                            const Text(
                              'Add account balances to calculate Safe-to-Spend',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(color: Colors.white),
                                shape: const RoundedRectangleBorder(
                                  borderRadius: BorderRadius.zero,
                                ),
                              ),
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const ManageAccountsScreen(),
                                ),
                              ).then((_) => _load()),
                              child: const Text(
                                'SET ACCOUNT BALANCES',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    // ── Monthly Budget Overview ──
                    InkWell(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const BudgetsScreen(),
                        ),
                      ).then((_) => _load()),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cardBg,
                          border: Border.all(color: borderColor),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Expanded(
                                  child: Text(
                                    'BUDGET PROGRESS',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.7,
                                      color: textMuted,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _cycleConfig.cycleType == 'last_working_day'
                                      ? 'Last Working Day'
                                      : _cycleConfig.cycleType == 'weekly'
                                      ? 'Weekly Cycle'
                                      : 'Day ${_cycleConfig.repeatAnchor}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: heroGreen,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              budgetAmt > 0
                                  ? '${_fmt(spentAmt)} of ${_fmt(budgetAmt)}'
                                  : 'No category limits configured yet',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: textDark,
                              ),
                            ),
                            if (budgetAmt > 0) ...[
                              const SizedBox(height: 8),
                              LinearProgressIndicator(
                                value: ratio,
                                minHeight: 7,
                                borderRadius: BorderRadius.zero,
                                backgroundColor: const Color(0xFFDEE7DF),
                                color: spentAmt > budgetAmt
                                    ? saffron
                                    : heroGreen,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 16),

                    // ── Quick Modules Grid ──
                    const Text(
                      'PLANNING SUITE',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: textMuted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _moduleTile(
                          'Recurring Bills',
                          Icons.autorenew_outlined,
                          () => _openScreen(const RecurringBillsScreen()),
                        ),
                        _moduleTile(
                          'Savings Goals',
                          Icons.savings_outlined,
                          () => _openScreen(const SavingsGoalsScreen()),
                        ),
                        _moduleTile(
                          'Challenges',
                          Icons.emoji_events_outlined,
                          () => _openScreen(const ChallengesScreen()),
                        ),
                        _moduleTile(
                          'Net Worth',
                          Icons.account_balance_wallet_outlined,
                          () => _openScreen(const NetWorthScreen()),
                        ),
                        _moduleTile(
                          'Credit Cards',
                          Icons.credit_card_outlined,
                          () => _openScreen(const CreditCardsScreen()),
                        ),
                        _moduleTile(
                          'EMI Tracker',
                          Icons.payments_outlined,
                          () => _openScreen(const EmiTrackerScreen()),
                        ),
                        _moduleTile(
                          'Loans & Claims',
                          Icons.handshake_outlined,
                          () => _openScreen(const LoansScreen()),
                        ),
                        _moduleTile(
                          'Trips & Events',
                          Icons.flight_takeoff_outlined,
                          () => _openScreen(const TripsScreen()),
                        ),
                      ],
                    ),

                    const SizedBox(height: 18),

                    // ── Detected Subscriptions ──
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'DETECTED SUBSCRIPTIONS (${_spottedSubs.length})',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: textMuted,
                            ),
                          ),
                        ),
                        if (_spottedSubs.isNotEmpty)
                          Text(
                            '~${_fmt(_spottedSubs.fold(0.0, (s, x) => s + x.monthlyEquivalent))}/mo',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: heroGreen,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_spottedSubs.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cardBg,
                          border: Border.all(color: borderColor),
                        ),
                        child: const Text(
                          'Recurring charges (Netflix, SIP, utility autopays, price hikes) appear automatically after 2+ matching cycles.',
                          style: TextStyle(fontSize: 12, color: textMuted),
                        ),
                      )
                    else
                      ..._spottedSubs.take(6).map((sub) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cardBg,
                            border: Border.all(
                              color: sub.hasPriceHike ? saffron : borderColor,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      sub.merchantName,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: textDark,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${_fmt(sub.latestAmount)} · ${sub.cadenceLabel}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: heroGreen,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    'Next est. ${DateFormat('dd MMM').format(sub.nextExpectedDate)}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: textMuted,
                                    ),
                                  ),
                                  if (sub.isUpiAutopay)
                                    const Text(
                                      '· UPI AUTOPAY',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: heroGreen,
                                      ),
                                    ),
                                  if (sub.hasPriceHike)
                                    Text(
                                      '· HIKE +${_fmt(sub.priceDelta!)}',
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: saffron,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: () async {
                                    await _subSpotter.saveAsRecurringBill(sub);
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        backgroundColor: heroGreen,
                                        content: Text(
                                          'Saved ${sub.merchantName} to Recurring Bills.',
                                        ),
                                      ),
                                    );
                                    await _load();
                                  },
                                  child: const Text(
                                    'TRACK IN RECURRING BILLS',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: heroGreen,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                  ],
                ),
              ),
      ),
    );
  }

  Future<void> _openScreen(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) await _load();
  }

  Widget _moduleTile(String label, IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: cardBg,
          border: Border.all(color: borderColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: heroGreen),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: textDark,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
