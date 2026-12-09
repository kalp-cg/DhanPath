import '../models/transaction_model.dart';
import 'database_helper.dart';
import 'rule_service.dart';

/// Paginated dry-run preview & transactional batch execution for past transactions.
class RuleBatchService {
  static const int pageSize = 500;
  static const int writeChunkSize = 50;

  final DatabaseHelper _dbHelper;
  final RuleService _ruleService;
  final RuleEngine _engine = RuleEngine.instance;

  RuleBatchService({
    DatabaseHelper? dbHelper,
    RuleService? ruleService,
  }) : _dbHelper = dbHelper ?? DatabaseHelper.instance,
       _ruleService = ruleService ?? RuleService();

  /// Dry-run [rule] across all live transactions without mutating the DB.
  Future<RuleDryRunResult> previewRule(
    Rule rule, {
    int maxSamples = 20,
  }) {
    // Evaluate even if toggled off when explicitly requested via preview,
    // by treating a copy with enabled=true for dry run inspection.
    final previewCopy = rule.copyWith(enabled: true);
    return previewRules([previewCopy], maxSamples: maxSamples);
  }

  /// Dry-run all active rules across live transactions without mutating the DB.
  Future<RuleDryRunResult> previewAllActiveRules({int maxSamples = 20}) async {
    final active = (await _ruleService.getRules()).where((r) => r.enabled).toList();
    return previewRules(active, maxSamples: maxSamples);
  }

  /// Dry-run [rules] across all live transactions without mutating the DB.
  Future<RuleDryRunResult> previewRules(
    List<Rule> rules, {
    int maxSamples = 20,
  }) async {
    final upTo = await _dbHelper.getMaxLiveTransactionId();
    if (upTo == null) {
      return const RuleDryRunResult(
        totalScanned: 0,
        totalMatched: 0,
        totalWouldBlock: 0,
        totalWouldUpdate: 0,
      );
    }

    final samples = <RuleDiffSample>[];
    var totalScanned = 0;
    var totalMatched = 0;
    var totalWouldBlock = 0;
    var afterId = 0;

    while (true) {
      final page = await _dbHelper.getTransactionsPageAfter(
        afterId,
        upTo,
        pageSize,
      );
      if (page.isEmpty) break;
      afterId = page.last.id!;

      final pageIds = page.map((t) => t.id!).toList();
      final tagsByTxn = await _dbHelper.getTagNamesForTransactions(pageIds);
      final splitIds = await _dbHelper.getSplitLinkedTransactionIds(pageIds);

      for (final tx in page) {
        totalScanned++;
        final eval = _engine.evaluate(tx, rules, allowBlock: true);

        if (eval.isBlocked) {
          totalMatched++;
          totalWouldBlock++;
          if (samples.length < maxSamples) {
            samples.add(
              RuleDiffSample(
                original: tx,
                modified: null,
                isBlock: true,
              ),
            );
          }
          continue;
        }

        final guardedTx = _guardSplitBill(tx, eval.transaction, splitIds);
        final entityChanged = _hasEntityDiff(tx, guardedTx);

        final existingTags = tagsByTxn[tx.id!] ?? const <String>[];
        final tagDiffs = _computeTagDiffLabels(
          existingTags,
          add: eval.tagsToAdd,
          remove: eval.tagsToRemove,
        );

        if (entityChanged || tagDiffs.isNotEmpty) {
          totalMatched++;
          if (samples.length < maxSamples) {
            samples.add(
              RuleDiffSample(
                original: tx,
                modified: guardedTx,
                isBlock: false,
                tagChanges: tagDiffs,
              ),
            );
          }
        }
      }
    }

    return RuleDryRunResult(
      totalScanned: totalScanned,
      totalMatched: totalMatched,
      totalWouldBlock: totalWouldBlock,
      totalWouldUpdate: totalMatched - totalWouldBlock,
      samples: samples,
    );
  }

  /// Applies [rule] (or all active rules when [rule] is null) across past live rows.
  Future<RuleBatchResult> applyToPast({
    Rule? rule,
    bool onlyUncategorized = false,
    void Function(int processed, int total)? onProgress,
  }) async {
    final targetRules = rule != null
        ? [rule]
        : (await _ruleService.getRules()).where((r) => r.enabled).toList();
    if (targetRules.isEmpty) {
      return const RuleBatchResult(totalProcessed: 0, totalUpdated: 0);
    }

    final upTo = await _dbHelper.getMaxLiveTransactionId();
    if (upTo == null) {
      return const RuleBatchResult(totalProcessed: 0, totalUpdated: 0);
    }
    final total = await _dbHelper.countLiveTransactions();
    final db = await _dbHelper.database;

    var scanned = 0;
    var totalProcessed = 0;
    var totalUpdated = 0;
    var totalDeleted = 0;
    final errors = <String>[];
    var afterId = 0;

    final pending = <Future<bool> Function(dynamic txn)>[];
    final pendingIsDelete = <bool>[];

    Future<void> flush() async {
      if (pending.isEmpty) return;
      final batch = List<Future<bool> Function(dynamic)>.from(pending);
      final deleteFlags = List<bool>.from(pendingIsDelete);
      pending.clear();
      pendingIsDelete.clear();

      try {
        final results = await db.transaction((txn) async {
          final flags = <bool>[];
          for (final op in batch) {
            flags.add(await op(txn));
          }
          return flags;
        });
        for (var i = 0; i < results.length; i++) {
          if (results[i]) {
            if (deleteFlags[i]) {
              totalDeleted++;
            } else {
              totalUpdated++;
            }
          }
        }
      } catch (e) {
        // Fallback row-by-row so one bad row doesn't spoil the chunk
        for (var i = 0; i < batch.length; i++) {
          try {
            final ok = await db.transaction((txn) => batch[i](txn));
            if (ok) {
              if (deleteFlags[i]) {
                totalDeleted++;
              } else {
                totalUpdated++;
              }
            }
          } catch (rowErr) {
            errors.add('Failed to update transaction: $rowErr');
          }
        }
      }
    }

    while (true) {
      final page = await _dbHelper.getTransactionsPageAfter(
        afterId,
        upTo,
        pageSize,
      );
      if (page.isEmpty) break;
      afterId = page.last.id!;

      final pageIds = page.map((t) => t.id!).toList();
      final tagsByTxn = await _dbHelper.getTagNamesForTransactions(pageIds);
      final splitIds = await _dbHelper.getSplitLinkedTransactionIds(pageIds);

      for (final tx in page) {
        scanned++;
        onProgress?.call(scanned, total > scanned ? total : scanned);

        if (onlyUncategorized && !transactionAwaitsRuleCategory(tx)) {
          continue;
        }
        totalProcessed++;

        final eval = _engine.evaluate(tx, targetRules, allowBlock: true);

        if (eval.isBlocked) {
          final id = tx.id!;
          pending.add((txn) async {
            final count = await txn.update(
              'transactions',
              {'is_deleted': 1},
              where: 'id = ? AND is_deleted = 0',
              whereArgs: [id],
            );
            await txn.delete(
              'rule_applications',
              where: 'transaction_id = ?',
              whereArgs: [id],
            );
            return count > 0;
          });
          pendingIsDelete.add(true);
        } else {
          final guardedTx = _guardSplitBill(tx, eval.transaction, splitIds);
          final entityChanged = _hasEntityDiff(tx, guardedTx);
          final existingTags = tagsByTxn[tx.id!] ?? const <String>[];
          final tagDiffs = _computeTagDiffLabels(
            existingTags,
            add: eval.tagsToAdd,
            remove: eval.tagsToRemove,
          );

          if (entityChanged || tagDiffs.isNotEmpty) {
            final apps = eval.applications
                .where((a) => a.ruleId > 0)
                .map(
                  (a) => RuleApplicationRecord(
                    ruleId: a.ruleId,
                    ruleName: a.ruleName,
                    transactionId: tx.id!,
                    fieldsModified: _filterGuardedMods(
                      a.fieldsModified,
                      tx,
                      guardedTx,
                      eval.transaction,
                    ),
                    appliedAt: a.appliedAt,
                  ),
                )
                .where((a) => a.fieldsModified.isNotEmpty)
                .toList();

            pending.add((txn) async {
              var wrote = false;
              if (entityChanged) {
                final updated = await txn.update(
                  'transactions',
                  guardedTx.toMap(),
                  where: 'id = ?',
                  whereArgs: [tx.id!],
                );
                if (updated > 0) wrote = true;
              }
              if (eval.hasTagChanges) {
                final tagsChanged = await _dbHelper.ensureAndApplyTagChanges(
                  tx.id!,
                  add: eval.tagsToAdd,
                  remove: eval.tagsToRemove,
                  executor: txn,
                );
                if (tagsChanged) wrote = true;
              }
              if (wrote && apps.isNotEmpty) {
                await _dbHelper.insertRuleApplications(
                  apps.map((a) => a.toMap()).toList(),
                  executor: txn,
                );
              }
              return wrote;
            });
            pendingIsDelete.add(false);
          }
        }

        if (pending.length >= writeChunkSize) {
          await flush();
        }
      }
      await flush();
    }

    _ruleService.invalidateCache();
    return RuleBatchResult(
      totalProcessed: totalProcessed,
      totalUpdated: totalUpdated,
      totalDeleted: totalDeleted,
      errors: errors,
    );
  }

  /// Split-linked rows keep their expense type so split ledgers never break.
  Transaction _guardSplitBill(
    Transaction original,
    Transaction ruleResult,
    Set<int> splitIds,
  ) {
    if (original.id != null &&
        splitIds.contains(original.id) &&
        ruleResult.type != original.type) {
      return ruleResult.copyWith(type: original.type);
    }
    return ruleResult;
  }

  List<FieldModification> _filterGuardedMods(
    List<FieldModification> mods,
    Transaction original,
    Transaction guarded,
    Transaction raw,
  ) {
    if (guarded.type == raw.type) return mods;
    return mods.where((m) => m.field != RuleField.type).toList();
  }

  bool _hasEntityDiff(Transaction a, Transaction b) {
    return a.category != b.category ||
        a.merchantName != b.merchantName ||
        a.description != b.description ||
        a.type != b.type ||
        a.bankName != b.bankName ||
        a.accountNumber != b.accountNumber ||
        a.fromAccount != b.fromAccount ||
        a.toAccount != b.toAccount ||
        a.isRecurring != b.isRecurring ||
        a.balance != b.balance;
  }

  List<String> _computeTagDiffLabels(
    List<String> existingTags, {
    required List<String> add,
    required List<String> remove,
  }) {
    final existingLower = existingTags.map((e) => e.toLowerCase()).toSet();
    final diffs = <String>[];
    for (final tag in add) {
      if (!existingLower.contains(tag.toLowerCase())) {
        diffs.add('+$tag');
      }
    }
    for (final tag in remove) {
      if (existingLower.contains(tag.toLowerCase())) {
        diffs.add('-$tag');
      }
    }
    return diffs;
  }
}
