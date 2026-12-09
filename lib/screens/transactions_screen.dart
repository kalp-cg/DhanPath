import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';

import '../providers/transaction_provider.dart';
import '../models/transaction_model.dart';
import '../services/amount_privacy_service.dart';
import '../services/database_helper.dart';
import '../services/sms_service.dart';
import '../utils/category_icons.dart';
import 'transaction_detail_screen.dart';
import '../widgets/merchant_rule_prompt.dart';
import '../core/categories.dart';

class TransactionsScreen extends StatefulWidget {
  final int initialFilterIndex;
  const TransactionsScreen({super.key, this.initialFilterIndex = 0});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  int _activeFilter = 0; // 0: All, 1: Spent, 2: Income, 3: Cash
  bool _isSyncing = false;
  bool _selectionMode = false;
  final Set<int> _selectedIds = <int>{};

  Future<void> _bulkUpdateCategory(TransactionProvider provider) async {
    if (_selectedIds.isEmpty) return;
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFFFBFAF6),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: Categories.expense
              .map(
                (c) => ListTile(
                  title: Text(
                    c,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onTap: () => Navigator.pop(ctx, c),
                ),
              )
              .toList(),
        ),
      ),
    );
    if (picked == null) return;
    final db = await DatabaseHelper.instance.database;
    final ids = _selectedIds.toList();
    final placeholders = List.filled(ids.length, '?').join(',');
    await db.rawUpdate(
      'UPDATE transactions SET category = ? WHERE id IN ($placeholders)',
      [picked, ...ids],
    );
    setState(() {
      _selectionMode = false;
      _selectedIds.clear();
    });
    await provider.loadTransactions();
  }

  Future<void> _bulkSetExcluded(
    TransactionProvider provider,
    bool exclude,
  ) async {
    if (_selectedIds.isEmpty) return;
    final db = await DatabaseHelper.instance.database;
    final ids = _selectedIds.toList();
    final placeholders = List.filled(ids.length, '?').join(',');
    await db.rawUpdate(
      'UPDATE transactions SET excluded_from_analytics = ? WHERE id IN ($placeholders)',
      [exclude ? 1 : 0, ...ids],
    );
    setState(() {
      _selectionMode = false;
      _selectedIds.clear();
    });
    await provider.loadTransactions();
  }

  Future<void> _bulkDelete(TransactionProvider provider) async {
    if (_selectedIds.isEmpty) return;
    final db = await DatabaseHelper.instance.database;
    final ids = _selectedIds.toList();
    final placeholders = List.filled(ids.length, '?').join(',');
    await db.rawUpdate(
      'UPDATE transactions SET is_deleted = 1 WHERE id IN ($placeholders)',
      ids,
    );
    setState(() {
      _selectionMode = false;
      _selectedIds.clear();
    });
    await provider.loadTransactions();
  }

  Future<void> _syncSms() async {
    if (_isSyncing) return;
    setState(() => _isSyncing = true);
    try {
      final smsService = SmsService();
      final hasPerm = await smsService.requestPermissions();
      if (!hasPerm) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('SMS permission required to scan messages'),
            ),
          );
        }
        return;
      }
      await smsService.scanInbox();
      if (mounted) {
        await Provider.of<TransactionProvider>(
          context,
          listen: false,
        ).loadTransactions();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Transactions synced successfully')),
        );
      }
    } catch (e) {
      debugPrint('Sync error: $e');
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _formatAmount(double amount) {
    if (amount >= 100000) {
      return '${(amount / 100000).toStringAsFixed(1)}L';
    }
    if (amount >= 1000) {
      return NumberFormat('#,##,###').format(amount.round());
    }
    return amount.toStringAsFixed(amount == amount.roundToDouble() ? 0 : 2);
  }

  List<Transaction> _getFilteredTransactions(List<Transaction> txns) {
    var list = txns;

    // Filter by type
    if (_activeFilter == 1) {
      list = list.where((t) => t.type == TransactionType.expense).toList();
    } else if (_activeFilter == 2) {
      list = list.where((t) => t.type == TransactionType.income).toList();
    } else if (_activeFilter == 3) {
      list = list
          .where((t) => (t.bankName ?? '').toLowerCase().contains('cash'))
          .toList();
    }

    // Filter by search query
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list.where((t) {
        final merchant = t.merchantName.toLowerCase();
        final cat = t.category.toLowerCase();
        final bank = (t.bankName ?? '').toLowerCase();
        final amt = t.amount.toString();
        return merchant.contains(q) ||
            cat.contains(q) ||
            bank.contains(q) ||
            amt.contains(q);
      }).toList();
    }

    return list;
  }

  static final DateFormat _dayFormat = DateFormat('d MMM yyyy');
  static final DateFormat _timeFormat = DateFormat('h:mm a');

  // Memo: filtering + grouping reruns only when inputs change, not on every
  // unrelated rebuild (sync spinner, provider notifications).
  List<Transaction>? _memoSource;
  int _memoFilter = -1;
  String _memoQuery = '';
  List<_ListItem> _memoItems = const [];

  List<_ListItem> _listItems(List<Transaction> source) {
    if (identical(source, _memoSource) &&
        _memoFilter == _activeFilter &&
        _memoQuery == _searchQuery) {
      return _memoItems;
    }
    _memoSource = source;
    _memoFilter = _activeFilter;
    _memoQuery = _searchQuery;
    return _memoItems = _flatten(
      _getFilteredTransactions(source.where((t) => !t.isDeleted).toList())
        ..sort((a, b) => b.date.compareTo(a.date)),
    );
  }

  List<_ListItem> _flatten(List<Transaction> txns) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    final items = <_ListItem>[];
    DateTime? currentDay;
    int headerIndex = -1;
    double dayTotal = 0;
    for (final t in txns) {
      final day = DateTime(t.date.year, t.date.month, t.date.day);
      if (day != currentDay) {
        if (headerIndex >= 0) {
          items[headerIndex] = items[headerIndex].withTotal(dayTotal);
        }
        currentDay = day;
        dayTotal = 0;
        final label = day == today
            ? 'TODAY'
            : day == yesterday
            ? 'YESTERDAY'
            : _dayFormat.format(day).toUpperCase();
        headerIndex = items.length;
        items.add(_ListItem.header(label));
        items.add(_ListItem.row(t, firstInGroup: true));
      } else {
        items.add(_ListItem.row(t, firstInGroup: false));
      }
      if (t.type == TransactionType.expense) dayTotal += t.amount;
    }
    if (headerIndex >= 0) {
      items[headerIndex] = items[headerIndex].withTotal(dayTotal);
    }
    return items;
  }

  Widget _buildTxnRow(Transaction t) {
    const textDark = Color(0xFF1C1917);
    const textMuted = Color(0xFF66605B);
    const heroGreen = Color(0xFF14532D);
    const saffronOrange = Color(0xFFD97706);
    const sageTint = Color(0xFFDEE7DF);

    final isIncome = t.type == TransactionType.income;
    final needsCat =
        t.category.toLowerCase().contains('unknown') ||
        t.category.toLowerCase().contains('uncategorized') ||
        t.category.isEmpty;

    final timeStr = _timeFormat.format(t.date);
    final accountStr = t.bankName ?? 'UPI';

    return InkWell(
      onLongPress: t.id == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              setState(() {
                _selectionMode = true;
                _selectedIds.add(t.id!);
              });
            },
      onTap: () {
        if (_selectionMode && t.id != null) {
          setState(() {
            if (_selectedIds.contains(t.id!)) {
              _selectedIds.remove(t.id!);
              if (_selectedIds.isEmpty) _selectionMode = false;
            } else {
              _selectedIds.add(t.id!);
            }
          });
          return;
        }
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => TransactionDetailScreen(transaction: t),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            if (_selectionMode && t.id != null) ...[
              Icon(
                _selectedIds.contains(t.id!)
                    ? Icons.check_box_rounded
                    : Icons.check_box_outline_blank_rounded,
                color: _selectedIds.contains(t.id!) ? heroGreen : textMuted,
                size: 20,
              ),
              const SizedBox(width: 10),
            ],
            // Square Sage Icon Box
            Container(
              width: 42,
              height: 42,
              color: sageTint,
              child: Center(
                child: needsCat
                    ? const Text(
                        '?',
                        style: TextStyle(
                          color: heroGreen,
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                        ),
                      )
                    : Icon(
                        isIncome
                            ? Icons.arrow_downward_rounded
                            : CategoryIcons.getIcon(t.category),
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
                    needsCat
                        ? (t.merchantName.isNotEmpty
                              ? t.merchantName
                              : 'Unknown UPI')
                        : (t.merchantName.isNotEmpty
                              ? t.merchantName
                              : t.category),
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
                    needsCat ? 'Needs a category' : '$timeStr · $accountStr',
                    style: TextStyle(
                      fontSize: 12,
                      color: needsCat ? saffronOrange : textMuted,
                      fontWeight: needsCat ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),

            // Right Action / Amount
            if (needsCat)
              GestureDetector(
                onTap: () => _showCategoryPicker(t),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  color: saffronOrange,
                  child: const Text(
                    'SET CATEGORY',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              )
            else
              Text(
                '${isIncome ? '+ ' : '- '}${AmountPrivacyService.instance.maskText('₹${_formatAmount(t.amount)}')}',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: isIncome ? heroGreen : textDark,
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _showCategoryPicker(Transaction transaction) {
    const categories = Categories.expense;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      backgroundColor: const Color(0xFFFBFAF6),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 20, 20, 12),
                child: Text(
                  'SELECT CATEGORY',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: Color(0xFF66605B),
                  ),
                ),
              ),
              const Divider(height: 1, color: Color(0xFFD9D3C5)),
              ...categories.map((cat) {
                return ListTile(
                  title: Text(
                    cat,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1C1917),
                    ),
                  ),
                  leading: Icon(
                    CategoryIcons.getIcon(cat),
                    color: const Color(0xFF14532D),
                  ),
                  onTap: () async {
                    Navigator.pop(ctx);
                    final updated = transaction.copyWith(category: cat);
                    final provider = Provider.of<TransactionProvider>(
                      context,
                      listen: false,
                    );
                    final messenger = ScaffoldMessenger.of(context);
                    final saved = await provider.updateTransaction(updated);
                    if (saved) {
                      await offerMerchantRule(
                        messenger: messenger,
                        provider: provider,
                        merchant: transaction.merchantName,
                        category: cat,
                      );
                    }
                    if (!saved && mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            Provider.of<TransactionProvider>(
                                  context,
                                  listen: false,
                                ).errorMessage ??
                                'Could not update the category.',
                          ),
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.zero,
                          ),
                        ),
                      );
                    }
                  },
                );
              }),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    const canvasBg = Color(0xFFF5F2EB);
    const cardBg = Color(0xFFFBFAF6);
    const textDark = Color(0xFF1C1917);
    const textMuted = Color(0xFF66605B);
    const heroGreen = Color(0xFF14532D);
    const borderColor = Color(0xFFD9D3C5);

    final now = DateTime.now();
    final monthBadge = DateFormat('MMM').format(now).toUpperCase();

    return Scaffold(
      backgroundColor: canvasBg,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: AmountPrivacyService.instance,
          builder: (context, _) => Consumer<TransactionProvider>(
            builder: (context, provider, child) {
              final items = _listItems(provider.transactions);

              return RefreshIndicator(
                color: heroGreen,
                backgroundColor: cardBg,
                onRefresh: _syncSms,
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // ─── 1. TOP BAR ───
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Activity',
                                    style: TextStyle(
                                      fontSize: 26,
                                      fontWeight: FontWeight.w800,
                                      color: textDark,
                                      letterSpacing: -0.5,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: _selectionMode
                                          ? 'Cancel selection'
                                          : 'Select multiple',
                                      icon: Icon(
                                        _selectionMode
                                            ? Icons.close_rounded
                                            : Icons.checklist_rounded,
                                        size: 20,
                                        color: _selectionMode
                                            ? const Color(0xFFD97706)
                                            : textDark,
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _selectionMode = !_selectionMode;
                                          if (!_selectionMode) {
                                            _selectedIds.clear();
                                          }
                                        });
                                      },
                                    ),
                                    GestureDetector(
                                      onTap: _isSyncing ? null : _syncSms,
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
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: cardBg,
                                        border: Border.all(
                                          color: borderColor,
                                          width: 1.0,
                                        ),
                                      ),
                                      child: Text(
                                        monthBadge,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: textDark,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),

                            const SizedBox(height: 16),

                            // ─── 2. SEARCH INPUT ───
                            Container(
                              height: 48,
                              decoration: BoxDecoration(
                                color: cardBg,
                                border: Border.all(
                                  color: borderColor,
                                  width: 1.0,
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    child: Icon(
                                      Icons.search,
                                      color: textMuted,
                                      size: 20,
                                    ),
                                  ),
                                  Expanded(
                                    child: TextField(
                                      controller: _searchController,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        color: textDark,
                                      ),
                                      decoration: const InputDecoration(
                                        hintText: 'Search merchant or amount',
                                        hintStyle: TextStyle(
                                          color: textMuted,
                                          fontSize: 14,
                                        ),
                                        border: InputBorder.none,
                                        enabledBorder: InputBorder.none,
                                        focusedBorder: InputBorder.none,
                                        contentPadding: EdgeInsets.symmetric(
                                          vertical: 12,
                                        ),
                                      ),
                                      onChanged: (val) =>
                                          setState(() => _searchQuery = val),
                                    ),
                                  ),
                                  if (_searchQuery.isNotEmpty)
                                    IconButton(
                                      icon: const Icon(
                                        Icons.close,
                                        size: 18,
                                        color: textMuted,
                                      ),
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() => _searchQuery = '');
                                      },
                                    ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 14),

                            // ─── 3. FILTER TABS (All / Spent / Income / Cash) ───
                            Row(
                              children: [
                                _buildFilterButton('All', index: 0),
                                const SizedBox(width: 8),
                                _buildFilterButton('Spent', index: 1),
                                const SizedBox(width: 8),
                                _buildFilterButton('Income', index: 2),
                                const SizedBox(width: 8),
                                _buildFilterButton('Cash', index: 3),
                              ],
                            ),

                            if (_selectionMode) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: cardBg,
                                  border: Border.all(color: heroGreen),
                                ),
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      '${_selectedIds.length} SELECTED',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: heroGreen,
                                      ),
                                    ),
                                    OutlinedButton(
                                      onPressed: () =>
                                          _bulkUpdateCategory(provider),
                                      style: OutlinedButton.styleFrom(
                                        shape: const RoundedRectangleBorder(
                                          borderRadius: BorderRadius.zero,
                                        ),
                                      ),
                                      child: const Text(
                                        'CATEGORY',
                                        style: TextStyle(fontSize: 11),
                                      ),
                                    ),
                                    OutlinedButton(
                                      onPressed: () =>
                                          _bulkSetExcluded(provider, true),
                                      style: OutlinedButton.styleFrom(
                                        shape: const RoundedRectangleBorder(
                                          borderRadius: BorderRadius.zero,
                                        ),
                                      ),
                                      child: const Text(
                                        'EXCLUDE',
                                        style: TextStyle(fontSize: 11),
                                      ),
                                    ),
                                    OutlinedButton(
                                      onPressed: () => _bulkDelete(provider),
                                      style: OutlinedButton.styleFrom(
                                        side: const BorderSide(
                                          color: Color(0xFFDC2626),
                                        ),
                                        shape: const RoundedRectangleBorder(
                                          borderRadius: BorderRadius.zero,
                                        ),
                                      ),
                                      child: const Text(
                                        'DELETE',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Color(0xFFDC2626),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],

                            const SizedBox(height: 20),
                          ],
                        ),
                      ),
                    ),
                    if (items.isEmpty)
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        sliver: SliverToBoxAdapter(
                          child: Container(
                            padding: const EdgeInsets.all(32),
                            color: cardBg,
                            child: const Center(
                              child: Text(
                                'No transactions found',
                                style: TextStyle(
                                  color: textMuted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      )
                    else
                      // Lazy: only rows on screen are built, so history size
                      // does not affect frame time.
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        sliver: SliverList.builder(
                          itemCount: items.length,
                          itemBuilder: (context, i) {
                            final item = items[i];
                            if (item.header != null) {
                              return Padding(
                                padding: EdgeInsets.only(
                                  bottom: 8,
                                  top: i == 0 ? 0 : 18,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      item.header!,
                                      style: const TextStyle(
                                        color: textMuted,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.8,
                                      ),
                                    ),
                                    if (item.dayTotal > 0)
                                      Text(
                                        AmountPrivacyService.instance.maskText(
                                          '₹${_formatAmount(item.dayTotal)}',
                                        ),
                                        style: const TextStyle(
                                          color: textDark,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            }
                            const side = BorderSide(
                              color: borderColor,
                              width: 1.0,
                            );
                            return DecoratedBox(
                              decoration: BoxDecoration(
                                color: cardBg,
                                border: Border(
                                  left: side,
                                  right: side,
                                  top: item.firstInGroup
                                      ? side
                                      : BorderSide.none,
                                  bottom: side,
                                ),
                              ),
                              child: _buildTxnRow(item.txn!),
                            );
                          },
                        ),
                      ),
                    const SliverToBoxAdapter(child: SizedBox(height: 40)),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildFilterButton(String label, {required int index}) {
    final isSelected = _activeFilter == index;
    const heroGreen = Color(0xFF14532D);
    const cardBg = Color(0xFFFBFAF6);
    const textDark = Color(0xFF1C1917);
    const borderColor = Color(0xFFD9D3C5);

    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _activeFilter = index);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? heroGreen : cardBg,
            border: Border.all(
              color: isSelected ? heroGreen : borderColor,
              width: 1.0,
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: isSelected ? Colors.white : textDark,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ListItem {
  final String? header;
  final double dayTotal;
  final Transaction? txn;
  final bool firstInGroup;

  const _ListItem._(this.header, this.dayTotal, this.txn, this.firstInGroup);
  const _ListItem.header(String label) : this._(label, 0, null, false);
  const _ListItem.row(Transaction t, {required bool firstInGroup})
    : this._(null, 0, t, firstInGroup);

  _ListItem withTotal(double total) =>
      _ListItem._(header, total, txn, firstInGroup);
}
