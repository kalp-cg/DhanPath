import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/transaction_model.dart';
import '../providers/transaction_provider.dart';
import '../services/database_helper.dart';
import '../services/export_service.dart';
import '../services/smart_ledger_service.dart';
import '../utils/financial_year.dart';
import 'pro_paywall_screen.dart';

/// Exports recorded transactions for a selected Indian financial year.
class TaxExportScreen extends StatefulWidget {
  const TaxExportScreen({super.key});

  @override
  State<TaxExportScreen> createState() => _TaxExportScreenState();
}

class _TaxExportScreenState extends State<TaxExportScreen> {
  int _selectedFYIndex = 0; // 0: current financial year, 1: previous year
  bool _taxDeductibleOnly = false;
  bool _isExporting = false;
  final ExportService _exportService = ExportService();
  Map<int, List<String>> _tagsById = const {};

  late DateTime _fyStartDate;
  late DateTime _fyEndDate;

  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);
  static const sageTint = Color(0xFFDEE7DF);

  @override
  void initState() {
    super.initState();
    _updateFYDates();
    _loadTags();
  }

  Future<void> _loadTags() async {
    try {
      final ids = context
          .read<TransactionProvider>()
          .transactions
          .map((t) => t.id)
          .whereType<int>()
          .toList();
      final tags = await DatabaseHelper.instance.getTagNamesForTransactions(
        ids,
      );
      if (mounted) setState(() => _tagsById = tags);
    } catch (_) {}
  }

  void _updateFYDates() {
    final range = financialYearFor(DateTime.now(), yearsAgo: _selectedFYIndex);
    _fyStartDate = range.startDate;
    _fyEndDate = range.endDate;
  }

  Future<void> _handleExport({required bool isPdf}) async {
    HapticFeedback.mediumImpact();

    if (isPdf) {
      final isPro = await ProPaywallScreen.show(
        context,
        triggerReason:
            'Financial-year PDF statements are a DhanPath Pro feature.',
      );
      if (isPro != true || !mounted) return;
    }

    setState(() => _isExporting = true);
    try {
      await _exportService.exportTransactions(
        startDate: _fyStartDate,
        endDate: _fyEndDate,
        isPdf: isPdf,
        taxDeductibleOnly: _taxDeductibleOnly,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: heroGreen,
            behavior: SnackBarBehavior.floating,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.zero,
            ),
            content: Text(
              '${isPdf ? "PDF statement" : "CSV transaction file"} generated successfully.',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export error: ${e.toString()}')),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        backgroundColor: canvasBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: textDark),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Financial Year Export',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: textDark,
          ),
        ),
      ),
      body: Consumer<TransactionProvider>(
        builder: (context, provider, child) {
          final txns = provider.transactions;

          final endExclusive = DateTime(
            _fyEndDate.year,
            _fyEndDate.month,
            _fyEndDate.day + 1,
          );
          final fyTxns = txns.where((t) {
            if (!SmartLedgerService.countsInAnalytics(t)) return false;
            if (t.date.isBefore(_fyStartDate) ||
                !t.date.isBefore(endExclusive)) {
              return false;
            }
            if (_taxDeductibleOnly) {
              return ExportService.isTaxDeductibleMatch(
                t,
                t.id != null ? (_tagsById[t.id!] ?? const []) : const [],
              );
            }
            return true;
          }).toList();
          final totalIncome = fyTxns
              .where((t) => t.type == TransactionType.income)
              .fold<double>(0, (sum, t) => sum + t.amount);
          final totalExpenses = fyTxns
              .where((t) => t.type == TransactionType.expense)
              .fold<double>(0, (sum, t) => sum + t.amount);

          return ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            children: [
              // Indian Financial Year Segmented Switcher
              Container(
                decoration: BoxDecoration(
                  color: cardBg,
                  border: Border.all(color: borderColor, width: 1.0),
                ),
                child: Row(
                  children: [
                    _buildFYTab(
                      0,
                      '${financialYearFor(DateTime.now()).label} (Current)',
                    ),
                    _buildFYTab(
                      1,
                      '${financialYearFor(DateTime.now(), yearsAgo: 1).label} (Previous)',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              // Scope filter: All vs Tax-Deductible / GST
              Container(
                decoration: BoxDecoration(
                  color: cardBg,
                  border: Border.all(color: borderColor, width: 1.0),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          if (_taxDeductibleOnly) {
                            setState(() => _taxDeductibleOnly = false);
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          color: !_taxDeductibleOnly
                              ? heroGreen
                              : Colors.transparent,
                          alignment: Alignment.center,
                          child: Text(
                            'All FY Records',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: !_taxDeductibleOnly
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: !_taxDeductibleOnly
                                  ? Colors.white
                                  : textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () async {
                          if (!_taxDeductibleOnly) {
                            setState(() => _taxDeductibleOnly = true);
                            await _loadTags();
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          color: _taxDeductibleOnly
                              ? heroGreen
                              : Colors.transparent,
                          alignment: Alignment.center,
                          child: Text(
                            'Tax / GST Tagged Only',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: _taxDeductibleOnly
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: _taxDeductibleOnly
                                  ? Colors.white
                                  : textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Financial year summary
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: cardBg,
                  border: Border.all(color: borderColor, width: 1.0),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        const Text(
                          'TOTAL RECORDED EXPENSES',
                          style: TextStyle(
                            color: textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          color: sageTint,
                          child: Text(
                            '${fyTxns.length} records',
                            style: const TextStyle(
                              color: heroGreen,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '₹${NumberFormat('#,##,##0.00', 'en_IN').format(totalExpenses)}',
                      style: const TextStyle(
                        color: textDark,
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Recorded expenses for this financial year',
                      style: TextStyle(color: textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _buildSummaryTile(
                title: 'Recorded income',
                subtitle: 'Transactions marked as income',
                amount:
                    '₹${NumberFormat('#,##,##0.00', 'en_IN').format(totalIncome)}',
                icon: Icons.south_west_rounded,
              ),
              const SizedBox(height: 10),
              const SizedBox(height: 12),
              const Text(
                'This report shows recorded transactions and does not determine tax eligibility, calculate deductions, or file an ITR. Review tax matters with a qualified professional.',
                style: TextStyle(color: textMuted, fontSize: 12, height: 1.4),
              ),
              const SizedBox(height: 28),

              // Export Buttons (PDF & Excel)
              if (_isExporting)
                const Center(child: CircularProgressIndicator(color: heroGreen))
              else ...[
                ElevatedButton.icon(
                  onPressed: () => _handleExport(isPdf: true),
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 20),
                  label: const Text(
                    'EXPORT PDF STATEMENT',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      letterSpacing: 0.5,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: heroGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.zero,
                    ),
                    elevation: 0,
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => _handleExport(isPdf: false),
                  icon: const Icon(Icons.table_chart_outlined, size: 20),
                  label: const Text(
                    'EXPORT CSV TRANSACTIONS',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      letterSpacing: 0.5,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: textDark,
                    side: const BorderSide(color: borderColor),
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.zero,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 24),
            ],
          );
        },
      ),
    );
  }

  Widget _buildFYTab(int index, String label) {
    final isSelected = _selectedFYIndex == index;

    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (!isSelected) {
            HapticFeedback.selectionClick();
            setState(() {
              _selectedFYIndex = index;
              _updateFYDates();
            });
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          color: isSelected ? heroGreen : Colors.transparent,
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: isSelected ? Colors.white : textMuted,
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryTile({
    required String title,
    required String subtitle,
    required String amount,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            color: sageTint,
            child: Icon(icon, color: heroGreen, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: textDark,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(color: textMuted, fontSize: 11.5),
                ),
              ],
            ),
          ),
          Text(
            amount,
            style: const TextStyle(
              color: textDark,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
