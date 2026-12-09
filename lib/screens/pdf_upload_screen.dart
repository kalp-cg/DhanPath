import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/transaction_model.dart';
import '../providers/transaction_provider.dart';
import '../services/pdf_statement_parser.dart';
import '../services/statement_importer_service.dart';

class PdfUploadScreen extends StatefulWidget {
  const PdfUploadScreen({super.key});

  @override
  State<PdfUploadScreen> createState() => _PdfUploadScreenState();
}

class _PdfUploadScreenState extends State<PdfUploadScreen> {
  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const saffron = Color(0xFFD97706);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);
  static const sageTint = Color(0xFFDEE7DF);

  final _importer = StatementImporterService();
  String _selectedBank = 'HDFC Bank';
  bool _isProcessing = false;
  String? _statusMessage;
  int? _importedCount;

  PlatformFile? _selectedFile;
  ParsedTabularSheet? _tabularSheet;
  late int _dateCol;
  late int _descCol;
  int? _amtCol;
  int? _debitCol;
  int? _creditCol;
  int? _balCol;
  StatementPreviewResult? _preview;

  final List<String> _supportedBanks = const [
    'HDFC Bank',
    'SBI',
    'ICICI Bank',
    'Axis Bank',
    'Kotak Bank',
    'Google Pay',
    'PhonePe',
    'Paytm',
    'Slice',
    'Other Bank',
  ];

  bool get _isTabularFile {
    final ext = (_selectedFile?.extension ?? '').toLowerCase();
    return ext == 'csv' || ext == 'xlsx';
  }

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'csv', 'xlsx'],
      );
      if (result == null || result.files.single.path == null) return;

      final picked = result.files.single;
      setState(() {
        _selectedFile = picked;
        _tabularSheet = null;
        _preview = null;
        _statusMessage = null;
        _importedCount = null;
      });

      final ext = (picked.extension ?? '').toLowerCase();
      if (ext == 'csv' || ext == 'xlsx') {
        await _loadTabularHeaders(picked.path!, ext);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = 'Error picking file: $e');
      }
    }
  }

  Future<void> _loadTabularHeaders(String path, String ext) async {
    setState(() => _isProcessing = true);
    try {
      final sheet = ext == 'csv'
          ? StatementImporterService.parseCsvContent(
              await File(path).readAsString(),
            )
          : await _importer.parseXlsxFile(path);

      if (!mounted) return;
      setState(() {
        _tabularSheet = sheet;
        _dateCol = sheet.guessedMapping.dateColumn;
        _descCol = sheet.guessedMapping.descriptionColumn;
        _amtCol = sheet.guessedMapping.amountColumn;
        _debitCol = sheet.guessedMapping.debitColumn;
        _creditCol = sheet.guessedMapping.creditColumn;
        _balCol = sheet.guessedMapping.balanceColumn;
        _isProcessing = false;
        _statusMessage = sheet.headers.isEmpty
            ? 'No tabular rows detected in file.'
            : 'Loaded ${sheet.rows.length} rows. Map columns & preview below.';
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _statusMessage = 'Unable to read $ext file: $e';
        });
      }
    }
  }

  Future<String?> _promptPasswordDialog() async {
    final ctrl = TextEditingController();
    final pwd = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        backgroundColor: cardBg,
        title: const Text(
          'PDF PASSWORD REQUIRED',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: heroGreen,
          ),
        ),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Enter statement password',
            border: OutlineInputBorder(borderRadius: BorderRadius.zero),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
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
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('UNLOCK'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    return pwd;
  }

  Future<void> _previewStatement({String? password}) async {
    if (_selectedFile?.path == null) return;
    setState(() {
      _isProcessing = true;
      _statusMessage = 'Reading and deduplicating rows locally...';
    });

    try {
      late final List<Transaction> parsed;
      if (_isTabularFile && _tabularSheet != null) {
        parsed = StatementImporterService.mapTabularRowsToTransactions(
          rows: _tabularSheet!.rows,
          mapping: TabularColumnMapping(
            dateColumn: _dateCol,
            descriptionColumn: _descCol,
            amountColumn: _amtCol,
            debitColumn: _debitCol,
            creditColumn: _creditCol,
            balanceColumn: _balCol,
          ),
          bankName: _selectedBank,
        );
      } else {
        parsed = await _importer.parsePdfFile(
          filePath: _selectedFile!.path!,
          bankName: _selectedBank,
          password: password,
        );
      }

      final prev = await _importer.previewTransactions(parsed);
      if (!mounted) return;
      setState(() {
        _preview = prev;
        _isProcessing = false;
        _statusMessage = prev.candidates.isEmpty
            ? 'No transactions found in file for $_selectedBank.'
            : 'Preview ready: ${prev.importableCount} new, ${prev.duplicateCount} duplicates.';
      });
    } on PdfPasswordRequiredException {
      if (!mounted) return;
      setState(() => _isProcessing = false);
      final entered = await _promptPasswordDialog();
      if (entered != null && mounted) {
        await _previewStatement(password: entered);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _statusMessage = 'Import preview failed: $e';
        });
      }
    }
  }

  Future<void> _commitPreview() async {
    final prev = _preview;
    if (prev == null || prev.importableCount == 0) return;
    setState(() => _isProcessing = true);
    try {
      final count = await _importer.commitImport(prev.candidates);
      if (mounted) {
        try {
          await context.read<TransactionProvider>().loadTransactions();
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _importedCount = count;
        _preview = null;
        _statusMessage = count > 0
            ? 'Imported $count new transactions for $_selectedBank.'
            : 'No new entries imported (duplicates/rules skipped).';
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _statusMessage = 'Import failed: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sheet = _tabularSheet;
    final preview = _preview;
    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'Import Statement',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: textDark,
          ),
        ),
        backgroundColor: canvasBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: textDark),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardBg,
              border: Border.all(color: borderColor),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.security_rounded, color: heroGreen, size: 18),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '100% OFFLINE STATEMENT IMPORTER',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.7,
                          color: heroGreen,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 8),
                Text(
                  'Supports PDF (including password-protected bank/GPay/PhonePe statements), CSV, and Excel (.xlsx) with preview & duplicate check.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: textMuted,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          DropdownButtonFormField<String>(
            initialValue: _selectedBank,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Bank / Wallet Source',
              filled: true,
              fillColor: cardBg,
              border: OutlineInputBorder(borderRadius: BorderRadius.zero),
            ),
            items: _supportedBanks
                .map(
                  (b) => DropdownMenuItem(
                    value: b,
                    child: Text(b, overflow: TextOverflow.ellipsis),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _selectedBank = v);
            },
          ),

          const SizedBox(height: 14),

          InkWell(
            onTap: _isProcessing ? null : _pickFile,
            child: Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: cardBg,
                border: Border.all(
                  color: _selectedFile != null ? heroGreen : borderColor,
                  width: _selectedFile != null ? 1.5 : 1.0,
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    _selectedFile != null
                        ? Icons.file_present_rounded
                        : Icons.upload_file_rounded,
                    size: 38,
                    color: _selectedFile != null ? heroGreen : textMuted,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _selectedFile != null
                        ? _selectedFile!.name
                        : 'Select PDF, CSV, or XLSX File',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: textDark,
                    ),
                  ),
                ],
              ),
            ),
          ),

          if (_isTabularFile && sheet != null && sheet.headers.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cardBg,
                border: Border.all(color: borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'COLUMN MAPPING',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: heroGreen,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _colDropdown('Date Column', sheet.headers, _dateCol, (v) {
                    if (v != null) setState(() => _dateCol = v);
                  }),
                  const SizedBox(height: 8),
                  _colDropdown('Description Column', sheet.headers, _descCol, (
                    v,
                  ) {
                    if (v != null) setState(() => _descCol = v);
                  }),
                  const SizedBox(height: 8),
                  _nullableColDropdown(
                    'Single Amount Column',
                    sheet.headers,
                    _amtCol,
                    (v) {
                      setState(() => _amtCol = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  _nullableColDropdown(
                    'Debit Column (if split)',
                    sheet.headers,
                    _debitCol,
                    (v) {
                      setState(() => _debitCol = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  _nullableColDropdown(
                    'Credit Column (if split)',
                    sheet.headers,
                    _creditCol,
                    (v) {
                      setState(() => _creditCol = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  _nullableColDropdown(
                    'Closing Balance (optional)',
                    sheet.headers,
                    _balCol,
                    (v) {
                      setState(() => _balCol = v);
                    },
                  ),
                ],
              ),
            ),
          ],

          if (_statusMessage != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: (_importedCount ?? 0) > 0 ? sageTint : cardBg,
                border: Border.all(color: borderColor),
              ),
              child: Text(
                _statusMessage!,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: textDark,
                ),
              ),
            ),
          ],

          if (_selectedFile != null && preview == null) ...[
            const SizedBox(height: 16),
            SizedBox(
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: heroGreen,
                  foregroundColor: Colors.white,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.zero,
                  ),
                ),
                onPressed: _isProcessing ? null : () => _previewStatement(),
                child: Text(
                  _isProcessing ? 'ANALYZING...' : 'PREVIEW STATEMENT',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],

          if (preview != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cardBg,
                border: Border.all(color: heroGreen),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'PREVIEW · ${preview.importableCount} NEW / ${preview.duplicateCount} DUPLICATES',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: heroGreen,
                    ),
                  ),
                  if (preview.closingBalanceInStatement != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Statement Closing Balance: ₹${NumberFormat('#,##,##0.00').format(preview.closingBalanceInStatement)}',
                      style: const TextStyle(fontSize: 12, color: textMuted),
                    ),
                  ],
                  const SizedBox(height: 10),
                  ...preview.candidates
                      .take(8)
                      .map(
                        (c) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${DateFormat('dd MMM').format(c.transaction.date)} · ${c.transaction.merchantName}',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: c.isDuplicate ? textMuted : textDark,
                                    decoration: c.isDuplicate
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '₹${c.transaction.amount.toStringAsFixed(0)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: c.isDuplicate
                                      ? textMuted
                                      : c.transaction.type ==
                                            TransactionType.income
                                      ? heroGreen
                                      : saffron,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: heroGreen,
                        foregroundColor: Colors.white,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.zero,
                        ),
                      ),
                      onPressed: _isProcessing || preview.importableCount == 0
                          ? null
                          : _commitPreview,
                      child: Text(
                        _isProcessing
                            ? 'IMPORTING...'
                            : 'IMPORT ${preview.importableCount} TRANSACTIONS',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _colDropdown(
    String label,
    List<String> headers,
    int value,
    ValueChanged<int?> onChanged,
  ) {
    return DropdownButtonFormField<int>(
      initialValue: value < headers.length ? value : 0,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: const OutlineInputBorder(borderRadius: BorderRadius.zero),
      ),
      items: List.generate(
        headers.length,
        (i) => DropdownMenuItem(
          value: i,
          child: Text(
            '${i + 1}: ${headers[i]}',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
      onChanged: onChanged,
    );
  }

  Widget _nullableColDropdown(
    String label,
    List<String> headers,
    int? value,
    ValueChanged<int?> onChanged,
  ) {
    return DropdownButtonFormField<int?>(
      initialValue: (value != null && value < headers.length) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: const OutlineInputBorder(borderRadius: BorderRadius.zero),
      ),
      items: [
        const DropdownMenuItem<int?>(value: null, child: Text('None')),
        ...List.generate(
          headers.length,
          (i) => DropdownMenuItem<int?>(
            value: i,
            child: Text(
              '${i + 1}: ${headers[i]}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
      onChanged: onChanged,
    );
  }
}
