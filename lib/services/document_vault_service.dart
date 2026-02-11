import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';

class DocumentVaultService {
  static final DocumentVaultService instance = DocumentVaultService._init();
  final _secureStorage = const FlutterSecureStorage();

  DocumentVaultService._init();

  // Keys for secure storage
  static const String _pinKey = 'document_vault_pin';
  static const String _isSetupKey = 'document_vault_setup';
  static const String _securityAnswerKey = 'document_vault_security_answer';

  /// Check if vault PIN is set up
  Future<bool> isVaultSetup() async {
    final setup = await _secureStorage.read(key: _isSetupKey);
    return setup == 'true';
  }

  /// Set up vault with PIN
  Future<void> setupVaultPin(String pin) async {
    final hashedPin = _hashPin(pin);
    await _secureStorage.write(key: _pinKey, value: hashedPin);
    await _secureStorage.write(key: _isSetupKey, value: 'true');
  }

  /// Save security answer (favourite animal)
  Future<void> saveSecurityAnswer(String answer) async {
    final hashedAnswer = _hashPin(answer.trim().toLowerCase());
    await _secureStorage.write(key: _securityAnswerKey, value: hashedAnswer);
  }

  /// Verify security answer
  Future<bool> verifySecurityAnswer(String answer) async {
    final storedHash = await _secureStorage.read(key: _securityAnswerKey);
    if (storedHash == null) return false;
    return storedHash == _hashPin(answer.trim().toLowerCase());
  }

  /// Check if security question is set
  Future<bool> hasSecurityQuestion() async {
    final val = await _secureStorage.read(key: _securityAnswerKey);
    return val != null && val.isNotEmpty;
  }

  /// Reset PIN (after verifying security answer)
  Future<void> resetPin(String newPin) async {
    final hashedPin = _hashPin(newPin);
    await _secureStorage.write(key: _pinKey, value: hashedPin);
  }

  /// Verify PIN
  Future<bool> verifyPin(String pin) async {
    final storedHash = await _secureStorage.read(key: _pinKey);
    if (storedHash == null) return false;
    return storedHash == _hashPin(pin);
  }

  /// Change PIN
  Future<bool> changePin(String oldPin, String newPin) async {
    if (await verifyPin(oldPin)) {
      await setupVaultPin(newPin);
      return true;
    }
    return false;
  }

  /// Hash PIN using SHA256
  String _hashPin(String pin) {
    final bytes = utf8.encode(pin);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  /// Get vault directory
  Future<Directory> getVaultDirectory() async {
    final appDir = await getApplicationDocumentsDirectory();
    final vaultDir = Directory('${appDir.path}/secure_vault');
    if (!await vaultDir.exists()) {
      await vaultDir.create(recursive: true);
    }
    return vaultDir;
  }

  /// Save document to vault
  Future<String> saveDocument(File file, String documentName) async {
    final vaultDir = await getVaultDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final extension = file.path.split('.').last;
    final fileName = '${timestamp}_$documentName.$extension';
    final destPath = '${vaultDir.path}/$fileName';

    // Copy file to vault
    await file.copy(destPath);

    return destPath;
  }

  /// Get all documents in vault
  Future<List<VaultDocument>> getAllDocuments() async {
    final vaultDir = await getVaultDirectory();
    final files = vaultDir.listSync();

    final documents = <VaultDocument>[];
    for (var file in files) {
      if (file is File) {
        final stat = await file.stat();
        final fileName = file.path.split('/').last.split('\\').last;
        // Remove timestamp prefix
        final displayName = fileName.contains('_')
            ? fileName.substring(fileName.indexOf('_') + 1)
            : fileName;

        documents.add(
          VaultDocument(
            name: displayName,
            path: file.path,
            size: stat.size,
            addedDate: stat.modified,
          ),
        );
      }
    }

    // Sort by date (newest first)
    documents.sort((a, b) => b.addedDate.compareTo(a.addedDate));
    return documents;
  }

  /// Delete document
  Future<void> deleteDocument(String path) async {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }

  /// Get document file
  Future<File> getDocument(String path) async {
    return File(path);
  }

  /// Format file size
  String formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class VaultDocument {
  final String name;
  final String path;
  final int size;
  final DateTime addedDate;

  VaultDocument({
    required this.name,
    required this.path,
    required this.size,
    required this.addedDate,
  });

  String get extension => name.split('.').last.toLowerCase();

  bool get isPdf => extension == 'pdf';
  bool get isImage => ['jpg', 'jpeg', 'png', 'gif', 'webp'].contains(extension);
}
