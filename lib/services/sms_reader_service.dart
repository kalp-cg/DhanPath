import 'package:telephony/telephony.dart' as tel;
import 'package:permission_handler/permission_handler.dart';
import '../core/sms_transaction_processor.dart';
import '../core/di/service_locator.dart';

/// SMS Reader Service
/// Handles SMS permission, reading, and processing
class SmsReaderService {
  final tel.Telephony _telephony = tel.Telephony.instance;
  final SmsTransactionProcessor _processor =
      serviceLocator.smsTransactionProcessor;

  static final SmsReaderService _instance = SmsReaderService._internal();
  factory SmsReaderService() => _instance;
  SmsReaderService._internal();

  /// Request SMS permissions
  Future<bool> requestSmsPermission() async {
    // Check if already granted
    final status = await Permission.sms.status;
    if (status.isGranted) {
      return true;
    }

    // Request permission
    final result = await Permission.sms.request();
    return result.isGranted;
  }

  /// Check if SMS permission is granted
  Future<bool> hasSmsPermission() async {
    return await Permission.sms.isGranted;
  }

  /// Read all SMS messages
  Future<List<SmsMessageData>> readAllSms() async {
    final hasPermission = await hasSmsPermission();
    if (!hasPermission) {
      throw Exception('SMS permission not granted');
    }

    try {
      final messages = await _telephony.getInboxSms(
        columns: [
          tel.SmsColumn.ADDRESS,
          tel.SmsColumn.BODY,
          tel.SmsColumn.DATE,
        ],
        sortOrder: [tel.OrderBy(tel.SmsColumn.DATE, sort: tel.Sort.DESC)],
      );

      return messages.map((msg) {
        return SmsMessageData(
          sender: msg.address ?? 'Unknown',
          body: msg.body ?? '',
          timestamp: msg.date ?? DateTime.now().millisecondsSinceEpoch,
        );
      }).toList();
    } catch (e) {
      throw Exception('Failed to read SMS: $e');
    }
  }

  /// Read SMS from specific date onwards
  Future<List<SmsMessageData>> readSmsFromDate(DateTime fromDate) async {
    final allMessages = await readAllSms();
    final fromTimestamp = fromDate.millisecondsSinceEpoch;

    return allMessages.where((msg) => msg.timestamp >= fromTimestamp).toList();
  }

  /// Scan and process all SMS messages
  Future<BatchProcessingResult> scanAndProcessAllSms({
    Function(int processed, int total)? onProgress,
  }) async {
    final messages = await readAllSms();

    return await _processor.processBatch(
      messages: messages,
      onProgress: onProgress,
    );
  }

  /// Scan and process recent SMS (last N days)
  Future<BatchProcessingResult> scanRecentSms({
    int days = 90,
    Function(int processed, int total)? onProgress,
  }) async {
    final fromDate = DateTime.now().subtract(Duration(days: days));
    final messages = await readSmsFromDate(fromDate);

    return await _processor.processBatch(
      messages: messages,
      onProgress: onProgress,
    );
  }

  /// Process a single SMS message
  Future<ProcessingResult> processSingleSms({
    required String sender,
    required String body,
    required int timestamp,
  }) async {
    return await _processor.processSms(
      sender: sender,
      body: body,
      timestamp: timestamp,
    );
  }

  /// Get processing statistics
  Future<ProcessingStats> getProcessingStats() async {
    return await _processor.getStats();
  }

  /// Check if sender is from a known bank
  bool isKnownBankSender(String sender) {
    final supportedBanks = ['HDFCBK', 'SBIINB', 'ICICIB', 'AXISBK', 'KOTAKB'];
    final upperSender = sender.toUpperCase();
    return supportedBanks.any((bank) => upperSender.contains(bank));
  }
}

/// Global instance
final smsReaderService = SmsReaderService();
