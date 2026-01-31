import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/transaction_provider.dart';
import '../models/transaction_model.dart';
import '../services/sms_service.dart';
import '../services/database_helper.dart';
import '../widgets/transaction_card.dart';
import '../widgets/summary_card.dart';
import '../widgets/budget_summary_widget.dart';
import '../widgets/accounts_list_widget.dart';
import 'transaction_detail_screen.dart';
import 'subscriptions_screen.dart';
import 'transactions_screen.dart';
import 'add_transaction_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final SmsService _smsService = SmsService();

  @override
  void initState() {
    super.initState();
    _smsService.requestPermissions();
    _smsService.init();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<TransactionProvider>(
        context,
        listen: false,
      ).loadTransactions();
    });
  }

  // Calculate daily usage (excluding recurring/autopay/investments)
  double _calculateDailyUsage(List<Transaction> transactions) {
    final now = DateTime.now();
    final thisMonth = transactions.where(
      (t) =>
          t.date.year == now.year &&
          t.date.month == now.month &&
          t.type == TransactionType.expense && // ONLY count expenses
          !t.isRecurring &&
          !t.category.contains('IPO') &&
          t.category != 'Investment' &&
          !t.merchantName.toLowerCase().contains('ipo') &&
          !t.merchantName.toLowerCase().contains('sip') &&
          !t.merchantName.toLowerCase().contains('mutual') &&
          !_isAutoPayOrIpo(t),
    );

    double total = 0;
    for (var t in thisMonth) {
      total += t.amount;
    }
    return total;
  }

  // Calculate daily usage for transactions under 5k (excluding investments/SIPs)
  double _calculateDailyUsageUnder5k(List<Transaction> transactions) {
    final now = DateTime.now();

    // Filter transactions:
    // 1. Current month & year
    // 2. ONLY expense type
    // 3. Not recurring/IPO/Investment/SIP
    // 4. Amount <= 5000
    final validTransactions = transactions.where(
      (t) =>
          t.date.year == now.year &&
          t.date.month == now.month &&
          t.amount <= 5000 &&
          t.type == TransactionType.expense && // ONLY count expenses
          !t.isRecurring &&
          !t.category.contains('IPO') &&
          t.category != 'Investment' &&
          !t.merchantName.toLowerCase().contains('ipo') &&
          !t.merchantName.toLowerCase().contains('sip') &&
          !t.merchantName.toLowerCase().contains('mutual') &&
          !_isAutoPayOrIpo(t),
    );

    double total = 0;
    for (var t in validTransactions) {
      total += t.amount;
    }
    return total;
  }

  bool _isAutoPayOrIpo(Transaction t) {
    final body = (t.smsBody ?? '').toLowerCase();
    final merchant = t.merchantName.toLowerCase();

    if (body.contains('ipo') ||
        body.contains('mandate') ||
        body.contains('auto pay') ||
        body.contains('autopay') ||
        body.contains('recurring') ||
        body.contains('subscription') ||
        body.contains('si for') ||
        body.contains('standing instruction')) {
      return true;
    }

    if (merchant.contains('ipo') ||
        merchant.contains('mutual fund') ||
        merchant.contains('sip') ||
        merchant.contains('mandate')) {
      return true;
    }

    return false;
  }

  // Calculate recurring/autopay spending this month
  double _calculateRecurringSpending(List<Transaction> transactions) {
    final now = DateTime.now();
    final thisMonthRecurring = transactions.where(
      (t) =>
          t.date.year == now.year &&
          t.date.month == now.month &&
          t.isRecurring &&
          (t.type == TransactionType.expense ||
              t.type == TransactionType.credit),
    );

    return thisMonthRecurring.fold(0.0, (sum, t) => sum + t.amount);
  }

  Future<Map<String, dynamic>> _loadSubscriptionData() async {
    final subscriptionsData = await DatabaseHelper.instance
        .readActiveSubscriptions();
    final count = subscriptionsData.length;
    final total = subscriptionsData.fold<double>(
      0.0,
      (sum, sub) => sum + (sub['amount'] as num).toDouble(),
    );
    return {'count': count, 'total': total};
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: const Text('PennyWise'),
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => SettingsScreen()),
              );
            },
          ),
        ],
      ),
      body: Consumer<TransactionProvider>(
        builder: (context, provider, child) {
          if (provider.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          final dailyUsage = _calculateDailyUsage(provider.transactions);
          final dailyUsageUnder5k = _calculateDailyUsageUnder5k(
            provider.transactions,
          );
          final recurringSpending = _calculateRecurringSpending(
            provider.transactions,
          );
          final recentTransactions = provider.transactions.take(3).toList();

          return Stack(
            children: [
              SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 140),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Accounts List
                    const AccountsListWidget(),

                    // Daily Usage Cards Row
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          // 1. Original Daily Usage (All expenses - exclusions)
                          SizedBox(
                            width: MediaQuery.of(context).size.width * 0.85,
                            child: SummaryCard(
                              title: 'Daily Usage (This Month)',
                              amount: '₹${dailyUsage.abs().toStringAsFixed(2)}',
                              subtitle: 'Excludes IPO, AutoPay, Inv.',
                              backgroundColor: const Color(0xFFE3F2FD),
                              amountColor: const Color(
                                0xFFF44336,
                              ), // Spending is red usually
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        const TransactionsScreen(),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 12),

                          // 2. Small Spends (< 5k)
                          SizedBox(
                            width: MediaQuery.of(context).size.width * 0.85,
                            child: SummaryCard(
                              title: 'Small Spends (< 5k)',
                              amount:
                                  '₹${dailyUsageUnder5k.abs().toStringAsFixed(2)}',
                              subtitle: 'Daily expenses under ₹5000',
                              backgroundColor: const Color(
                                0xFFE8F5E9,
                              ), // Light Green bg
                              amountColor: const Color(
                                0xFF2E7D32,
                              ), // Dark Green text
                              onTap: () {
                                // Navigate to transactions with filter pre-set to "Daily (< 5k)" (index 3)
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        const TransactionsScreen(
                                          initialFilterIndex: 3,
                                        ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Recurring/AutoPay Spending Card
                    // Removed Recurring/AutoPay Card as requested
                    const SizedBox(height: 8),

                    // Budget Summary
                    const BudgetSummaryWidget(),

                    // Active Subscriptions Card
                    // Subscriptions Card (only show if there are subscriptions)
                    // Removed Active Subscriptions Card as requested
                    const SizedBox(height: 16),

                    // Recent Transactions Header
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Recent Transactions',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF212121),
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      const TransactionsScreen(),
                                ),
                              );
                            },
                            child: const Text('View All'),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 8),

                    // Recent Transactions List
                    if (recentTransactions.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(
                          child: Text(
                            'No transactions yet.\nTap the sync button to scan your SMS.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Color(0xFF757575),
                              fontSize: 14,
                            ),
                          ),
                        ),
                      )
                    else
                      ...recentTransactions.map(
                        (transaction) => TransactionCard(
                          transaction: transaction,
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => TransactionDetailScreen(
                                  transaction: transaction,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),

              // Floating Action Buttons
              Positioned(
                bottom: 16,
                right: 16,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // Add Transaction FAB (Small)
                    FloatingActionButton.small(
                      heroTag: 'add',
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const AddTransactionScreen(),
                          ),
                        );
                      },
                      backgroundColor: Theme.of(
                        context,
                      ).colorScheme.secondaryContainer,
                      foregroundColor: Theme.of(
                        context,
                      ).colorScheme.onSecondaryContainer,
                      child: const Icon(Icons.add),
                    ),
                    const SizedBox(height: 12),

                    // Sync FAB (Standard)
                    GestureDetector(
                      onLongPress: () {
                        // Show full resync dialog
                        showDialog(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text("Full Resync"),
                            content: const Text(
                              "This will reprocess all SMS messages from scratch. "
                              "Use this to fix issues caused by updated bank parsers.",
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text("Cancel"),
                              ),
                              FilledButton(
                                onPressed: () async {
                                  Navigator.pop(context);

                                  // Check permissions first
                                  bool hasPermission = await _smsService
                                      .requestPermissions();

                                  if (!hasPermission) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'SMS permission required',
                                          ),
                                        ),
                                      );
                                    }
                                    return;
                                  }

                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Starting full resync...',
                                        ),
                                      ),
                                    );
                                  }

                                  try {
                                    // Trigger scan and replace
                                    int count = await _smsService.scanInbox();
                                    if (context.mounted) {
                                      Provider.of<TransactionProvider>(
                                        context,
                                        listen: false,
                                      ).loadTransactions();
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Resynced $count transactions',
                                          ),
                                        ),
                                      );
                                    }
                                  } catch (e) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Error: ${e.toString()}',
                                          ),
                                        ),
                                      );
                                    }
                                  }
                                },
                                child: const Text("Resync All"),
                              ),
                            ],
                          ),
                        );
                      },
                      child: FloatingActionButton(
                        heroTag: 'sync',
                        onPressed: () async {
                          // Check permissions first
                          bool hasPermission = await _smsService
                              .requestPermissions();

                          if (!hasPermission) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'SMS permission required to scan messages',
                                  ),
                                  duration: Duration(seconds: 3),
                                ),
                              );
                            }
                            return;
                          }

                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Scanning inbox...'),
                              ),
                            );
                          }

                          try {
                            int count = await _smsService.scanInbox();
                            if (context.mounted) {
                              Provider.of<TransactionProvider>(
                                context,
                                listen: false,
                              ).loadTransactions();
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Scanned $count transactions'),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            }
                          } catch (e, stackTrace) {
                            print('SMS Scan Error: $e');
                            print('Stack trace: $stackTrace');
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Error scanning SMS: ${e.toString()}',
                                  ),
                                  duration: const Duration(seconds: 4),
                                  action: SnackBarAction(
                                    label: 'Details',
                                    onPressed: () {
                                      print('Full error: $e\n$stackTrace');
                                    },
                                  ),
                                ),
                              );
                            }
                          }
                        },
                        backgroundColor: Theme.of(
                          context,
                        ).colorScheme.primaryContainer,
                        foregroundColor: Theme.of(
                          context,
                        ).colorScheme.onPrimaryContainer,
                        child: const Icon(Icons.sync),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
