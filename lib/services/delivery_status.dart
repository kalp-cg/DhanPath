/// What Android reports about DhanPath's ability to capture payments and post
/// alerts. Mirrors DeliveryStatus.kt.
class DeliveryStatus {
  final bool notificationsEnabled;
  final List<String> blockedChannels;
  final bool smsGranted;
  final bool listenerGranted;
  final bool listenerRunning;
  final bool batteryUnrestricted;
  final bool backgroundRestricted;
  final bool needsAutostart;

  const DeliveryStatus({
    this.notificationsEnabled = true,
    this.blockedChannels = const [],
    this.smsGranted = true,
    this.listenerGranted = true,
    this.listenerRunning = true,
    this.batteryUnrestricted = true,
    this.backgroundRestricted = false,
    this.needsAutostart = false,
  });

  factory DeliveryStatus.fromMap(Map<String, dynamic> m) => DeliveryStatus(
    notificationsEnabled: m['notificationsEnabled'] == true,
    blockedChannels: (m['blockedChannels'] as List? ?? const []).cast<String>(),
    smsGranted: m['smsGranted'] == true,
    listenerGranted: m['listenerGranted'] == true,
    listenerRunning: m['listenerRunning'] == true,
    batteryUnrestricted: m['batteryUnrestricted'] == true,
    backgroundRestricted: m['backgroundRestricted'] == true,
    needsAutostart: m['needsAutostart'] == true,
  );

  /// Nothing can be shown at all.
  bool get alertsBlocked => !notificationsEnabled;
}
