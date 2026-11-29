import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Official DhanPath Brand Logo Widget
/// Implements exact typography & architectural path line from brand specifications
class DhanPathLogo extends StatelessWidget {
  final double fontSize;
  final bool isDark;
  final bool showSubtitle;
  final double lineProgress; // 0.0 to 1.0 for entrance stroke animation

  const DhanPathLogo({
    super.key,
    this.fontSize = 24,
    this.isDark = false,
    this.showSubtitle = false,
    this.lineProgress = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    const saffronOrange = Color(0xFFD97706);
    final devanagariColor = isDark ? saffronOrange : const Color(0xFF14532D);
    final pathColor = isDark ? Colors.white : const Color(0xFF1C1917);
    final subtitleColor = isDark ? Colors.white70 : const Color(0xFF66605B);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: CustomPaint(
            painter: AnimatedLogoUnderlinePainter(
              color: saffronOrange,
              progress: lineProgress,
              strokeWidth: fontSize * 0.13,
            ),
            child: Padding(
              padding: EdgeInsets.only(
                bottom: fontSize * 0.28,
                right: fontSize * 0.15,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    'धन',
                    style: GoogleFonts.rozhaOne(
                      fontSize: fontSize * 1.05,
                      fontWeight: FontWeight.w700,
                      color: devanagariColor,
                      height: 1.0,
                    ),
                  ),
                  SizedBox(width: fontSize * 0.12),
                  Text(
                    'Path',
                    style: GoogleFonts.playfairDisplay(
                      fontSize: fontSize,
                      fontWeight: FontWeight.w800,
                      color: pathColor,
                      height: 1.0,
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (showSubtitle) ...[
          SizedBox(height: fontSize * 0.35),
          Text(
            'धनपथ · PATH OF WEALTH',
            style: GoogleFonts.inter(
              fontSize: fontSize * 0.32,
              fontWeight: FontWeight.w600,
              color: subtitleColor,
              letterSpacing: 2.5,
            ),
          ),
        ],
      ],
    );
  }
}

/// Square Brand Emblem Mark (App Icon representation)
/// Deep Forest Green with white Devanagari 'धन' and Saffron architectural step
class DhanPathSquareMark extends StatelessWidget {
  final double size;
  final double lineProgress;

  const DhanPathSquareMark({
    super.key,
    this.size = 96,
    this.lineProgress = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    const forestGreen = Color(0xFF14532D);
    const saffronOrange = Color(0xFFD97706);
    final fontSize = size * 0.44;

    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: forestGreen,
      ),
      child: Center(
        child: CustomPaint(
          painter: AnimatedLogoUnderlinePainter(
            color: saffronOrange,
            progress: lineProgress,
            strokeWidth: fontSize * 0.13,
          ),
          child: Padding(
            padding: EdgeInsets.only(
              bottom: fontSize * 0.26,
              right: fontSize * 0.14,
            ),
            child: Text(
              'धन',
              style: GoogleFonts.rozhaOne(
                fontSize: fontSize,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                height: 1.0,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Custom painter for the signature Saffron Path line with an upward 90-degree step hook
class AnimatedLogoUnderlinePainter extends CustomPainter {
  final Color color;
  final double progress; // 0.0 to 1.0
  final double strokeWidth;

  const AnimatedLogoUnderlinePainter({
    required this.color,
    this.progress = 1.0,
    this.strokeWidth = 3.5,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;

    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.square
      ..style = PaintingStyle.stroke;

    final y = size.height - (strokeWidth / 2);
    final uptickHeight = strokeWidth * 2.4;

    // First 82% is horizontal stroke
    final horizProgress = (progress / 0.82).clamp(0.0, 1.0);
    final currentX = size.width * horizProgress;

    canvas.drawLine(Offset(0, y), Offset(currentX, y), paint);

    // Remaining 18% is the vertical step hook
    if (progress > 0.82) {
      final vertProgress = ((progress - 0.82) / 0.18).clamp(0.0, 1.0);
      final currentY = y - (uptickHeight * vertProgress);
      canvas.drawLine(Offset(size.width, y), Offset(size.width, currentY), paint);
    }
  }

  @override
  bool shouldRepaint(covariant AnimatedLogoUnderlinePainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
  }
}
