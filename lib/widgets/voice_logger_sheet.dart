import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/transaction_model.dart';
import '../providers/transaction_provider.dart';
import '../services/awaaz/awaaz_language.dart';
import '../services/compound_voice_parser.dart';
import '../services/category_service.dart';
import '../services/general_voice_service.dart';
import '../services/smart_notification_engine.dart';
import '../utils/category_icons.dart';

/// Real On-Device Voice Logger & Compound Voice Assistant Modal
/// Powered by Android SpeechRecognizer with Hinglish accent support,
/// multi-expense compound parser ("20 rupee chai", "100 bike petrol", "received 2000 from friend"),
/// live waveform visualizer, and an explicit save step.
class VoiceLoggerSheet extends StatefulWidget {
  final String? initialQuery;

  const VoiceLoggerSheet({super.key, this.initialQuery});

  static Future<void> show(BuildContext context, {String? initialQuery}) {
    HapticFeedback.heavyImpact();
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => VoiceLoggerSheet(initialQuery: initialQuery),
    );
  }

  @override
  State<VoiceLoggerSheet> createState() => _VoiceLoggerSheetState();
}

class _VoiceLoggerSheetState extends State<VoiceLoggerSheet>
    with TickerProviderStateMixin {
  late AnimationController _waveController;

  // Real Speech-to-Text Engine
  late stt.SpeechToText _speech;
  bool _isListening = false;
  bool _speechAvailable = false;
  String _liveSpeechText = '';
  String _assistantName = 'GENERAL';

  bool _isParsed = false;
  bool _isSaving = false;
  List<ParsedVoiceItem> _items = [];

  final TextEditingController _textFallbackController = TextEditingController();
  bool _showTextFallback = false;

  final List<String> _samplePrompts = [
    '20 rupee chai',
    '100 to my friend, 20 chai, 20 idli, 50 mendu vada, 100 eggs',
    '20 chai, 20 idli, 50 mendu vada',
    '100 to my friend, 1000 clothes',
    'Chai 30 and Swiggy 450 card',
    'Petrol 500 cash, doctor 800 upi',
  ];

  @override
  void initState() {
    super.initState();
    _speech = stt.SpeechToText();

    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..repeat(reverse: true);

    GeneralVoiceService().getAssistantName().then((name) {
      if (mounted) setState(() => _assistantName = name.toUpperCase());
    });

    if (widget.initialQuery != null && widget.initialQuery!.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _parseVoiceInput(widget.initialQuery!);
      });
    } else {
      // Auto-start live microphone listening on open with optional voice greeting
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final greetingEnabled = await GeneralVoiceService()
            .isGreetingAudioEnabled();
        if (greetingEnabled) {
          await GeneralVoiceService().speakGreeting(
            message: "What did you spend?",
          );
        }
        _startListening();
      });
    }
  }

  // ── Continuous voice session ──
  // Android ends a recognition pass at the first pause. People say "100 chai"
  // then think, then "20 auto", so each finished phrase is kept and the
  // microphone restarts, until the user taps finish or stops talking.
  static const _thinkingTime = Duration(seconds: 8); // before the first word
  static const _silenceToFinish = Duration(seconds: 5); // after speech
  static const _maxSession = Duration(seconds: 90);

  bool _sessionActive = false;
  String _committedSpeech = '';
  String _partialSpeech = '';
  Timer? _idleTimer;
  Timer? _maxTimer;

  String _lastSegment = '';

  /// Adds a finished phrase once; Android can report the same pass both as
  /// its final result and through the end-of-pass status.
  void _commit(String words) {
    final w = words.trim();
    if (w.isEmpty || w == _lastSegment) return;
    _lastSegment = w;
    _committedSpeech = _committedSpeech.isEmpty ? w : '$_committedSpeech, $w';
  }

  void _updateLiveText() {
    _liveSpeechText = [
      _committedSpeech,
      _partialSpeech,
    ].where((p) => p.trim().isNotEmpty).join(', ');
  }

  void _armIdleTimer() {
    _idleTimer?.cancel();
    final heardSomething = _liveSpeechText.trim().isNotEmpty;
    _idleTimer = Timer(
      heardSomething ? _silenceToFinish : _thinkingTime,
      _stopListeningAndParse,
    );
  }

  // Same language and online-recognition choice as the Awaaz screen.
  String _localeId = AwaazLanguage.english.speechLocale;
  bool _allowOnlineSpeech = false;

  Future<bool> _ensureSpeech() async {
    final prefs = await SharedPreferences.getInstance();
    _localeId = (AwaazLanguage.fromCode(prefs.getString('awaaz_language')) ??
            AwaazLanguage.english)
        .speechLocale;
    _allowOnlineSpeech = prefs.getBool('awaaz_allow_online_speech') ?? false;
    if (_speechAvailable) return true;
    _speechAvailable = await _speech.initialize(
      onError: (err) {
        debugPrint('Speech error: ${err.errorMsg}');
        if (!_sessionActive || !mounted) return;
        const recoverable = {
          'error_no_match',
          'error_speech_timeout',
          'error_client',
          'error_busy',
          'error_recognizer_busy',
        };
        if (recoverable.contains(err.errorMsg)) {
          _restartPass();
          return;
        }
        _endSession();
        setState(() => _showTextFallback = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'On-device speech recognition is unavailable. You can type the expense instead.',
            ),
          ),
        );
      },
      onStatus: (status) {
        if ((status == 'done' || status == 'notListening') && _sessionActive) {
          _restartPass();
        }
      },
    );
    return _speechAvailable;
  }

  Future<void> _startListening() async {
    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Microphone permission required for voice logging'),
          ),
        );
      }
      return;
    }

    if (!await _ensureSpeech()) {
      if (mounted) {
        setState(() => _showTextFallback = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'On-device speech recognition is unavailable. You can type the expense instead.',
            ),
          ),
        );
      }
      return;
    }
    if (!mounted) return;

    setState(() {
      _sessionActive = true;
      _isListening = true;
      _committedSpeech = '';
      _partialSpeech = '';
      _lastSegment = '';
      _liveSpeechText = '';
    });
    _maxTimer?.cancel();
    _maxTimer = Timer(_maxSession, _stopListeningAndParse);
    _armIdleTimer();
    await _listenPass();
  }

  Future<void> _listenPass() async {
    if (!_sessionActive || !mounted || _speech.isListening) return;
    try {
      await _speech.listen(
        onResult: (result) {
          if (!mounted || !_sessionActive) return;
          setState(() {
            if (result.finalResult) {
              _commit(result.recognizedWords);
              _partialSpeech = '';
            } else {
              _partialSpeech = result.recognizedWords;
            }
            _updateLiveText();
          });
          if (result.recognizedWords.trim().isNotEmpty) _armIdleTimer();
        },
        listenOptions: stt.SpeechListenOptions(
          listenFor: const Duration(seconds: 30),
          pauseFor: _silenceToFinish,
          localeId: _localeId,
          onDevice: !_allowOnlineSpeech,
          cancelOnError: false,
          partialResults: true,
          listenMode: stt.ListenMode.dictation,
        ),
      );
    } catch (e) {
      debugPrint('Speech listen failed: $e');
      _restartPass();
    }
  }

  void _restartPass() {
    if (!_sessionActive) return;
    // Keep what was heard in the pass that just ended.
    if (_partialSpeech.trim().isNotEmpty) {
      _commit(_partialSpeech);
      _partialSpeech = '';
      _updateLiveText();
    }
    Future.delayed(const Duration(milliseconds: 250), _listenPass);
  }

  void _endSession() {
    _sessionActive = false;
    _idleTimer?.cancel();
    _maxTimer?.cancel();
    _speech.stop();
    if (mounted) setState(() => _isListening = false);
  }

  void _stopListeningAndParse() {
    if (!_sessionActive) return;
    _updateLiveText();
    final text = _liveSpeechText.trim();
    _endSession();
    if (text.isNotEmpty) _parseVoiceInput(text);
  }

  @override
  void dispose() {
    _sessionActive = false;
    _idleTimer?.cancel();
    _maxTimer?.cancel();
    _speech.stop();
    _waveController.dispose();
    _textFallbackController.dispose();
    super.dispose();
  }

  /// High-speed local Hinglish compound transaction parser
  Future<void> _parseVoiceInput(String text) async {
    if (text.trim().isEmpty) return;

    final customName = await GeneralVoiceService().getAssistantName();
    if (!mounted) return;
    final parsed = CompoundVoiceParser.parse(text, customWakeWord: customName);

    if (parsed.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not detect amount. Try e.g. "20 rupee chai" or "100 petrol"',
          ),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    setState(() {
      _items = parsed;
      _isParsed = true;
    });

    HapticFeedback.lightImpact();
  }

  Future<void> _commitTransactions() async {
    if (_items.isEmpty || _isSaving) return;
    if (_items.any(
      (item) => item.category.trim().isEmpty || item.merchant.trim().isEmpty,
    )) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Add a description and choose a category before saving.',
          ),
        ),
      );
      return;
    }

    final provider = Provider.of<TransactionProvider>(context, listen: false);
    final itemsToSave = List<ParsedVoiceItem>.of(_items);
    setState(() => _isSaving = true);
    var savedCount = 0;

    for (final item in itemsToSave) {
      bool wasAdded;
      try {
        wasAdded = await provider.addTransaction(item.toTransaction());
      } catch (error) {
        _showSaveFailure(
          itemsToSave,
          savedCount,
          'Could not save transaction: $error',
        );
        return;
      }
      if (!wasAdded) {
        _showSaveFailure(
          itemsToSave,
          savedCount,
          provider.errorMessage ??
              'A transaction could not be saved. Review and retry the remaining entries.',
        );
        return;
      }
      savedCount++;
      try {
        await SmartNotificationEngine().onNewTransaction(
          amount: item.amount,
          merchant: item.merchant,
          type: item.type.name,
          category: item.category,
          bankName: item.paymentMode,
        );
      } catch (_) {}
    }

    HapticFeedback.mediumImpact();

    if (mounted) {
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Logged $savedCount transaction${savedCount > 1 ? "s" : ""} via Voice',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          backgroundColor: const Color(0xFF14532D),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _showSaveFailure(
    List<ParsedVoiceItem> itemsToSave,
    int savedCount,
    String message,
  ) {
    if (!mounted) return;
    setState(() {
      _items = itemsToSave.skip(savedCount).toList();
      _isSaving = false;
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _discardItem(int index) {
    setState(() {
      _items.removeAt(index);
      if (_items.isEmpty) {
        _isParsed = false;
      }
    });
  }

  void _updatePaymentMode(int index, String mode) {
    setState(() {
      final old = _items[index];
      _items[index] = ParsedVoiceItem(
        amount: old.amount,
        merchant: old.merchant,
        category: old.category,
        paymentMode: mode,
        type: old.type,
        rawClause: old.rawClause,
      );
    });
  }

  Future<void> _chooseCategory(int index) async {
    final item = _items[index];
    final type = item.type == TransactionType.income ? 'income' : 'expense';
    List<CategoryModel> categories;
    try {
      categories = await CategoryService().getCategories(type);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not load categories: $error')),
        );
      }
      return;
    }
    if (!mounted) return;

    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFFF5F2EB),
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'CHOOSE A CATEGORY',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            for (final category in categories)
              ListTile(
                title: Text(category.name),
                onTap: () => Navigator.pop(sheetContext, category.name),
              ),
          ],
        ),
      ),
    );
    if (selected == null || !mounted) return;

    setState(() {
      _items[index] = ParsedVoiceItem(
        amount: item.amount,
        merchant: item.merchant,
        category: selected,
        paymentMode: item.paymentMode,
        type: item.type,
        rawClause: item.rawClause,
      );
    });
  }

  Future<void> _editMerchant(int index) async {
    final item = _items[index];
    final controller = TextEditingController(text: item.merchant);
    final merchant = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Transaction description'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'e.g. Groceries'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('SAVE'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (merchant == null || !mounted) return;

    setState(() {
      _items[index] = ParsedVoiceItem(
        amount: item.amount,
        merchant: merchant.trim(),
        category: item.category,
        paymentMode: item.paymentMode,
        type: item.type,
        rawClause: item.rawClause,
      );
    });
  }

  Future<void> _editAmount(int index) async {
    final item = _items[index];
    final controller = TextEditingController(text: item.amount.toString());
    final amountText = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Transaction amount'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(prefixText: '₹ '),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('SAVE'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (amountText == null || !mounted) return;

    final amount = double.tryParse(amountText.replaceAll(',', '').trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter an amount greater than zero.')),
      );
      return;
    }

    setState(() {
      _items[index] = ParsedVoiceItem(
        amount: amount,
        merchant: item.merchant,
        category: item.category,
        paymentMode: item.paymentMode,
        type: item.type,
        rawClause: item.rawClause,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    const canvasBg = Color(0xFFF5F2EB);
    const cardBg = Color(0xFFFBFAF6);
    const borderColor = Color(0xFFD9D3C5);
    const heroGreen = Color(0xFF14532D);
    const textDark = Color(0xFF1C1917);
    const textMuted = Color(0xFF66605B);
    const sageTint = Color(0xFFDEE7DF);
    const saffronOrange = Color(0xFFD97706);

    return PopScope<Object?>(
      canPop: !_isSaving,
      child: Container(
        decoration: const BoxDecoration(color: canvasBg),
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header Bar
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    color: sageTint,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.mic_rounded,
                          size: 14,
                          color: heroGreen,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'YES BOSS · $_assistantName VOICE AI',
                          style: const TextStyle(
                            color: heroGreen,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: textMuted,
                      size: 22,
                    ),
                    onPressed: _isSaving ? null : () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              if (!_isParsed) ...[
                // ─── Real Microphone Listening State ───
                const SizedBox(height: 8),
                _buildWaveformVisualizer(heroGreen),
                const SizedBox(height: 16),

                Text(
                  _isListening
                      ? 'Listening to your voice...'
                      : 'Microphone Ready',
                  style: const TextStyle(
                    color: textDark,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                const Text(
                  'Speak single or compound spends (e.g. "20 rupee chai", "100 bike petrol", "2000 from friend")',
                  style: TextStyle(color: textMuted, fontSize: 12.5),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),

                // Live recognized words display box
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: cardBg,
                    border: Border.all(
                      color: _isListening ? heroGreen : borderColor,
                      width: _isListening ? 1.5 : 1.0,
                    ),
                  ),
                  child: Text(
                    _liveSpeechText.isNotEmpty
                        ? '"$_liveSpeechText"'
                        : (_isListening
                              ? 'Say "20 rupee chai" or "Chai 20"...'
                              : 'Tap mic below to speak'),
                    style: TextStyle(
                      color: _liveSpeechText.isNotEmpty ? textDark : textMuted,
                      fontSize: 15,
                      fontWeight: _liveSpeechText.isNotEmpty
                          ? FontWeight.w700
                          : FontWeight.w500,
                      fontStyle: _liveSpeechText.isNotEmpty
                          ? FontStyle.italic
                          : FontStyle.normal,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 16),

                // Big Center Mic Control Button
                Center(
                  child: GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      if (_isListening) {
                        _stopListeningAndParse();
                      } else {
                        _startListening();
                      }
                    },
                    child: Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        color: _isListening ? saffronOrange : heroGreen,
                      ),
                      child: Center(
                        child: Icon(
                          _isListening ? Icons.stop_rounded : Icons.mic_rounded,
                          color: Colors.white,
                          size: 30,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Center(
                  child: Text(
                    _isListening ? 'Tap to finish' : 'Tap to speak',
                    style: const TextStyle(
                      fontSize: 11,
                      color: textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Quick Tap Simulation Chips
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: _samplePrompts.map((prompt) {
                    return ActionChip(
                      label: Text(
                        prompt,
                        style: const TextStyle(
                          color: textDark,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      backgroundColor: cardBg,
                      side: const BorderSide(color: borderColor, width: 1.0),
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                      onPressed: () {
                        _parseVoiceInput(prompt);
                      },
                    );
                  }).toList(),
                ),

                const SizedBox(height: 14),

                // Manual Type Option
                if (!_showTextFallback)
                  Center(
                    child: TextButton.icon(
                      onPressed: () => setState(() => _showTextFallback = true),
                      icon: const Icon(
                        Icons.keyboard_outlined,
                        size: 16,
                        color: textMuted,
                      ),
                      label: const Text(
                        'Or type statement manually',
                        style: TextStyle(color: textMuted, fontSize: 13),
                      ),
                    ),
                  )
                else ...[
                  TextField(
                    controller: _textFallbackController,
                    autofocus: true,
                    style: const TextStyle(color: textDark),
                    decoration: const InputDecoration(
                      hintText:
                          'e.g. 20 chai, 100 bike petrol, received 2000 from friend',
                      hintStyle: TextStyle(color: textMuted, fontSize: 13),
                      filled: true,
                      fillColor: cardBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.zero,
                        borderSide: BorderSide(color: borderColor),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.zero,
                        borderSide: BorderSide(color: borderColor),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.zero,
                        borderSide: BorderSide(color: heroGreen, width: 1.5),
                      ),
                    ),
                    onSubmitted: (val) => _parseVoiceInput(val),
                  ),
                ],
              ] else ...[
                // ─── Parsed Multi-Items State ───
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'PARSED ${_items.length} RECORD${_items.length > 1 ? "S" : ""}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: textMuted,
                        letterSpacing: 0.8,
                      ),
                    ),
                    GestureDetector(
                      onTap: _isSaving
                          ? null
                          : () {
                              setState(() {
                                _isParsed = false;
                                _items.clear();
                                _liveSpeechText = '';
                              });
                              _startListening();
                            },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        color: sageTint,
                        child: const Text(
                          'SPEAK AGAIN',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: heroGreen,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Multi-Card Scrollable Area
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final item = _items[index];
                      final isIncome = item.type == TransactionType.income;
                      final catIcon = CategoryIcons.getIcon(item.category);

                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: cardBg,
                          border: Border.all(color: borderColor, width: 1.0),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  color: sageTint,
                                  child: Icon(
                                    isIncome
                                        ? Icons.arrow_downward_rounded
                                        : catIcon,
                                    color: heroGreen,
                                    size: 18,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.merchant.isEmpty
                                            ? 'Add description'
                                            : item.merchant,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                          color: textDark,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      TextButton(
                                        onPressed: _isSaving
                                            ? null
                                            : () => _chooseCategory(index),
                                        style: TextButton.styleFrom(
                                          padding: EdgeInsets.zero,
                                          minimumSize: Size.zero,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        child: Text(
                                          item.category.isEmpty
                                              ? 'CHOOSE CATEGORY'
                                              : item.category,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: item.category.isEmpty
                                                ? saffronOrange
                                                : textMuted,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Edit description',
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 17,
                                    color: textMuted,
                                  ),
                                  onPressed: _isSaving
                                      ? null
                                      : () => _editMerchant(index),
                                ),
                                Text(
                                  '${isIncome ? "+ " : "- "}₹${item.amount.toStringAsFixed(item.amount.truncateToDouble() == item.amount ? 0 : 2)}',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: isIncome ? heroGreen : textDark,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Edit amount',
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 17,
                                    color: textMuted,
                                  ),
                                  onPressed: _isSaving
                                      ? null
                                      : () => _editAmount(index),
                                ),
                                const SizedBox(width: 6),
                                IconButton(
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: textMuted,
                                  ),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  onPressed: _isSaving
                                      ? null
                                      : () => _discardItem(index),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                const Text(
                                  'MODE: ',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: textMuted,
                                  ),
                                ),
                                _buildPaymentPill(
                                  'CASH',
                                  item.paymentMode == 'CASH',
                                  () => _updatePaymentMode(index, 'CASH'),
                                ),
                                const SizedBox(width: 6),
                                _buildPaymentPill(
                                  'UPI',
                                  item.paymentMode == 'UPI',
                                  () => _updatePaymentMode(index, 'UPI'),
                                ),
                                const SizedBox(width: 6),
                                _buildPaymentPill(
                                  'CARD',
                                  item.paymentMode == 'CARD',
                                  () => _updatePaymentMode(index, 'CARD'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),

                const Text(
                  'Review the parsed details before saving.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: textMuted, fontSize: 12),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    onPressed: _items.isEmpty || _isSaving
                        ? null
                        : _commitTransactions,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: heroGreen,
                      foregroundColor: Colors.white,
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : Text(
                            'SAVE ${_items.length} TRANSACTION${_items.length == 1 ? '' : 'S'}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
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

  Widget _buildPaymentPill(String label, bool isSelected, VoidCallback onTap) {
    const cardBg = Color(0xFFFBFAF6);
    const borderColor = Color(0xFFD9D3C5);
    const heroGreen = Color(0xFF14532D);
    const textMuted = Color(0xFF66605B);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: isSelected ? heroGreen : cardBg,
          border: Border.all(
            color: isSelected ? heroGreen : borderColor,
            width: 1.0,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: isSelected ? Colors.white : textMuted,
          ),
        ),
      ),
    );
  }

  Widget _buildWaveformVisualizer(Color color) {
    return AnimatedBuilder(
      animation: _waveController,
      builder: (context, _) {
        final v = _waveController.value;
        final heights = [
          14.0 + (v * 16.0),
          20.0 + ((1.0 - v) * 22.0),
          32.0 + (v * 18.0),
          18.0 + ((1.0 - v) * 24.0),
          12.0 + (v * 14.0),
        ];

        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: List.generate(5, (index) {
            return Container(
              width: 5,
              height: _isListening ? heights[index] : 8,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              color: color,
            );
          }),
        );
      },
    );
  }
}
