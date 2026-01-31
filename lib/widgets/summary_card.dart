import 'package:flutter/material.dart';

class SummaryCard extends StatelessWidget {
  final String title;
  final String amount;
  final String subtitle;
  final bool isPrimary; // To distinguish between the two cards styles
  final VoidCallback? onTap;

  const SummaryCard({
    super.key,
    required this.title,
    required this.amount,
    required this.subtitle,
    this.isPrimary = true,
    Color? backgroundColor,
    Color? amountColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Premium gradient colors - theme aware
    final Color startColor;
    final Color endColor;
    final Color textColor;
    final Color accentColor;
    final Color subtitleBgColor;
    final Color subtitleTextColor;

    if (isPrimary) {
      // Primary card - Dark gradient in both themes for premium look
      startColor = isDark ? const Color(0xFF1A1A2E) : const Color(0xFF1A1A2E);
      endColor = isDark ? const Color(0xFF16213E) : const Color(0xFF0F3460);
      textColor = Colors.white;
      accentColor = const Color(0xFF64B5F6);
      subtitleBgColor = Colors.blue.withOpacity(0.2);
      subtitleTextColor = Colors.blue.shade200;
    } else {
      // Secondary card - Light/White gradient
      startColor = isDark ? const Color(0xFF2D2D2D) : Colors.white;
      endColor = isDark ? const Color(0xFF1E1E1E) : const Color(0xFFF8F9FA);
      textColor = isDark ? Colors.white : Colors.black87;
      accentColor = const Color(0xFF2E7D32);
      subtitleBgColor = Colors.green.withOpacity(isDark ? 0.2 : 0.1);
      subtitleTextColor = isDark
          ? Colors.green.shade300
          : Colors.green.shade700;
    }

    return Card(
      elevation: isDark ? 4 : 8,
      shadowColor: isPrimary
          ? Colors.blue.withOpacity(isDark ? 0.3 : 0.2)
          : Colors.green.withOpacity(isDark ? 0.3 : 0.15),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: isDark && !isPrimary
            ? BorderSide(color: Colors.white.withOpacity(0.1))
            : BorderSide.none,
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [startColor, endColor],
            ),
          ),
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title.toUpperCase(),
                style: TextStyle(
                  fontSize: 10,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w600,
                  color: textColor.withOpacity(0.7),
                ),
              ),
              const SizedBox(height: 12),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  amount,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: subtitleBgColor,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: subtitleTextColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
