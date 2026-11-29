import 'package:flutter/material.dart';
import '../services/database_helper.dart';
import 'add_rule_screen.dart';
import 'add_transaction_screen.dart';

class UnrecognizedSmsScreen extends StatefulWidget {
  const UnrecognizedSmsScreen({super.key});

  @override
  State<UnrecognizedSmsScreen> createState() => _UnrecognizedSmsScreenState();
}

class _UnrecognizedSmsScreenState extends State<UnrecognizedSmsScreen> {
  List<Map<String, dynamic>> _messages = [];
  bool _isLoading = true;

  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);

  @override
  void initState() {
    super.initState();
    _loadMessages();
  }

  Future<void> _loadMessages() async {
    final db = await DatabaseHelper.instance.database;
    final list = await db.query(
      'unrecognized_sms',
      where: 'is_processed = 0',
      orderBy: 'received_at DESC',
    );
    if (mounted) {
      setState(() {
        _messages = list;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'Unrecognized SMS',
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
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: heroGreen),
            onPressed: _loadMessages,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: heroGreen))
          : _messages.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(Icons.mark_email_read_outlined, size: 54, color: textMuted),
                  SizedBox(height: 16),
                  Text(
                    'No unrecognized messages',
                    style: TextStyle(color: textMuted, fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final msg = _messages[index];
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: cardBg,
                    border: Border.all(color: borderColor, width: 1.0),
                  ),
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            msg['sender'] ?? 'Unknown',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: textDark,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            color: const Color(0xFFFEE2E2),
                            child: Text(
                              msg['reason'] ?? 'Failed parsing',
                              style: const TextStyle(
                                color: Color(0xFFDC2626),
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        msg['body'] ?? '',
                        style: const TextStyle(fontSize: 13, color: textDark, height: 1.4),
                      ),
                      const SizedBox(height: 14),
                      const Divider(color: borderColor, height: 1),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            child: const Text(
                              'IGNORE',
                              style: TextStyle(color: textMuted, fontWeight: FontWeight.w700, fontSize: 12),
                            ),
                            onPressed: () => _deleteMessage(msg['id']),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: borderColor),
                              shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            ),
                            child: const Text(
                              'ADD RULE',
                              style: TextStyle(color: heroGreen, fontWeight: FontWeight.w800, fontSize: 12),
                            ),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const AddRuleScreen(),
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: heroGreen,
                              foregroundColor: Colors.white,
                              shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            ),
                            child: const Text(
                              'ADD EXPENSE',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                            ),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => AddTransactionScreen(
                                    prefilledDescription: msg['body'] ?? '',
                                  ),
                                ),
                              ).then((_) {
                                _deleteMessage(msg['id']);
                              });
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  Future<void> _deleteMessage(int id) async {
    final db = await DatabaseHelper.instance.database;
    await db.delete('unrecognized_sms', where: 'id = ?', whereArgs: [id]);
    _loadMessages();
  }
}
