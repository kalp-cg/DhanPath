import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../widgets/dhanpath_logo.dart';

/// Official Animated Splash Screen for DhanPath
/// Implements cinematic stroke drawing of the signature saffron path underline,
/// tracked typography reveals, and seamless dissolve into the main workspace.
class SplashScreen extends StatefulWidget {
  final VoidCallback onComplete;

  const SplashScreen({super.key, required this.onComplete});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scale;
  late Animation<double> _settle;
  late Animation<double> _wordmarkFade;
  late Animation<double> _lineProgress;
  late Animation<double> _subtitleFade;
  late Animation<double> _fadeOut;
  bool _hapticFired = false;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );

    // 1. Continue from the native launch screen: the emblem is already
    //    visible at the centre, so it starts fully opaque and slightly larger,
    //    then settles upward to make room for the name (0.0 to 0.35).
    _settle = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.35, curve: Curves.easeOutCubic),
    );

    _scale = Tween<double>(begin: 1.25, end: 1.0).animate(_settle);

    // 2. Name appears under the emblem and its path line draws (0.25 to 0.65)
    _wordmarkFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.25, 0.5, curve: Curves.easeOut),
    );

    _lineProgress = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.30, 0.65, curve: Curves.easeInOutCubic),
      ),
    );

    // 3. Subtitle fade in with tracked letter spacing (0.55 to 0.82)
    _subtitleFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.55, 0.82, curve: Curves.easeOut),
      ),
    );

    // 4. Smooth dissolve to main app (0.88 to 1.0)
    _fadeOut = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.88, 1.0, curve: Curves.easeInOutCubic),
      ),
    );

    _controller.addListener(() {
      // Tactile click right when the line finishes horizontal run and hooks upward
      if (_controller.value >= 0.65 && !_hapticFired) {
        _hapticFired = true;
        HapticFeedback.lightImpact();
      }
    });

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        widget.onComplete();
      }
    });

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final canvasBg = isDark ? const Color(0xFF14532D) : const Color(0xFFF5F2EB);
    final subtitleColor = isDark
        ? const Color(0xFFE0DBCF)
        : const Color(0xFF66605B);
    final badgeBorder = isDark ? Colors.white24 : const Color(0xFFD9D3C5);

    return Scaffold(
      backgroundColor: canvasBg,
      body: GestureDetector(
        onTap: widget.onComplete, // Tap anywhere to skip instantly
        behavior: HitTestBehavior.opaque,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final overallOpacity = _fadeOut.value.clamp(0.0, 1.0);
            // Moves the column so the emblem sits at the exact screen centre
            // at t=0, where the native launch icon was drawn.
            final lift = 55.0 * (1 - _settle.value);

            return Opacity(
              opacity: overallOpacity,
              child: Stack(
                children: [
                  // Center Brand Presentation
                  Center(
                    child: Transform.translate(
                      offset: Offset(0, lift),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // 1. Square Emblem Card (from Brand Guidelines)
                          Container(
                            decoration: BoxDecoration(
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.08),
                                  blurRadius: 18,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Transform.scale(
                              scale: _scale.value,
                              // The native icon already shows the full line.
                              child: const DhanPathSquareMark(size: 78),
                            ),
                          ),

                          const SizedBox(height: 28),

                          // 2. Full Wordmark "धनPath" with dynamic stroke animation
                          Opacity(
                            opacity: _wordmarkFade.value,
                            child: DhanPathLogo(
                              fontSize: 38,
                              isDark: isDark,
                              showSubtitle: false,
                              lineProgress: _lineProgress.value,
                            ),
                          ),

                          const SizedBox(height: 16),

                          // 3. Subtitle with Tracked Letter-Spacing
                          Opacity(
                            opacity: _subtitleFade.value,
                            child: Text(
                              'धनपथ · PATH OF WEALTH',
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: subtitleColor,
                                letterSpacing:
                                    2.2 + (_subtitleFade.value * 1.5),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Bottom Privacy & Engineering Seal
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 40,
                    child: Opacity(
                      opacity: (_subtitleFade.value * _fadeOut.value).clamp(
                        0.0,
                        1.0,
                      ),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: badgeBorder,
                                width: 1.0,
                              ),
                              color: isDark
                                  ? Colors.black12
                                  : const Color(0xFFFBFAF6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.shield_outlined,
                                  size: 13,
                                  color: isDark
                                      ? const Color(0xFFD97706)
                                      : const Color(0xFF14532D),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'LOCAL RECORDS · NO APP ACCOUNT',
                                  style: GoogleFonts.inter(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: subtitleColor,
                                    letterSpacing: 1.2,
                                  ),
                                ),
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
          },
        ),
      ),
    );
  }
}
