import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/ipo_mandate_model.dart';
import '../services/database_helper.dart';
import '../services/sms_service.dart';
import 'package:provider/provider.dart';
import '../providers/transaction_provider.dart';

class IpoMandatesScreen extends StatelessWidget {
  const IpoMandatesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('IPO Mandates'),
          actions: [
            // Clear button to reset wrong data
            PopupMenuButton<String>(
              onSelected: (value) async {
                if (value == 'clear') {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Clear All IPO Data?'),
                      content: const Text(
                        'This will remove all IPO mandate records and rescan from SMS. '
                        'This fixes incorrect subscription data being shown as IPOs.\n\n'
                        'Continue?',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('Cancel'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(context, true),
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.red,
                          ),
                          child: const Text('Clear & Rescan'),
                        ),
                      ],
                    ),
                  );

                  if (confirmed == true && context.mounted) {
                    // Clear all IPO mandates
                    final db = await DatabaseHelper.instance.database;
                    await db.delete('ipo_mandates');

                    // Rescan SMS
                    showDialog(
                      context: context,
                      barrierDismissible: false,
                      builder: (context) => const AlertDialog(
                        content: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(),
                            SizedBox(height: 16),
                            Text('Rescanning SMS for IPO mandates...'),
                          ],
                        ),
                      ),
                    );

                    try {
                      final smsService = SmsService();
                      await smsService.scanInbox();

                      if (context.mounted) {
                        Navigator.pop(context); // Close dialog

                        // Force refresh - pop and push the screen
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const IpoMandatesScreen(),
                          ),
                        );

                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('IPO data cleared and rescanned!'),
                            backgroundColor: Colors.green,
                          ),
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Error: $e'),
                            backgroundColor: Colors.red,
                          ),
                        );
                      }
                    }
                  }
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'clear',
                  child: Row(
                    children: [
                      Icon(Icons.delete_sweep, color: Colors.red),
                      SizedBox(width: 8),
                      Text('Clear All & Rescan'),
                    ],
                  ),
                ),
              ],
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Active'),
              Tab(text: 'Revoked'),
              Tab(text: 'All'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _IpoMandatesList(statusFilter: 'ACTIVE'),
            _IpoMandatesList(statusFilter: 'REVOKED'),
            _IpoMandatesList(statusFilter: null),
          ],
        ),
      ),
    );
  }
}

class _IpoMandatesList extends StatefulWidget {
  final String? statusFilter;

  const _IpoMandatesList({this.statusFilter});

  @override
  State<_IpoMandatesList> createState() => _IpoMandatesListState();
}

class _IpoMandatesListState extends State<_IpoMandatesList> {
  List<IpoMandate> _mandates = [];
  bool _isLoading = true;
  double _totalBlocked = 0;

  @override
  void initState() {
    super.initState();
    _loadMandates();
  }

  Future<void> _loadMandates() async {
    setState(() => _isLoading = true);

    final db = await DatabaseHelper.instance.database;
    final query = widget.statusFilter != null
        ? 'SELECT * FROM ipo_mandates WHERE status = ? AND is_deleted = 0 ORDER BY applied_date DESC'
        : 'SELECT * FROM ipo_mandates WHERE is_deleted = 0 ORDER BY applied_date DESC';

    final result = widget.statusFilter != null
        ? await db.rawQuery(query, [widget.statusFilter])
        : await db.rawQuery(query);

    final mandates = result.map((map) => IpoMandate.fromMap(map)).toList();

    double totalBlocked = 0;
    for (var mandate in mandates) {
      totalBlocked += mandate.blockedAmount;
    }

    setState(() {
      _mandates = mandates;
      _totalBlocked = totalBlocked;
      _isLoading = false;
    });
  }

  Widget _buildInfoItem(String number, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                number,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 14, color: Colors.grey[700]),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Center(child: CircularProgressIndicator());
    }

    if (_mandates.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Large icon
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.receipt_long,
                  size: 80,
                  color: Colors.orange.shade700,
                ),
              ),

              const SizedBox(height: 24),

              // Title
              Text(
                widget.statusFilter == 'ACTIVE'
                    ? 'No Active Mandates'
                    : widget.statusFilter == 'REVOKED'
                    ? 'No Revoked Mandates'
                    : 'No IPO Mandates Yet',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[800],
                ),
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 12),

              // Description
              Text(
                widget.statusFilter == null
                    ? 'Your father\'s IPO applications will appear here automatically when we scan SMS messages'
                    : widget.statusFilter == 'ACTIVE'
                    ? 'No money is currently blocked in IPO applications'
                    : 'No IPO mandates have been revoked yet',
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey[600],
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),

              if (widget.statusFilter == null) ...[
                const SizedBox(height: 32),

                // Info card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Theme.of(
                        context,
                      ).colorScheme.primary.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'How it works:',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _buildInfoItem('1', 'Apply for IPO from bank/broker'),
                      _buildInfoItem('2', 'Bank sends mandate SMS'),
                      _buildInfoItem('3', 'App automatically tracks it here'),
                      _buildInfoItem('4', 'See blocked amount & status'),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Scan button
                ElevatedButton.icon(
                  onPressed: () async {
                    // Show scanning dialog
                    showDialog(
                      context: context,
                      barrierDismissible: false,
                      builder: (context) => AlertDialog(
                        content: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(),
                            SizedBox(height: 16),
                            Text('Scanning SMS for IPO mandates...'),
                          ],
                        ),
                      ),
                    );

                    try {
                      final smsService = SmsService();
                      int count = await smsService.scanInbox();

                      if (mounted) {
                        Navigator.pop(context); // Close dialog

                        // Reload mandates
                        await _loadMandates();

                        // Also refresh main transactions
                        Provider.of<TransactionProvider>(
                          context,
                          listen: false,
                        ).loadTransactions();

                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Scanned inbox! Found $count transactions',
                            ),
                            backgroundColor: Colors.green,
                          ),
                        );
                      }
                    } catch (e) {
                      if (mounted) {
                        Navigator.pop(context); // Close dialog
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Error: ${e.toString()}'),
                            backgroundColor: Colors.red,
                          ),
                        );
                      }
                    }
                  },
                  icon: Icon(Icons.sync, size: 24),
                  label: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 8,
                    ),
                    child: Text('Scan SMS Now', style: TextStyle(fontSize: 18)),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange.shade600,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        // Summary card
        if (widget.statusFilter == 'ACTIVE' && _totalBlocked > 0)
          Container(
            margin: EdgeInsets.all(16),
            padding: EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange.shade200),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Total Blocked Amount',
                      style: TextStyle(fontSize: 14, color: Colors.grey[700]),
                    ),
                    SizedBox(height: 4),
                    Text(
                      '₹${NumberFormat('#,##,##0.00').format(_totalBlocked)}',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.orange.shade700,
                      ),
                    ),
                  ],
                ),
                Icon(Icons.lock, size: 40, color: Colors.orange.shade700),
              ],
            ),
          ),

        // List
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadMandates,
            child: ListView.builder(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              itemCount: _mandates.length,
              itemBuilder: (context, index) {
                final mandate = _mandates[index];
                return _MandateCard(
                  mandate: mandate,
                  onTap: () => _showMandateDetails(context, mandate),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  void _showMandateDetails(BuildContext context, IpoMandate mandate) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _MandateDetailsSheet(mandate: mandate),
    );
  }
}

class _MandateCard extends StatelessWidget {
  final IpoMandate mandate;
  final VoidCallback onTap;

  const _MandateCard({required this.mandate, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final statusColor = mandate.status == 'ACTIVE'
        ? Colors.orange
        : mandate.status == 'REVOKED'
        ? Colors.grey
        : Colors.green;

    final statusIcon = mandate.status == 'ACTIVE'
        ? Icons.lock
        : mandate.status == 'REVOKED'
        ? Icons.lock_open
        : Icons.check_circle;

    return Card(
      margin: EdgeInsets.only(bottom: 12),
      elevation: 2,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Company name and status
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      mandate.companyName,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  SizedBox(width: 8),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: statusColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: statusColor),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(statusIcon, size: 14, color: statusColor),
                        SizedBox(width: 4),
                        Text(
                          mandate.status,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: statusColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              SizedBox(height: 12),

              // Amount
              Text(
                '₹${NumberFormat('#,##,##0.00').format(mandate.amount)}',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: mandate.status == 'ACTIVE'
                      ? Colors.orange.shade700
                      : Colors.grey[600],
                ),
              ),

              SizedBox(height: 8),

              // Date and bank info
              Row(
                children: [
                  Icon(Icons.calendar_today, size: 14, color: Colors.grey[600]),
                  SizedBox(width: 4),
                  Text(
                    DateFormat('dd MMM yyyy').format(mandate.appliedDate),
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                  if (mandate.revokedDate != null) ...[
                    SizedBox(width: 12),
                    Icon(
                      Icons.arrow_forward,
                      size: 12,
                      color: Colors.grey[600],
                    ),
                    SizedBox(width: 4),
                    Text(
                      DateFormat('dd MMM yyyy').format(mandate.revokedDate!),
                      style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                    ),
                  ],
                ],
              ),

              if (mandate.bankName.isNotEmpty) ...[
                SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      Icons.account_balance,
                      size: 14,
                      color: Colors.grey[600],
                    ),
                    SizedBox(width: 4),
                    Text(
                      mandate.bankName,
                      style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                    ),
                    if (mandate.accountNumber != null &&
                        mandate.accountNumber!.isNotEmpty) ...[
                      Text(
                        ' • ${mandate.accountNumber}',
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MandateDetailsSheet extends StatelessWidget {
  final IpoMandate mandate;

  const _MandateDetailsSheet({required this.mandate});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  mandate.companyName,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                icon: Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),

          SizedBox(height: 24),

          // Amount
          _DetailRow(
            icon: Icons.currency_rupee,
            label: 'Amount',
            value: '₹${NumberFormat('#,##,##0.00').format(mandate.amount)}',
          ),

          SizedBox(height: 16),

          // Status
          _DetailRow(
            icon: mandate.status == 'ACTIVE' ? Icons.lock : Icons.lock_open,
            label: 'Status',
            value: mandate.status,
            valueColor: mandate.status == 'ACTIVE'
                ? Colors.orange
                : Colors.grey,
          ),

          SizedBox(height: 16),

          // Applied Date
          _DetailRow(
            icon: Icons.calendar_today,
            label: 'Applied Date',
            value: DateFormat(
              'dd MMMM yyyy, hh:mm a',
            ).format(mandate.appliedDate),
          ),

          if (mandate.revokedDate != null) ...[
            SizedBox(height: 16),
            _DetailRow(
              icon: Icons.event_available,
              label: 'Revoked Date',
              value: DateFormat(
                'dd MMMM yyyy, hh:mm a',
              ).format(mandate.revokedDate!),
            ),
          ],

          if (mandate.bankName.isNotEmpty) ...[
            SizedBox(height: 16),
            _DetailRow(
              icon: Icons.account_balance,
              label: 'Bank',
              value: mandate.bankName,
            ),
          ],

          if (mandate.accountNumber != null &&
              mandate.accountNumber!.isNotEmpty) ...[
            SizedBox(height: 16),
            _DetailRow(
              icon: Icons.account_box,
              label: 'Account',
              value: mandate.accountNumber!,
            ),
          ],

          if (mandate.upiId != null && mandate.upiId!.isNotEmpty) ...[
            SizedBox(height: 16),
            _DetailRow(
              icon: Icons.payment,
              label: 'UPI ID',
              value: mandate.upiId!,
            ),
          ],

          // SMS body
          if (mandate.smsBody != null && mandate.smsBody!.isNotEmpty) ...[
            SizedBox(height: 24),
            Divider(),
            SizedBox(height: 16),
            Text(
              'Original SMS',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.grey[700],
              ),
            ),
            SizedBox(height: 8),
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                mandate.smsBody!,
                style: TextStyle(fontSize: 12, color: Colors.grey[800]),
              ),
            ),
          ],

          SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;

  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: Colors.grey[600]),
        SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
              SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: valueColor ?? Colors.black87,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
