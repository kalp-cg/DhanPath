import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/pro_purchase_service.dart';

class ProPaywallScreen extends StatefulWidget {
  final String? triggerReason;

  const ProPaywallScreen({super.key, this.triggerReason});

  static Future<bool?> show(BuildContext context, {String? triggerReason}) {
    HapticFeedback.lightImpact();
    // Demo and hackathon builds: --dart-define=DHANPATH_UNLOCK_PRO=true
    if (kUnlockPro || ProPurchaseService.instance.isPro) {
      return Future.value(true);
    }
    return Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ProPaywallScreen(triggerReason: triggerReason),
      ),
    );
  }

  @override
  State<ProPaywallScreen> createState() => _ProPaywallScreenState();
}

class _ProPaywallScreenState extends State<ProPaywallScreen> {
  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);
  static const sageTint = Color(0xFFDEE7DF);

  final _purchases = ProPurchaseService.instance;
  bool _didComplete = false;

  @override
  void initState() {
    super.initState();
    _purchases.addListener(_onPurchaseChanged);
    _purchases.initialize();
  }

  void _onPurchaseChanged() {
    if (_purchases.isPro && mounted && !_didComplete) {
      _didComplete = true;
      Navigator.pop(context, true);
    }
  }

  @override
  void dispose() {
    _purchases.removeListener(_onPurchaseChanged);
    super.dispose();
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
          icon: const Icon(Icons.close_rounded, color: textDark),
          onPressed: () => Navigator.pop(context, false),
        ),
        actions: [
          TextButton(
            onPressed: _purchases.isProcessingPurchase
                ? null
                : _purchases.restorePurchases,
            child: const Text(
              'RESTORE',
              style: TextStyle(
                color: heroGreen,
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ],
      ),
      body: AnimatedBuilder(
        animation: _purchases,
        builder: (context, _) {
          final product = _purchases.product;
          return SafeArea(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              children: [
                Center(
                  child: Container(
                    width: 64,
                    height: 64,
                    color: heroGreen,
                    child: const Icon(
                      Icons.shield_outlined,
                      color: Colors.white,
                      size: 32,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Useful exports.\nYour records stay yours.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: textDark,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  widget.triggerReason ??
                      'Unlock financial-year PDF statements for your records or CA.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: textMuted, fontSize: 13),
                ),
                const SizedBox(height: 24),
                _buildFeatureRow(
                  icon: Icons.picture_as_pdf_outlined,
                  title: 'Financial-year PDF statements',
                  subtitle:
                      'Share your recorded income and expenses as a PDF. CSV exports remain free. This is not tax advice or an ITR filing.',
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cardBg,
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'DhanPath Pro · Lifetime',
                              style: TextStyle(
                                color: textDark,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            SizedBox(height: 3),
                            Text(
                              'One-time purchase through the app store',
                              style: TextStyle(color: textMuted, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      if (_purchases.isLoading)
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        Text(
                          product?.price ?? '—',
                          style: const TextStyle(
                            color: textDark,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                    ],
                  ),
                ),
                if (_purchases.message case final message?) ...[
                  const SizedBox(height: 12),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: textMuted, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 16),
                if (_purchases.isPro)
                  ElevatedButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: _buttonStyle(),
                    child: const Text('CONTINUE TO YOUR EXPORT'),
                  )
                else
                  ElevatedButton(
                    onPressed:
                        product == null ||
                            _purchases.isLoading ||
                            _purchases.isProcessingPurchase
                        ? null
                        : () {
                            HapticFeedback.mediumImpact();
                            _purchases.buyPro();
                          },
                    style: _buttonStyle(),
                    child: _purchases.isProcessingPurchase
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            product == null
                                ? 'PURCHASE UNAVAILABLE'
                                : 'BUY LIFETIME PRO · ${product.price}',
                          ),
                  ),
                const SizedBox(height: 12),
                const Text(
                  'The price shown by the store is charged once. Restore your purchase on another device using the same store account.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: textMuted, fontSize: 11, height: 1.4),
                ),
                const SizedBox(height: 20),
              ],
            ),
          );
        },
      ),
    );
  }

  ButtonStyle _buttonStyle() {
    return ElevatedButton.styleFrom(
      backgroundColor: heroGreen,
      foregroundColor: Colors.white,
      disabledBackgroundColor: heroGreen.withValues(alpha: 0.45),
      padding: const EdgeInsets.symmetric(vertical: 16),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      elevation: 0,
    );
  }

  Widget _buildFeatureRow({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: cardBg,
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            color: sageTint,
            child: Icon(icon, color: heroGreen, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: textDark,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: textMuted,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
