import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/user_preferences_service.dart';
import '../widgets/dhanpath_logo.dart';

/// Beautiful onboarding screen — asks name + country/currency
/// Shown only on first launch
class OnboardingScreen extends StatefulWidget {
  final VoidCallback onComplete;

  const OnboardingScreen({super.key, required this.onComplete});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with TickerProviderStateMixin {
  final _nameController = TextEditingController();
  final _searchController = TextEditingController();
  CountryCurrency? _selectedCountry;
  int _step = 0; // 0 = name, 1 = country
  bool _isSaving = false;
  String _searchQuery = '';

  late AnimationController _fadeCtrl;
  late Animation<double> _fadeAnim;
  late AnimationController _slideCtrl;
  late Animation<Offset> _slideAnim;

  // Button press animation
  final _buttonScaleNotifier = ValueNotifier<double>(1.0);

  @override
  void initState() {
    super.initState();
    // Smoother spring-based animations
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOutCubic);
    _slideCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.12), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _slideCtrl,
            curve: const Cubic(0.34, 1.56, 0.64, 1), // Spring curve
          ),
        );
    _fadeCtrl.forward();
    _slideCtrl.forward();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _searchController.dispose();
    _fadeCtrl.dispose();
    _slideCtrl.dispose();
    _buttonScaleNotifier.dispose();
    super.dispose();
  }

  void _goToCountryStep() {
    if (_nameController.text.trim().isEmpty) {
      HapticFeedback.lightImpact();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please enter your name')));
      return;
    }
    // Smooth haptic feedback
    HapticFeedback.mediumImpact();
    // Hide keyboard smoothly
    FocusScope.of(context).unfocus();
    _fadeCtrl.reset();
    _slideCtrl.reset();
    setState(() => _step = 1);
    _fadeCtrl.forward();
    _slideCtrl.forward();
  }

  void _goBack() {
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    _fadeCtrl.reset();
    _slideCtrl.reset();
    setState(() => _step = 0);
    _fadeCtrl.forward();
    _slideCtrl.forward();
  }

  Future<void> _finish() async {
    if (_selectedCountry == null) {
      HapticFeedback.lightImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select your country')),
      );
      return;
    }
    HapticFeedback.heavyImpact();
    setState(() => _isSaving = true);
    await UserPreferencesService().saveOnboarding(
      name: _nameController.text.trim(),
      country: _selectedCountry!.country,
      currencyCode: _selectedCountry!.code,
      currencySymbol: _selectedCountry!.symbol,
    );
    await CurrencyHelper.initialize();
    if (mounted) {
      widget.onComplete();
    }
  }

  @override
  Widget build(BuildContext context) {
    const canvasBg = Color(0xFFF5F2EB);
    const forestGreen = Color(0xFF14532D);
    const borderColor = Color(0xFFD9D3C5);
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: canvasBg,
      // Smooth keyboard resize without overflow
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 400),
          switchInCurve: Curves.easeInOut,
          switchOutCurve: Curves.easeInOut,
          transitionBuilder: (child, animation) {
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0.05, 0),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            );
          },
          child: _step == 0
              ? _buildNameStep(cs, isDark)
              : _buildCountryStep(cs, isDark),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 8, 28, 16),
          child: SizedBox(
            width: double.infinity,
            height: 52,
            child: _step == 0
                ? ElevatedButton(
                    onPressed: _goToCountryStep,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: forestGreen,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Text(
                          'CONTINUE',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2,
                          ),
                        ),
                        SizedBox(width: 8),
                        Icon(Icons.arrow_forward_rounded, size: 16),
                      ],
                    ),
                  )
                : ElevatedButton(
                    onPressed: _isSaving ? null : _finish,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _selectedCountry != null
                          ? forestGreen
                          : borderColor,
                      foregroundColor: _selectedCountry != null
                          ? Colors.white
                          : const Color(0xFF66605B),
                      elevation: 0,
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                _selectedCountry != null
                                    ? 'GET STARTED (${_selectedCountry!.symbol})'
                                    : 'SELECT A COUNTRY',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.2,
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(Icons.arrow_forward_rounded, size: 16),
                            ],
                          ),
                  ),
          ),
        ),
      ),
    );
  }

  // ─── Step 1: Name ───
  Widget _buildNameStep(ColorScheme cs, bool isDark) {
    const forestGreen = Color(0xFF14532D);
    const cardBg = Color(0xFFFBFAF6);
    const borderColor = Color(0xFFD9D3C5);
    const textDark = Color(0xFF1C1917);
    const textMuted = Color(0xFF66605B);

    return FadeTransition(
      opacity: _fadeAnim,
      child: SlideTransition(
        position: _slideAnim,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 28),
              // Square Brand Emblem Mark (White 'धन' on Forest Green with Saffron Step)
              Container(
                decoration: BoxDecoration(
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const DhanPathSquareMark(size: 64),
              ),
              const SizedBox(height: 20),
              const Text(
                'WELCOME TO',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: textMuted,
                  letterSpacing: 2.0,
                ),
              ),
              const SizedBox(height: 8),
              // Official "धन Path" Logo & Subtitle
              const DhanPathLogo(fontSize: 32, showSubtitle: true),
              const SizedBox(height: 12),
              const Text(
                'Your offline-first personal finance companion.\nNo account. No DhanPath servers. No ads or tracking.',
                style: TextStyle(fontSize: 14, height: 1.5, color: textMuted),
              ),
              const SizedBox(height: 28),
              const Text(
                'WHAT SHOULD WE CALL YOU?',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: textDark,
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(height: 10),
              // Clean, high-performance Khadi Paper text field
              TextField(
                controller: _nameController,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: textDark,
                ),
                decoration: const InputDecoration(
                  hintText: 'Enter your name',
                  hintStyle: TextStyle(
                    color: Color(0xFF9E988F),
                    fontWeight: FontWeight.w400,
                  ),
                  filled: true,
                  fillColor: cardBg,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.zero,
                    borderSide: BorderSide(color: borderColor, width: 1.0),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.zero,
                    borderSide: BorderSide(color: forestGreen, width: 1.5),
                  ),
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                  prefixIcon: Icon(
                    Icons.person_outline_rounded,
                    color: forestGreen,
                    size: 20,
                  ),
                ),
                onSubmitted: (_) => _goToCountryStep(),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Step 2: Country / Currency ───
  Widget _buildCountryStep(ColorScheme cs, bool isDark) {
    const forestGreen = Color(0xFF14532D);
    const cardBg = Color(0xFFFBFAF6);
    const borderColor = Color(0xFFD9D3C5);
    const textDark = Color(0xFF1C1917);
    const textMuted = Color(0xFF66605B);

    final filtered = _searchQuery.isEmpty
        ? CountryCurrency.all
        : CountryCurrency.all
              .where(
                (c) =>
                    c.country.toLowerCase().contains(
                      _searchQuery.toLowerCase(),
                    ) ||
                    c.code.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                    c.symbol.contains(_searchQuery),
              )
              .toList();

    return FadeTransition(
      opacity: _fadeAnim,
      child: SlideTransition(
        position: _slideAnim,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 28, 28, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: _goBack,
                    child: Row(
                      children: const [
                        Icon(
                          Icons.arrow_back_rounded,
                          size: 18,
                          color: textMuted,
                        ),
                        SizedBox(width: 6),
                        Text(
                          'Back',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Hi ${_nameController.text.trim()}',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: textDark,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Select your country to set your primary currency',
                    style: TextStyle(fontSize: 13, color: textMuted),
                  ),
                  const SizedBox(height: 16),
                  // Search
                  TextField(
                    controller: _searchController,
                    onChanged: (v) => setState(() => _searchQuery = v),
                    style: const TextStyle(fontSize: 15, color: textDark),
                    decoration: InputDecoration(
                      hintText: 'Search country or currency...',
                      hintStyle: const TextStyle(color: Color(0xFF9E988F)),
                      filled: true,
                      fillColor: cardBg,
                      enabledBorder: const OutlineInputBorder(
                        borderRadius: BorderRadius.zero,
                        borderSide: BorderSide(color: borderColor, width: 1.0),
                      ),
                      focusedBorder: const OutlineInputBorder(
                        borderRadius: BorderRadius.zero,
                        borderSide: BorderSide(color: forestGreen, width: 1.5),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: forestGreen,
                        size: 20,
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(
                                Icons.clear_rounded,
                                size: 18,
                                color: textMuted,
                              ),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Country list (0px sharp cards)
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                itemCount: filtered.length,
                itemBuilder: (context, index) {
                  final c = filtered[index];
                  final isSelected = _selectedCountry?.country == c.country;

                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedCountry = c);
                    },
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 13,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected ? const Color(0xFFDEE7DF) : cardBg,
                        border: Border.all(
                          color: isSelected ? forestGreen : borderColor,
                          width: isSelected ? 1.5 : 1.0,
                        ),
                      ),
                      child: Row(
                        children: [
                          Text(c.flag, style: const TextStyle(fontSize: 22)),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  c.country,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: textDark,
                                  ),
                                ),
                                Text(
                                  '${c.code} (${c.symbol})',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (isSelected)
                            const Icon(
                              Icons.check_circle_rounded,
                              color: forestGreen,
                              size: 20,
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
