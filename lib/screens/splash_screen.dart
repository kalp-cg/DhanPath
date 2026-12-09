import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../widgets/dhanpath_logo.dart';

/// The one launch screen: the धनPath wordmark on paper.
///
/// The Android launch screen before it is a plain canvas of the same colour
/// (no icon), so the brand appears once. The wordmark rises in, its saffron
/// path line draws, the tagline follows, then everything dissolves into the
/// app. Tap anywhere to skip.
class SplashScreen extends StatefulWidget {
  final VoidCallback onComplete;

  const SplashScreen({super.key, required this.onComplete});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _enter;
  late final Animation<double> _line;
  late final Animation<double> _tagline;
  late final Animation<double> _exit;
  bool _hapticFired = false;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );

    // Wordmark fades in and rises a few pixels (0.0 to 0.30).
    _enter = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.30, curve: Curves.easeOutCubic),
    );
    // Saffron path line draws under it (0.18 to 0.58).
    _line = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.18, 0.58, curve: Curves.easeInOutCubic),
    );
    // Tagline and privacy seal (0.45 to 0.70).
    _tagline = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.45, 0.70, curve: Curves.easeOut),
    );
    // Dissolve into the app (0.86 to 1.0).
    _exit = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.86, 1.0, curve: Curves.easeInOutCubic),
      ),
    );

    _controller.addListener(() {
      if (_controller.value >= 0.58 && !_hapticFired) {
        _hapticFired = true;
        HapticFeedback.lightImpact();
      }
    });
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) _finish();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isAnimating || _controller.value > 0) return;
    if (MediaQuery.of(context).disableAnimations) {
      // Reduced motion: show the finished wordmark briefly, no movement.
      _controller.value = 0.85;
      Future.delayed(const Duration(milliseconds: 700), _finish);
    } else {
      _controller.forward();
    }
  }

  void _finish() {
    if (_completed || !mounted) return;
    _completed = true;
    widget.onComplete();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const canvasBg = Color(0xFFF5F2EB);
    const mutedColor = Color(0xFF66605B);

    return Scaffold(
      backgroundColor: canvasBg,
      body: GestureDetector(
        onTap: _finish,
        behavior: HitTestBehavior.opaque,
        child: Semantics(
          label: 'DhanPath',
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final exit = _exit.value;
              return Opacity(
                opacity: exit,
                child: Stack(
                  children: [
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Opacity(
                            opacity: _enter.value,
                            child: Transform.translate(
                              offset: Offset(0, 14 * (1 - _enter.value)),
                              child: DhanPathLogo(
                                fontSize: 48,
                                lineProgress: _line.value,
                              ),
                            ),
                          ),
                          const SizedBox(height: 22),
                          Opacity(
                            opacity: _tagline.value,
                            child: Text(
                              'धनपथ · PATH OF WEALTH',
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: mutedColor,
                                letterSpacing: 2.2 + _tagline.value * 1.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 40,
                      child: Opacity(
                        opacity: _tagline.value,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: const Color(0xFFD9D3C5),
                              ),
                              color: const Color(0xFFFBFAF6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.shield_outlined,
                                  size: 13,
                                  color: Color(0xFF14532D),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'LOCAL RECORDS · NO APP ACCOUNT',
                                  style: GoogleFonts.inter(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: mutedColor,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
