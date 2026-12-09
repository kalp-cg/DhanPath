import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../core/categories.dart';
import '../models/transaction_model.dart';
import '../providers/transaction_provider.dart';
import '../services/awaaz/awaaz_engine.dart';
import '../services/awaaz/awaaz_language.dart';
import '../services/budget_service.dart';
import '../services/compound_voice_parser.dart';
import '../services/general_voice_service.dart';
import '../services/smart_ledger_service.dart';
import '../widgets/text_prompt_dialog.dart';
import 'monthly_budget_screen.dart';

/// Awaaz: a voice-first way in for people who find banking screens hard.
/// One language, one big microphone; every entry is read back and saved
/// only after a spoken (or tapped) yes.
class AwaazScreen extends StatefulWidget {
  const AwaazScreen({super.key});

  static Future<void> open(BuildContext context) {
    HapticFeedback.mediumImpact();
    return Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AwaazScreen()),
    );
  }

  @override
  State<AwaazScreen> createState() => _AwaazScreenState();
}

enum _Phase { idle, listening, speaking, saving }

class _AwaazScreenState extends State<AwaazScreen>
    with SingleTickerProviderStateMixin {
  static const _langKey = 'awaaz_language';
  static const _onlineKey = 'awaaz_allow_online_speech';

  static const canvas = Color(0xFFF5F2EB);
  static const card = Color(0xFFFBFAF6);
  static const border = Color(0xFFD9D3C5);
  static const green = Color(0xFF14532D);
  static const saffron = Color(0xFFD97706);
  static const ink = Color(0xFF1C1917);
  static const muted = Color(0xFF66605B);

  final stt.SpeechToText _speech = stt.SpeechToText();
  late final AnimationController _pulse;

  AwaazLanguage? _lang;
  bool _loaded = false;
  bool _speechReady = false;
  bool _allowOnline = false;
  bool _voiceMissing = false;

  _Phase _phase = _Phase.idle;
  String _heard = '';
  String _reply = '';
  List<ParsedVoiceItem> _pending = const [];
  // The entries saved by the most recent yes, so "pichla hatao" can undo them.
  List<ParsedVoiceItem> _lastSaved = const [];
  DateTime? _lastSavedAt;
  int _failures = 0;
  bool _warning = false;
  bool _suggestBudget = false;
  // ── One continuous listening session ──
  // Android ends a recognition pass at the first short pause, so people were
  // cut off mid-sentence. Each finished phrase is kept and the mic restarts,
  // until real silence after the last word, a tap on the mic, or a limit.
  static const _silenceToFinish = Duration(milliseconds: 1900);
  static const _waitForFirstWord = Duration(seconds: 7);
  static const _maxListen = Duration(seconds: 20);
  // While words are still arriving: if the recognizer then dies without a
  // final result, answer what was heard instead of hanging.
  static const _partialSilence = Duration(seconds: 3);

  int _session = 0; // bumped when a session starts or ends
  String _said = ''; // finished phrases of the current session
  String _partial = '';
  Timer? _endTimer;
  Timer? _maxTimer;
  int _stuckRetries = 0;
  double? _safeToSpend;
  bool _safeConfigured = false;
  double _receivableLoans = 0;
  double _payableLoans = 0;
  int _activeLoanCount = 0;
  double _cardDues = 0;
  int _activeCardCount = 0;

  bool get _isListening => _phase == _Phase.listening;

  AwaazPhrases get _p => AwaazPhrases(_lang ?? AwaazLanguage.hindi);

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final lang = AwaazLanguage.fromCode(prefs.getString(_langKey));
    if (!mounted) return;
    setState(() {
      _lang = lang;
      _allowOnline = prefs.getBool(_onlineKey) ?? false;
      _loaded = true;
      if (lang != null) _reply = AwaazPhrases(lang).greeting;
    });
    final provider = context.read<TransactionProvider>();
    unawaited(provider.refreshMonthlyBudget());
    unawaited(_loadAdvisorFacts());
  }

  Future<void> _loadAdvisorFacts() async {
    try {
      final safe = await BudgetService().calculateSafeToSpend();
      final loans = await SmartLedgerService().getLoans(includeSettled: false);
      final cards = await SmartLedgerService().getCreditCardSummaries();
      if (!mounted) return;
      setState(() {
        _safeToSpend = safe.safeToSpend;
        _safeConfigured = safe.hasConfiguredAccounts;
        _activeLoanCount = loans.where((l) => !l.isSettled).length;
        _receivableLoans = loans
            .where((l) => !l.isSettled && l.direction == 'LENT')
            .fold<double>(0.0, (s, l) => s + l.remainingAmount);
        _payableLoans = loans
            .where((l) => !l.isSettled && l.direction == 'BORROWED')
            .fold<double>(0.0, (s, l) => s + l.remainingAmount);
        _activeCardCount = cards.length;
        _cardDues = cards.fold<double>(0.0, (s, c) => s + c.outstandingDue);
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _endTimer?.cancel();
    _maxTimer?.cancel();
    _speech.cancel();
    GeneralVoiceService().stopSpeaking();
    _pulse.dispose();
    super.dispose();
  }

  // ── Language ──

  Future<void> _chooseLanguage(AwaazLanguage lang) async {
    HapticFeedback.selectionClick();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_langKey, lang.code);
    if (!mounted) return;
    setState(() {
      _lang = lang;
      _pending = const [];
      _heard = '';
      _failures = 0;
      _warning = false;
      _voiceMissing = false;
      _reply = AwaazPhrases(lang).greeting;
    });
    await _say(_reply);
  }

  // ── Speech in ──

  Future<bool> _ensureSpeech() async {
    if (_speechReady) return true;
    _speechReady = await _speech.initialize(
      onError: _onSpeechError,
      onStatus: (status) {
        // A pass ended (a pause). Keep the session going: the timers decide
        // when the person has really finished.
        if ((status == 'done' || status == 'notListening') && _isListening) {
          final session = _session;
          Future.delayed(
            const Duration(milliseconds: 250),
            () => _startPass(session),
          );
        }
      },
    );
    return _speechReady;
  }

  Future<void> _listen() async {
    final lang = _lang;
    if (lang == null || _phase == _Phase.saving) return;
    if (_phase == _Phase.speaking) await GeneralVoiceService().stopSpeaking();

    final mic = await Permission.microphone.request();
    if (!mic.isGranted) {
      _show(
        _t(
          'माइक की अनुमति दीजिए।',
          'માઇકની પરવાનગી આપો.',
          'Please allow the microphone.',
        ),
      );
      return;
    }
    if (!await _ensureSpeech()) {
      _show(
        _t(
          'इस फ़ोन पर आवाज़ पहचान उपलब्ध नहीं है।',
          'આ ફોન પર અવાજ ઓળખ ઉપલબ્ધ નથી.',
          'Speech recognition is not available on this phone.',
        ),
      );
      return;
    }
    if (!mounted) return;
    // A recognizer still closing from the last turn answers 'busy'; give it
    // a moment instead of failing.
    if (_speech.isListening) {
      await _speech.cancel();
      await Future.delayed(const Duration(milliseconds: 300));
      if (!mounted) return;
    }
    HapticFeedback.lightImpact();
    setState(() {
      _phase = _Phase.listening;
      _heard = '';
      _said = '';
      _partial = '';
      _stuckRetries = 0;
      _session++;
    });
    _pulse.repeat(reverse: true);
    _maxTimer?.cancel();
    _maxTimer = Timer(_maxListen, _finishSession);
    _armEnd(_waitForFirstWord);
    await _startPass(_session);
  }

  Future<void> _startPass(int session) async {
    final lang = _lang;
    if (!mounted || lang == null || !_isListening || session != _session) {
      return;
    }
    if (_speech.isListening) {
      // The last pass has not reported its end yet. Try again shortly
      // rather than never restarting.
      if (_stuckRetries++ < 6) {
        Future.delayed(
          const Duration(milliseconds: 300),
          () => _startPass(session),
        );
      }
      return;
    }
    try {
      await _speech.listen(
        onResult: (r) => _onResult(r, session),
        listenOptions: stt.SpeechListenOptions(
          localeId: lang.speechLocale,
          onDevice: !_allowOnline,
          listenFor: const Duration(seconds: 30),
          pauseFor: const Duration(seconds: 4),
          partialResults: true,
          cancelOnError: true,
          listenMode: stt.ListenMode.dictation,
        ),
      );
    } catch (e) {
      debugPrint('Awaaz listen failed: $e');
      // The mic could not open: end the session instead of showing a mic
      // that is not listening.
      if (session == _session && _isListening) await _finishSession();
    }
  }

  void _armEnd(Duration after) {
    _endTimer?.cancel();
    _endTimer = Timer(after, _finishSession);
  }

  String get _sessionText =>
      [_said, _partial].where((t) => t.trim().isNotEmpty).join(' ').trim();

  void _onResult(SpeechRecognitionResult result, int session) {
    if (!mounted || session != _session || !_isListening) return;
    final words = result.recognizedWords.trim();
    setState(() {
      if (result.finalResult) {
        if (words.isNotEmpty) _said = _said.isEmpty ? words : '$_said $words';
        _partial = '';
      } else {
        _partial = words;
      }
      _heard = _sessionText;
    });
    if (words.isEmpty) return;
    if (result.finalResult) {
      // A phrase ended. Wait a little for more before answering; a yes/no
      // answer is short, so less waiting there.
      _armEnd(
        _pending.isEmpty
            ? _silenceToFinish
            : const Duration(milliseconds: 1000),
      );
    } else {
      _armEnd(_partialSilence); // still talking
    }
  }

  /// Ends the session and answers whatever was said.
  Future<void> _finishSession() async {
    if (!mounted || !_isListening) return;
    final text = _sessionText;
    await _stopSession();
    await _respondTo(text);
  }

  /// Ends the session without answering (a button answered instead).
  Future<void> _stopSession() async {
    _endTimer?.cancel();
    _maxTimer?.cancel();
    _session++;
    _pulse.stop();
    if (mounted) setState(() => _phase = _Phase.idle);
    await _speech.cancel();
  }

  Future<void> _onSpeechError(SpeechRecognitionError error) async {
    debugPrint('Awaaz speech error: ${error.errorMsg}');
    if (!mounted || !_isListening) return;
    const packMissing = {
      'error_language_unavailable',
      'error_language_not_supported',
      'error_server_disconnected',
    };
    const stuck = {'error_client', 'error_busy', 'error_recognizer_busy'};
    if (packMissing.contains(error.errorMsg) && !_allowOnline) {
      await _stopSession();
      _offerOnline();
      return;
    }
    if (error.errorMsg == 'error_network' ||
        error.errorMsg == 'error_network_timeout') {
      await _stopSession();
      _show(
        _t(
          'इंटरनेट नहीं मिला। गुजराती/हिन्दी पहचान के लिए इंटरनेट चाहिए।',
          'ઇન્ટરનેટ નથી. ઓનલાઇન ઓળખ માટે ઇન્ટરનેટ જોઈએ.',
          'No internet. Online recognition needs a connection.',
        ),
      );
      return;
    }
    if (stuck.contains(error.errorMsg)) {
      // The recognizer is stuck. Retry quietly a couple of times; then
      // answer what was heard, or wait for a tap (never a talking loop).
      if (_stuckRetries++ < 2) {
        final session = _session;
        Future.delayed(
          const Duration(milliseconds: 600),
          () => _startPass(session),
        );
        return;
      }
      if (_sessionText.isNotEmpty) {
        await _finishSession();
      } else {
        await _stopSession();
      }
      return;
    }
    // error_no_match / error_speech_timeout: a pass heard nothing. The
    // session continues; the silence timers decide when it is over.
  }

  /// The phone has no offline speech pack for this language. Sending audio
  /// to Google needs the user's explicit choice; DhanPath itself sends nothing.
  Future<void> _offerOnline() async {
    final lang = _lang!;
    final allow = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: const RoundedRectangleBorder(),
        backgroundColor: card,
        title: Text(
          _t(
            '${lang.label} ऑफ़लाइन पैक नहीं है',
            '${lang.label} ઓફલાઇન પેક નથી',
            'No offline ${lang.label} speech pack',
          ),
        ),
        content: Text(
          _t(
            'इस फ़ोन पर ${lang.label} की ऑफ़लाइन आवाज़ पहचान नहीं है। आप Google ऐप की सेटिंग में "ऑफ़लाइन स्पीच" डाउनलोड कर सकते हैं, या ऑनलाइन पहचान चालू कर सकते हैं। ऑनलाइन पहचान में आपकी आवाज़ Google को जाती है; DhanPath कुछ नहीं भेजता।',
            'આ ફોન પર ${lang.label} ની ઓફલાઇન અવાજ ઓળખ નથી. Google એપના સેટિંગમાં "ઓફલાઇન સ્પીચ" ડાઉનલોડ કરો, અથવા ઓનલાઇન ઓળખ ચાલુ કરો. ઓનલાઇન ઓળખમાં તમારો અવાજ Google ને જાય છે; DhanPath કંઈ મોકલતું નથી.',
            'This phone has no offline speech recognition for ${lang.label}. Download it under Google app settings > Offline speech recognition, or turn on online recognition. Online recognition sends your voice to Google; DhanPath itself sends nothing.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_t('नहीं', 'ના', 'Not now')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              _t('ऑनलाइन चालू करें', 'ઓનલાઇન ચાલુ કરો', 'Use online'),
            ),
          ),
        ],
      ),
    );
    if (allow != true || !mounted) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onlineKey, true);
    setState(() => _allowOnline = true);
    await _listen();
  }

  // ── Conversation ──

  AwaazLedger _ledger() {
    final p = context.read<TransactionProvider>();
    return AwaazLedger(
      transactions: p.allTransactions,
      now: DateTime.now(),
      dailyLimit: p.dailyBudgetLimit,
      dailyLeft: p.dailyBudgetLeft,
      todaySpent: p.todaySpent,
      monthlyBudget: p.monthlyBudget,
      monthSpent: p.currentMonthBreakdown.expenses,
      safeToSpend: _safeToSpend,
      safeAccountsConfigured: _safeConfigured,
      receivableLoans: _receivableLoans,
      payableLoans: _payableLoans,
      activeLoanCount: _activeLoanCount,
      cardDuesTotal: _cardDues,
      activeCardCount: _activeCardCount,
    );
  }

  Future<void> _respondTo(String heard) async {
    final lang = _lang;
    if (lang == null || !mounted) return;
    if (_isListening) {
      // A tap answered while the mic was open: close this session first.
      await _stopSession();
    }
    final turn = AwaazEngine.respond(
      lang: lang,
      heard: heard,
      pending: _pending,
      ledger: _ledger(),
      lastSaved: _lastSaved,
    );

    var say = turn.say;
    if (turn.undo && !await _undoLastSave()) say = _p.nothingToUndo;
    var pending = turn.pending;
    if (turn.save) {
      final ok = await _save(_pending);
      if (!ok) {
        say = _p.saveFailed;
        pending = _pending;
      }
    }
    if (!mounted) return;
    setState(() {
      _reply = say;
      _pending = pending;
      _warning = turn.warning;
      _suggestBudget = turn.suggestBudget;
      _failures = turn.retry ? _failures + 1 : 0;
    });
    if (turn.warning) HapticFeedback.heavyImpact();

    await _say(say);
    if (!mounted) return;
    // Hands-free: listen for the yes/no, or for the repeat, but never more
    // than two misses in a row (also while a yes/no is pending): then the
    // big buttons and examples take over instead of a talking loop.
    final listenAgain =
        (turn.awaitsConfirmation || turn.retry) && _failures < 2;
    if (listenAgain && _phase == _Phase.idle) {
      // Let the recognizer close fully after the last session and the
      // spoken reply, or the next start fails as 'busy'.
      await Future.delayed(const Duration(milliseconds: 400));
      if (mounted && _phase == _Phase.idle) await _listen();
    }
  }

  Future<bool> _save(List<ParsedVoiceItem> items) async {
    if (items.isEmpty) return false;
    setState(() => _phase = _Phase.saving);
    final provider = context.read<TransactionProvider>();
    // One timestamp for the batch: undo finds these rows by it.
    final savedAt = DateTime.now();
    try {
      for (final item in items) {
        final tx = item.toTransaction();
        final ok = await provider.addTransaction(
          Transaction(
            amount: tx.amount,
            merchantName: tx.merchantName.isEmpty
                ? (item.type == TransactionType.income
                      ? 'Income'
                      : 'Voice entry')
                : tx.merchantName,
            // A person or an unknown word stays Uncategorized: never guessed.
            category: item.type == TransactionType.income
                ? Categories.income
                : Categories.normalize(item.category),
            type: tx.type,
            date: savedAt,
            fromAccount: tx.fromAccount,
            description: 'Awaaz: ${item.rawClause}',
            currency: 'INR',
          ),
        );
        if (!ok) return false;
      }
      _lastSaved = items;
      _lastSavedAt = savedAt;
      HapticFeedback.mediumImpact();
      return true;
    } catch (e) {
      debugPrint('Awaaz save failed: $e');
      return false;
    } finally {
      if (mounted) setState(() => _phase = _Phase.idle);
    }
  }

  /// Deletes the rows written by the most recent save. Only Awaaz rows with
  /// that exact batch time are touched, never anything else in the ledger.
  Future<bool> _undoLastSave() async {
    final at = _lastSavedAt;
    if (at == null || _lastSaved.isEmpty) return false;
    final provider = context.read<TransactionProvider>();
    final rows = provider.allTransactions.where(
      (t) =>
          t.id != null &&
          !t.isDeleted &&
          (t.description ?? '').startsWith('Awaaz: ') &&
          t.date.difference(at).inMilliseconds.abs() < 1000,
    );
    var removed = 0;
    for (final row in rows.toList()) {
      if (await provider.deleteTransaction(row.id!)) removed++;
    }
    _lastSaved = const [];
    _lastSavedAt = null;
    return removed > 0;
  }

  Future<void> _say(String text) async {
    final lang = _lang;
    if (lang == null || text.isEmpty) return;
    setState(() => _phase = _Phase.speaking);
    final spoke = await GeneralVoiceService().speak(text, lang.ttsTag);
    if (!mounted) return;
    setState(() {
      if (_phase == _Phase.speaking) _phase = _Phase.idle;
      _voiceMissing = !spoke;
    });
  }

  void _show(String message) {
    if (!mounted) return;
    setState(() => _reply = message);
    _say(message);
  }

  String _t(String hi, String gu, String en) =>
      switch (_lang ?? AwaazLanguage.english) {
        AwaazLanguage.hindi => hi,
        AwaazLanguage.gujarati => gu,
        AwaazLanguage.english => en,
      };

  Future<void> _typeInstead() async {
    final text = await TextPromptDialog.show(
      context,
      TextPromptDialog(
        hintText: _p.examples.first,
        fontSize: 20,
        backgroundColor: card,
        showCancel: false,
      ),
    );
    if (text == null || text.trim().isEmpty || !mounted) return;
    setState(() => _heard = text.trim());
    await _respondTo(text.trim());
  }

  // ── UI ──

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const Scaffold(backgroundColor: canvas);
    return Scaffold(
      backgroundColor: canvas,
      body: SafeArea(
        child: _lang == null ? _languagePicker() : _conversation(),
      ),
    );
  }

  Widget _languagePicker() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              icon: const Icon(Icons.arrow_back, color: ink),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          const Spacer(),
          const Icon(Icons.record_voice_over_outlined, size: 56, color: green),
          const SizedBox(height: 16),
          const Text(
            'भाषा चुनें · ભાષા પસંદ કરો · Choose language',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
          const SizedBox(height: 28),
          for (final lang in AwaazLanguage.values) ...[
            SizedBox(
              height: 84,
              child: ElevatedButton(
                onPressed: () => _chooseLanguage(lang),
                style: ElevatedButton.styleFrom(
                  backgroundColor: lang == _lang ? green : card,
                  foregroundColor: lang == _lang ? Colors.white : green,
                  side: const BorderSide(color: green, width: 2),
                  shape: const RoundedRectangleBorder(),
                  elevation: 0,
                ),
                child: Text(
                  lang.label,
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          const Spacer(flex: 2),
        ],
      ),
    );
  }

  Widget _conversation() {
    final lang = _lang!;
    final noBudget = context.select<TransactionProvider, bool>(
      (p) => p.monthlyBudget == null,
    );
    final listening = _phase == _Phase.listening;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top bar
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back, color: ink),
                onPressed: () => Navigator.pop(context),
              ),
              const Text(
                'AWAAZ',
                style: TextStyle(
                  fontSize: 15,
                  letterSpacing: 2,
                  fontWeight: FontWeight.w900,
                  color: green,
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: _t('लिखकर बताइए', 'લખીને કહો', 'Type instead'),
                icon: const Icon(Icons.keyboard_outlined, color: muted),
                onPressed: _phase == _Phase.saving ? null : _typeInstead,
              ),
              OutlinedButton(
                onPressed: () => setState(() => _lang = null),
                style: OutlinedButton.styleFrom(
                  shape: const RoundedRectangleBorder(),
                  side: const BorderSide(color: green),
                  foregroundColor: green,
                ),
                child: Text(
                  lang.label,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            children: [
              _replyCard(),
              const SizedBox(height: 18),
              if (_heard.isNotEmpty) ...[
                Text(
                  _t('आपने कहा', 'તમે કહ્યું', 'You said'),
                  style: const TextStyle(
                    fontSize: 13,
                    color: muted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '"$_heard"',
                  style: const TextStyle(
                    fontSize: 26,
                    height: 1.3,
                    color: ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 18),
              ],
              if (_pending.isNotEmpty) ..._pending.map(_entryRow),
              // Before the first try (also usable without speaking) and
              // again after two misses.
              if (_failures >= 2 || (_heard.isEmpty && _pending.isEmpty))
                _examples(),
              if (_suggestBudget || noBudget) _budgetButton(),
              if (_voiceMissing)
                _note(
                  _t(
                    'इस फ़ोन पर हिन्दी आवाज़ नहीं मिली, इसलिए जवाब सिर्फ़ लिखा दिख रहा है।',
                    'આ ફોન પર ગુજરાતી અવાજ નથી, એટલે જવાબ ફક્ત લખેલો દેખાય છે.',
                    'No voice for this language on the phone, so replies are shown as text.',
                  ),
                ),
            ],
          ),
        ),
        if (_pending.isNotEmpty) _confirmButtons(),
        const SizedBox(height: 8),
        _micButton(listening),
        const SizedBox(height: 8),
        Text(
          switch (_phase) {
            _Phase.listening => _p.listening,
            _Phase.saving => '…',
            _ => _p.tapToSpeak,
          },
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 16,
            color: muted,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _replyCard() {
    final color = _warning ? saffron : green;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: card,
        border: Border(left: BorderSide(color: color, width: 5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              _reply,
              style: TextStyle(
                fontSize: 22,
                height: 1.35,
                color: _warning ? saffron : ink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          IconButton(
            tooltip: _t('फिर से सुनें', 'ફરી સાંભળો', 'Hear again'),
            icon: const Icon(Icons.volume_up_outlined, color: muted),
            onPressed: _phase == _Phase.idle ? () => _say(_reply) : null,
          ),
        ],
      ),
    );
  }

  Widget _entryRow(ParsedVoiceItem item) {
    final income = item.type == TransactionType.income;
    final category = income
        ? Categories.income
        : Categories.normalize(item.category);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: card,
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.merchant.isEmpty ? '—' : item.merchant,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
                Text(
                  category,
                  style: const TextStyle(fontSize: 14, color: muted),
                ),
              ],
            ),
          ),
          Text(
            '${income ? '+' : '−'} ₹${AwaazPhrases.amount(item.amount)}',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w900,
              color: income ? green : ink,
            ),
          ),
        ],
      ),
    );
  }

  Widget _confirmButtons() {
    final busy = _phase == _Phase.saving;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 64,
              child: OutlinedButton(
                onPressed: busy
                    ? null
                    : () {
                        setState(() => _heard = _p.noLabel);
                        _respondTo('nahi');
                      },
                style: OutlinedButton.styleFrom(
                  shape: const RoundedRectangleBorder(),
                  side: const BorderSide(color: ink, width: 2),
                  foregroundColor: ink,
                ),
                child: Text(
                  _p.noLabel,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: SizedBox(
              height: 64,
              child: ElevatedButton(
                onPressed: busy
                    ? null
                    : () {
                        setState(() => _heard = _p.yesLabel);
                        _respondTo('haan');
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: green,
                  foregroundColor: Colors.white,
                  shape: const RoundedRectangleBorder(),
                ),
                child: Text(
                  _p.yesLabel,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _micButton(bool listening) {
    return Center(
      child: Semantics(
        button: true,
        label: _p.tapToSpeak,
        child: GestureDetector(
          onTap: () {
            if (_phase == _Phase.saving) return;
            if (listening) {
              _finishSession();
            } else {
              _listen();
            }
          },
          child: AnimatedBuilder(
            animation: _pulse,
            builder: (_, child) => Transform.scale(
              scale: listening ? 1 + _pulse.value * 0.06 : 1,
              child: child,
            ),
            child: Container(
              width: 150,
              height: 150,
              color: listening ? saffron : green,
              child: Icon(
                listening ? Icons.stop_rounded : Icons.mic_rounded,
                color: Colors.white,
                size: 76,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _examples() {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _p.trySaying,
            style: const TextStyle(
              fontSize: 15,
              color: muted,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          for (final example in _p.examples)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton(
                onPressed: () {
                  setState(() => _heard = example);
                  _respondTo(example);
                },
                style: OutlinedButton.styleFrom(
                  shape: const RoundedRectangleBorder(),
                  side: const BorderSide(color: border),
                  backgroundColor: card,
                  foregroundColor: ink,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: Text(
                  example,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _budgetButton() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: OutlinedButton.icon(
        onPressed: () async {
          final provider = context.read<TransactionProvider>();
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const MonthlyBudgetScreen()),
          );
          await provider.refreshMonthlyBudget();
        },
        icon: const Icon(Icons.account_balance_wallet_outlined),
        label: Text(_t('बजट सेट करें', 'બજેટ સેટ કરો', 'Set a budget')),
        style: OutlinedButton.styleFrom(
          shape: const RoundedRectangleBorder(),
          side: const BorderSide(color: green),
          foregroundColor: green,
          padding: const EdgeInsets.symmetric(vertical: 14),
          textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }

  Widget _note(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(text, style: const TextStyle(fontSize: 13, color: muted)),
  );
}
