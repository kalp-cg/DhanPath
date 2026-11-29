import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';
import '../services/pdf_statement_parser.dart';
import '../providers/transaction_provider.dart';

class PdfUploadScreen extends StatefulWidget {
  const PdfUploadScreen({super.key});

  @override
  State<PdfUploadScreen> createState() => _PdfUploadScreenState();
}

class _PdfUploadScreenState extends State<PdfUploadScreen> {
  String _selectedBank = 'HDFC Bank';
  bool _isProcessing = false;
  String? _statusMessage;
  int? _importedCount;

  PlatformFile? _selectedFile;

  final List<String> _supportedBanks = [
    'HDFC Bank',
    'SBI',
    'ICICI Bank',
    'Axis Bank',
  ];

  Future<void> _pickFile() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );

      if (result != null && result.files.single.path != null) {
        setState(() {
          _selectedFile = result.files.single;
          _statusMessage = null;
          _importedCount = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusMessage = 'Error picking file: $e';
        });
      }
    }
  }

  Future<void> _extractTransactions() async {
    if (_selectedFile == null || _selectedFile!.path == null) return;

    setState(() {
      _isProcessing = true;
      _statusMessage = 'Extracting statement transactions locally...';
      _importedCount = null;
    });

    try {
      final int count = await PdfStatementParser().parseAndImportStatement(
        _selectedFile!.path!,
        _selectedBank,
      );

      int bankTotal = 0;
      if (mounted) {
        final provider = context.read<TransactionProvider>();
        await provider.loadTransactions();
        final bankTxns = provider.allTransactions.where(
          (t) => (t.bankName ?? '').toLowerCase() == _selectedBank.toLowerCase(),
        );
        bankTotal = bankTxns.length;
      }

      setState(() {
        _isProcessing = false;
        _importedCount = count;
        _statusMessage = count > 0
            ? 'Imported $count new transactions for $_selectedBank ($bankTotal total).'
            : 'No new transactions found. All entries already imported.';
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _statusMessage = 'Extraction Error: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const canvasBg = Color(0xFFF5F2EB);
    const cardBg = Color(0xFFFBFAF6);
    const heroGreen = Color(0xFF14532D);
    const textDark = Color(0xFF1C1917);
    const textMuted = Color(0xFF66605B);
    const borderColor = Color(0xFFD9D3C5);
    const sageTint = Color(0xFFDEE7DF);

    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'Bank Statement PDF',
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
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Hero Icon Container ──
              Center(
                child: Container(
                  width: 64,
                  height: 64,
                  color: sageTint,
                  child: const Center(
                    child: Icon(Icons.description_outlined, size: 36, color: heroGreen),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Offline Statement Importer',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: textDark),
              ),
              const SizedBox(height: 6),
              const Text(
                'Upload a bank PDF statement. Our offline engine extracts transactions locally with 100% privacy.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: textMuted, height: 1.4),
              ),
              const SizedBox(height: 28),

              // ── 1. Bank Selector Card ──
              const Text(
                '1. SELECT STATEMENT BANK',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: textMuted,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                decoration: BoxDecoration(
                  color: cardBg,
                  border: Border.all(color: borderColor, width: 1.0),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedBank,
                    dropdownColor: cardBg,
                    icon: const Icon(Icons.keyboard_arrow_down, color: textDark),
                    style: const TextStyle(color: textDark, fontSize: 15, fontWeight: FontWeight.w600),
                    isExpanded: true,
                    onChanged: (String? val) {
                      if (val != null) setState(() => _selectedBank = val);
                    },
                    items: _supportedBanks.map((b) {
                      return DropdownMenuItem<String>(value: b, child: Text(b));
                    }).toList(),
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // ── 2. File Selection Card ──
              const Text(
                '2. UPLOAD PDF DOCUMENT',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: textMuted,
                ),
              ),
              const SizedBox(height: 8),
              InkWell(
                onTap: _isProcessing ? null : _pickFile,
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: cardBg,
                    border: Border.all(
                      color: _selectedFile != null ? heroGreen : borderColor,
                      width: 1.0,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        color: sageTint,
                        child: Icon(
                          _selectedFile != null ? Icons.picture_as_pdf_outlined : Icons.folder_open_outlined,
                          color: heroGreen,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _selectedFile != null ? _selectedFile!.name : 'Tap to Browse PDF File',
                              style: const TextStyle(
                                color: textDark,
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _selectedFile != null
                                  ? '${(_selectedFile!.size / 1024).toStringAsFixed(1)} KB · Ready to extract'
                                  : 'Supports HDFC, SBI, ICICI, Axis e-statements',
                              style: const TextStyle(color: textMuted, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      if (_selectedFile != null)
                        const Icon(Icons.check_circle, color: heroGreen, size: 22),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 28),

              // ── 3. Extract CTA ──
              GestureDetector(
                onTap: (_selectedFile == null || _isProcessing) ? null : _extractTransactions,
                child: Container(
                  height: 52,
                  color: (_selectedFile == null || _isProcessing)
                      ? borderColor
                      : heroGreen,
                  child: Center(
                    child: _isProcessing
                        ? const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                              ),
                              SizedBox(width: 10),
                              Text(
                                'Extracting...',
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                              ),
                            ],
                          )
                        : const Text(
                            'Extract Transactions',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ),
              ),

              if (_statusMessage != null) ...[
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _importedCount != null && _importedCount! > 0
                        ? sageTint
                        : cardBg,
                    border: Border.all(
                      color: _importedCount != null && _importedCount! > 0
                          ? heroGreen
                          : borderColor,
                      width: 1.0,
                    ),
                  ),
                  child: Text(
                    _statusMessage!,
                    style: TextStyle(
                      color: _importedCount != null && _importedCount! > 0
                          ? heroGreen
                          : textDark,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
