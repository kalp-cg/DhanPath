import 'package:flutter/material.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);
  static const sageTint = Color(0xFFDEE7DF);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        backgroundColor: canvasBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: textDark),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Privacy Policy',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: textDark,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            color: heroGreen,
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'LOCAL FINANCE DATA',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 0.8,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'DhanPath does not operate a cloud account or backend for your financial records.',
                  style: TextStyle(fontSize: 13, color: Colors.white70),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _buildSection(
            icon: Icons.storage_rounded,
            title: 'Data stored in DhanPath',
            items: [
              'Transactions, categories, budgets, preferences, and app-lock settings are stored in app-local storage.',
              'DhanPath does not upload financial records to a DhanPath server. Android cloud backup is disabled; iOS app storage is excluded from device backup.',
              'Settings > Erase All DhanPath Data permanently deletes every transaction, account, budget, rule, saved message, your PIN and all settings from this phone. Clear All Transactions removes only transaction history.',
            ],
          ),
          _buildSection(
            icon: Icons.sms_rounded,
            title: 'SMS and notification access',
            items: [
              'On Android, SMS access is used to find and parse financial messages on the device. DhanPath does not send or modify SMS messages.',
              'OTPs and messages from personal phone numbers are never stored. A message the parsers cannot read is kept for your review only if it comes from a bank or service and mentions an amount, and at most 500 are kept.',
              'If you enable notification access, only notifications from a fixed list of known payment and bank apps are parsed on the device. Every other app, including chat, SMS and email apps, is ignored.',
              'Message and notification content is never written to the device log.',
              'These permissions are optional; you can enter transactions manually.',
            ],
          ),
          _buildSection(
            icon: Icons.mic_rounded,
            title: 'Voice input',
            items: [
              'Voice recognition runs in on-device mode by default. If the phone has no offline speech pack for your language, DhanPath asks before using the phone\'s online recognition, which sends that audio to the phone\'s speech provider (usually Google). You can decline and type instead.',
              'The notification shortcut does not listen for a wake word. Microphone access is requested only after you open voice entry.',
              'DhanPath does not send voice recordings to its own servers.',
            ],
          ),
          _buildSection(
            icon: Icons.ios_share_rounded,
            title: 'Backups and exports',
            items: [
              'DhanPath database backups are encrypted on your device with a password you choose before they are shared. DhanPath cannot recover a forgotten backup password.',
              'Older .db backups can be restored after confirmation, but those files are not encrypted. CSV and PDF exports are also readable files.',
              'When you share or save a file, the destination you choose may store or transmit it under its own terms. DhanPath does not receive a copy.',
              'The copy DhanPath creates for sharing, and copies of statements or backups you import, are deleted from the app\'s storage the next time the app starts (shared files after 30 minutes).',
            ],
          ),
          _buildSection(
            icon: Icons.shopping_bag_outlined,
            title: 'In-app purchases and network use',
            items: [
              'Google Play or Apple processes Pro purchases and restorations. The store handles payment details; DhanPath receives the product purchase status and stores the Pro entitlement on the device.',
              'The app has no DhanPath account service, analytics, or advertising SDK. The only built-in component that connects to the internet is Google Play Billing, used for Pro purchases; it reports purchase activity to Google.',
              'Opening an external link or choosing a share destination connects to the service you choose.',
            ],
          ),
          _buildSection(
            icon: Icons.lock_outline_rounded,
            title: 'Security and contact',
            items: [
              'App data is stored in the operating system app sandbox. The optional app lock controls access inside DhanPath; it does not encrypt the SQLite database.',
              'While app lock is on, DhanPath is hidden in the recent apps screen and screenshots are blocked. Repeated wrong PINs lock entry for increasing periods, up to one hour.',
              'Notifications are marked private: if your phone is set to hide sensitive notification content, amounts and payees are hidden on the lock screen.',
              'For privacy questions, contact the developer using the support contact shown on the app store listing.',
            ],
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildSection({
    required IconData icon,
    required String title,
    required List<String> items,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                color: sageTint,
                child: Icon(icon, color: heroGreen, size: 16),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: heroGreen,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('•  ', style: TextStyle(color: heroGreen)),
                  Expanded(
                    child: Text(
                      item,
                      style: const TextStyle(
                        fontSize: 12,
                        color: textMuted,
                        height: 1.4,
                      ),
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
