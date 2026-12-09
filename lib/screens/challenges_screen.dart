import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../core/categories.dart';
import '../services/achievements_service.dart';
import '../services/budget_service.dart';
import '../services/database_helper.dart';

class ChallengesScreen extends StatefulWidget {
  const ChallengesScreen({super.key});

  @override
  State<ChallengesScreen> createState() => _ChallengesScreenState();
}

class _ChallengesScreenState extends State<ChallengesScreen> {
  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const saffron = Color(0xFFD97706);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);

  final _budgetService = BudgetService();
  List<ChallengeProgress> _challenges = [];
  List<Achievement> _achievements = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final items = await _budgetService.getChallengesWithProgress();
    final txns = await DatabaseHelper.instance.readAllTransactions();
    if (mounted) {
      setState(() {
        _challenges = items;
        _achievements = AchievementsService.compute(txns);
        _loading = false;
      });
    }
  }

  Future<void> _startChallengeDialog() async {
    String kind = 'no_spend_days';
    String category = Categories.expense.first;
    int lengthDays = 7;

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          backgroundColor: cardBg,
          title: const Text(
            'NEW SAVINGS CHALLENGE',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: heroGreen,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: kind,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Challenge Type',
                    border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'no_spend_days',
                      child: Text('Zero-Spend Days Streak'),
                    ),
                    DropdownMenuItem(
                      value: 'category_week',
                      child: Text('No-Spend Category Week'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDlgState(() => kind = v);
                  },
                ),
                if (kind == 'category_week') ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Category to Pause',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                    ),
                    items: Categories.expense
                        .map(
                          (c) => DropdownMenuItem(
                            value: c,
                            child: Text(c, overflow: TextOverflow.ellipsis),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDlgState(() => category = v);
                    },
                  ),
                ],
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: lengthDays,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Duration',
                    border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  ),
                  items: const [
                    DropdownMenuItem(value: 7, child: Text('7 Days')),
                    DropdownMenuItem(value: 14, child: Text('14 Days')),
                    DropdownMenuItem(value: 30, child: Text('30 Days')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDlgState(() => lengthDays = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('CANCEL'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: heroGreen,
                foregroundColor: Colors.white,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.zero,
                ),
              ),
              onPressed: () async {
                await _budgetService.createChallenge(
                  kind: kind,
                  categoryName: kind == 'category_week' ? category : null,
                  lengthDays: lengthDays,
                  targetDays: lengthDays,
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('START'),
            ),
          ],
        ),
      ),
    );
    if (created == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'Challenges',
          style: TextStyle(
            color: textDark,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        backgroundColor: canvasBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: textDark),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded, color: heroGreen, size: 26),
            onPressed: _startChallengeDialog,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: heroGreen))
          : CustomScrollView(
              slivers: [
                if (_challenges.isEmpty)
                  SliverToBoxAdapter(child: _buildEmptyChallenges())
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    sliver: SliverList.builder(
                      itemCount: _challenges.length,
                      itemBuilder: _buildChallengeCard,
                    ),
                  ),
                SliverToBoxAdapter(child: _buildAchievements()),
              ],
            ),
    );
  }

  Widget _buildAchievements() {
    final unlocked = _achievements.where((a) => a.unlocked).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ACHIEVEMENTS · $unlocked OF ${_achievements.length}',
            style: const TextStyle(
              color: textMuted,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 10),
          for (final a in _achievements)
            Semantics(
              label:
                  '${a.title}. ${a.description}. ${a.unlocked ? 'Earned' : '${(a.progress * 100).round()} percent'}',
              excludeSemantics: true,
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cardBg,
                  border: Border.all(
                    color: a.unlocked ? heroGreen : borderColor,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      color: a.unlocked ? heroGreen : const Color(0xFFE8EDE6),
                      child: Icon(
                        a.unlocked
                            ? Icons.emoji_events
                            : Icons.lock_outline_rounded,
                        size: 18,
                        color: a.unlocked ? saffron : textMuted,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            a.title,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: a.unlocked ? textDark : textMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            a.description,
                            style: const TextStyle(
                              fontSize: 12,
                              color: textMuted,
                            ),
                          ),
                          if (!a.unlocked) ...[
                            const SizedBox(height: 6),
                            LinearProgressIndicator(
                              value: a.progress,
                              minHeight: 4,
                              color: heroGreen,
                              backgroundColor: const Color(0xFFE8EDE6),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyChallenges() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.emoji_events_outlined, size: 52, color: textMuted),
            const SizedBox(height: 14),
            const Text(
              'Start a No-Spend Day streak or pause an impulse category',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: textMuted,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: heroGreen,
                foregroundColor: Colors.white,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.zero,
                ),
              ),
              onPressed: _startChallengeDialog,
              child: const Text('START CHALLENGE'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChallengeCard(BuildContext context, int idx) {
    final c = _challenges[idx];
    final title = c.kind == 'category_week'
        ? 'No ${c.categoryName ?? 'Spend'}'
        : 'No-Spend Days';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        border: Border.all(color: c.isCompleted ? heroGreen : borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: textDark,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                color: c.isCompleted
                    ? const Color(0xFFDEE7DF)
                    : const Color(0xFFFFFBEB),
                child: Text(
                  c.isCompleted
                      ? 'COMPLETED'
                      : '${c.passedDays}/${c.targetDays} DAYS',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: c.isCompleted ? heroGreen : saffron,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Best streak: ${c.currentStreak}d · Since ${DateFormat('dd MMM').format(c.startDate)}',
            style: const TextStyle(fontSize: 12, color: textMuted),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: c.days.map((d) {
              final bg = d.isFuture
                  ? canvasBg
                  : d.passed
                  ? heroGreen
                  : const Color(0xFFFEE2E2);
              final fg = d.isFuture
                  ? textMuted
                  : d.passed
                  ? Colors.white
                  : const Color(0xFFDC2626);
              return Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: bg,
                  border: Border.all(color: borderColor),
                ),
                child: Text(
                  '${d.date.day}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () async {
                await _budgetService.deleteChallenge(c.id);
                await _load();
              },
              child: const Text(
                'REMOVE',
                style: TextStyle(fontSize: 11, color: Color(0xFFDC2626)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
