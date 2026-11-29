import 'package:flutter/material.dart';

class HelpFaqScreen extends StatelessWidget {
  const HelpFaqScreen({super.key});

  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'Help & FAQ',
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
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        children: [
          _buildSection('GETTING STARTED'),
          _buildFaqItem(
            'How does DhanPath track my expenses?',
            'DhanPath stores transaction records locally. If you enable SMS or notification access on Android, it parses financial activity on your device; manual entry is also available.',
          ),
          _buildFaqItem(
            'Why do I need to grant SMS permission?',
            'SMS permission lets DhanPath parse incoming bank messages. We only process financial debit/credit messages from verified sender headers; personal texts are ignored and never leave your phone.',
          ),

          const SizedBox(height: 18),
          _buildSection('VOICE & TRANSACTIONS'),
          _buildFaqItem(
            'How does "Yes Boss" Voice Logging work?',
            'Tap Awaaz on the home screen, pick Hindi, Gujarati or English, and speak (for example "chai 20" or "500 रमेश को दिए"). DhanPath reads the entry back and saves only after you say yes or tap Yes. Ask "aaj kitna bacha?" to hear what is left today. Recognition is on-device by default; online recognition is used only if you allow it.',
          ),
          _buildFaqItem(
            'Why is a transaction showing the wrong category?',
            'Tap on any transaction in Activity to change its category instantly, or create an Automation Rule in Settings to auto-route recurring merchant names.',
          ),
          _buildFaqItem(
            'What does "Unrecognized SMS" mean?',
            'Messages from non-standard financial institutions that could not be parsed automatically are placed in Settings → Unrecognized SMS for manual review.',
          ),

          const SizedBox(height: 18),
          _buildSection('BUDGETS & HEATMAP'),
          _buildFaqItem(
            'What is the 50 / 30 / 20 Split?',
            'It follows the golden budgeting rule: 50% for Essentials (Rent, Groceries, Fuel), 30% for Wants (Dining, Shopping, Movies), and 20% for Savings & Investments.',
          ),
          _buildFaqItem(
            'How does the 30-Day Activity Heatmap work?',
            'In Reports, the GitHub-style commit grid shows your daily spending intensity. Lighter green means frugal spending, dark green means heavy spend days, and orange indicates days exceeding daily limits.',
          ),

          const SizedBox(height: 18),
          _buildSection('SECURITY & PRIVACY'),
          _buildFaqItem(
            'Is my financial data uploaded to any server?',
            'DhanPath does not upload financial records to a DhanPath server. Google Play or Apple handles Pro purchases. If you export a file, the destination you choose may store or transmit it.',
          ),
          _buildFaqItem(
            'How do I backup or export my records?',
            'Use Reports for a PDF or CSV export. Settings → Backup & Restore creates a password-protected .dhanpath backup; keep its password separately. Older .db backups can still be restored, but they are unencrypted. CSV and PDF exports are readable files.',
          ),

          const SizedBox(height: 32),
          Center(
            child: Column(
              children: const [
                Text(
                  'DhanPath Pro · Offline Financial OS',
                  style: TextStyle(
                    color: textMuted,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Local transaction data · No DhanPath account service',
                  style: TextStyle(color: textMuted, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildSection(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 8, top: 4),
      child: Text(
        title,
        style: const TextStyle(
          color: textMuted,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _buildFaqItem(String question, String answer) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: cardBg,
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: ExpansionTile(
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        collapsedShape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
        ),
        title: Text(
          question,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14,
            color: textDark,
          ),
        ),
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            answer,
            style: const TextStyle(color: textMuted, fontSize: 13, height: 1.5),
          ),
        ],
      ),
    );
  }
}
