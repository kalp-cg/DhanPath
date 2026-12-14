import 'package:flutter/material.dart';

import '../services/delivery_status.dart';

/// Lists what Android needs to allow before alerts can arrive. Each row that
/// is not in order opens the setting that fixes it.
class DeliveryCheckCard extends StatelessWidget {
  final DeliveryStatus status;
  final VoidCallback onFixNotifications;
  final VoidCallback onFixSms;
  final VoidCallback onFixListener;
  final VoidCallback onFixBattery;
  final VoidCallback onOpenAutostart;

  const DeliveryCheckCard({
    super.key,
    required this.status,
    required this.onFixNotifications,
    required this.onFixSms,
    required this.onFixListener,
    required this.onFixBattery,
    required this.onOpenAutostart,
  });

  static const _card = Color(0xFFFBFAF6);
  static const _green = Color(0xFF14532D);
  static const _saffron = Color(0xFFD97706);
  static const _ink = Color(0xFF1C1917);
  static const _muted = Color(0xFF66605B);
  static const _border = Color(0xFFD9D3C5);

  @override
  Widget build(BuildContext context) {
    final s = status;
    final rows = <Widget>[
      _row(
        ok: s.notificationsEnabled && s.blockedChannels.isEmpty,
        title: 'Show notifications',
        good: 'Allowed',
        bad: s.notificationsEnabled
            ? 'Turned off in Android: ${s.blockedChannels.join(', ')}'
            : 'Blocked by Android. No alert can appear',
        onFix: onFixNotifications,
      ),
      _row(
        ok: s.smsGranted,
        title: 'Read bank SMS',
        good: 'Allowed',
        bad: 'Not allowed. Bank SMS are not recorded',
        onFix: onFixSms,
      ),
      _row(
        ok: s.listenerGranted && s.listenerRunning,
        title: 'Read payment app alerts',
        good: 'Allowed',
        bad: s.listenerGranted
            ? 'Stopped by Android. Switch access off and on again'
            : 'Not allowed. UPI payments that send no SMS are missed',
        onFix: onFixListener,
      ),
      _row(
        ok: s.batteryUnrestricted && !s.backgroundRestricted,
        title: 'Run in the background',
        good: 'Unrestricted',
        bad: s.backgroundRestricted
            ? 'Restricted. Nothing is recorded while the app is closed'
            : 'Set battery use to Unrestricted so alerts are not delayed',
        onFix: onFixBattery,
      ),
      if (s.needsAutostart)
        _row(
          // Android offers no way to read this switch.
          ok: null,
          title: 'Autostart',
          good: '',
          bad: 'This phone has its own switch. Make sure DhanPath is on',
          onFix: onOpenAutostart,
        ),
    ];
    return Container(
      decoration: BoxDecoration(
        color: _card,
        border: Border.all(color: _border),
      ),
      child: Column(
        children: [
          for (final (i, row) in rows.indexed) ...[
            if (i > 0) const Divider(height: 1, color: _border),
            row,
          ],
        ],
      ),
    );
  }

  Widget _row({
    required bool? ok,
    required String title,
    required String good,
    required String bad,
    required VoidCallback onFix,
  }) {
    final done = ok == true;
    return InkWell(
      onTap: done ? null : onFix,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(
              switch (ok) {
                true => Icons.check_circle_outline_rounded,
                false => Icons.error_outline_rounded,
                null => Icons.help_outline_rounded,
              },
              size: 20,
              color: switch (ok) {
                true => _green,
                false => _saffron,
                null => _muted,
              },
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    done ? good : bad,
                    style: const TextStyle(fontSize: 12.5, color: _muted),
                  ),
                ],
              ),
            ),
            if (!done)
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Text(
                  ok == null ? 'CHECK' : 'FIX',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: _green,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
