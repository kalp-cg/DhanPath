import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'dart:io';
import '../services/document_vault_service.dart';
import 'document_vault_pin_screen.dart';
import 'document_viewer_screen.dart';
import 'settings_screen.dart';

class DocumentVaultScreen extends StatefulWidget {
  const DocumentVaultScreen({super.key});

  @override
  State<DocumentVaultScreen> createState() => _DocumentVaultScreenState();
}

class _DocumentVaultScreenState extends State<DocumentVaultScreen>
    with AutomaticKeepAliveClientMixin {
  final _vaultService = DocumentVaultService.instance;
  // Static flag survives tab switches — once unlocked, stays unlocked this session
  static bool _isUnlocked = false;
  bool _isLoading = true;
  bool _isVaultSetup = false;
  List<VaultDocument> _documents = [];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _checkVaultStatus();
  }

  Future<void> _checkVaultStatus() async {
    final isSetup = await _vaultService.isVaultSetup();
    if (mounted) {
      setState(() {
        _isVaultSetup = isSetup;
        _isLoading = false;
      });
    }

    // If already unlocked from earlier in this session, load docs
    if (_isUnlocked && isSetup) {
      await _loadDocuments();
    }
  }

  Future<void> _unlockVault() async {
    final isSetup = await _vaultService.isVaultSetup();

    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DocumentVaultPinScreen(isSetup: !isSetup),
      ),
    );

    if (result == true) {
      setState(() {
        _isUnlocked = true;
        _isVaultSetup = true;
      });
      await _loadDocuments();
    } else {
      // Even if the user dismissed the screen (e.g. back during security question),
      // the PIN may already have been saved. Re-check setup state so the UI
      // correctly shows "Unlock Vault" instead of "Set Up Vault" next time.
      final nowSetup = await _vaultService.isVaultSetup();
      if (nowSetup != _isVaultSetup && mounted) {
        setState(() => _isVaultSetup = nowSetup);
      }
    }
  }

  Future<void> _loadDocuments() async {
    final docs = await _vaultService.getAllDocuments();
    setState(() => _documents = docs);
  }

  Future<void> _addDocument() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'doc', 'docx'],
      allowMultiple: false,
    );

    if (result != null && result.files.single.path != null) {
      final file = File(result.files.single.path!);
      final fileName = result.files.single.name;

      try {
        await _vaultService.saveDocument(file, fileName);
        await _loadDocuments();

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Document added to vault')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Error: $e')));
        }
      }
    }
  }

  Future<void> _deleteDocument(VaultDocument doc) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Document'),
        content: Text('Delete "${doc.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _vaultService.deleteDocument(doc.path);
      await _loadDocuments();

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Document deleted')));
      }
    }
  }

  void _openDocument(VaultDocument doc) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DocumentViewerScreen(document: doc),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required by AutomaticKeepAliveClientMixin

    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (!_isUnlocked) {
      final cs = Theme.of(context).colorScheme;
      final theme = Theme.of(context);
      final isDark = theme.brightness == Brightness.dark;
      return Scaffold(
        appBar: AppBar(
          backgroundColor: theme.scaffoldBackgroundColor,
          elevation: 0,
          title: Text(
            'Document Vault',
            style: theme.appBarTheme.titleTextStyle,
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.settings_outlined),
              tooltip: 'Settings',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SettingsScreen()),
              ),
            ),
          ],
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Lock icon with subtle animation
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: cs.primary.withOpacity(isDark ? 0.15 : 0.08),
                  ),
                  child: Icon(
                    Icons.lock_outline_rounded,
                    size: 64,
                    color: cs.primary,
                  ),
                ),
                const SizedBox(height: 28),
                Text(
                  'Document Vault',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: cs.onSurface,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Secure storage for personal documents',
                  style: TextStyle(
                    fontSize: 15,
                    color: cs.onSurface.withOpacity(0.5),
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 36),
                // Polished unlock button
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: FilledButton.icon(
                    onPressed: _unlockVault,
                    icon: Icon(
                      _isVaultSetup
                          ? Icons.lock_open_rounded
                          : Icons.add_rounded,
                      size: 20,
                    ),
                    label: Text(
                      _isVaultSetup ? 'Unlock Vault' : 'Set Up Vault',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: cs.primary,
                      foregroundColor: cs.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 0,
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                // Privacy features card
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withOpacity(0.04)
                        : cs.primary.withOpacity(0.04),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withOpacity(0.06)
                          : cs.primary.withOpacity(0.08),
                    ),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.verified_user_rounded,
                            color: cs.primary,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Privacy Features',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: cs.onSurface.withOpacity(0.8),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _buildFeatureItem('PIN protected access'),
                      _buildFeatureItem('Forgot PIN recovery'),
                      _buildFeatureItem('Files hidden from phone'),
                      _buildFeatureItem('Stored locally only'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        title: Text(
          'Document Vault',
          style: Theme.of(context).appBarTheme.titleTextStyle,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.lock_outline),
            onPressed: () {
              setState(() => _isUnlocked = false);
            },
            tooltip: 'Lock Vault',
          ),
        ],
      ),
      body: _documents.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.folder_open,
                    size: 80,
                    color: Theme.of(context).colorScheme.outline,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'No documents yet',
                    style: TextStyle(
                      fontSize: 18,
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withOpacity(0.6),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Tap + to add documents',
                    style: TextStyle(
                      fontSize: 14,
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _documents.length,
              itemBuilder: (context, index) {
                final doc = _documents[index];
                return _buildDocumentCard(doc);
              },
            ),
      floatingActionButton: _isUnlocked
          ? FloatingActionButton(
              onPressed: _addDocument,
              child: const Icon(Icons.add),
            )
          : null,
    );
  }

  Widget _buildFeatureItem(String text) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(Icons.check_circle_rounded, color: cs.primary, size: 16),
          const SizedBox(width: 10),
          Text(
            text,
            style: TextStyle(
              fontSize: 13,
              color: cs.onSurface.withOpacity(0.65),
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDocumentCard(VaultDocument doc) {
    final icon = doc.isPdf
        ? Icons.picture_as_pdf
        : doc.isImage
        ? Icons.image
        : Icons.description;

    final iconColor = doc.isPdf
        ? Colors.red
        : doc.isImage
        ? Theme.of(context).colorScheme.primary
        : Colors.orange;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: iconColor.withOpacity(0.1),
          child: Icon(icon, color: iconColor),
        ),
        title: Text(
          doc.name,
          style: const TextStyle(fontWeight: FontWeight.w500),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '${_vaultService.formatFileSize(doc.size)} • '
          '${_formatDate(doc.addedDate)}',
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.outline,
          ),
        ),
        trailing: PopupMenuButton(
          icon: const Icon(Icons.more_vert),
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'open',
              child: Row(
                children: [
                  Icon(Icons.open_in_new, size: 20),
                  SizedBox(width: 12),
                  Text('Open'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'delete',
              child: Row(
                children: [
                  Icon(Icons.delete, size: 20, color: Colors.red),
                  SizedBox(width: 12),
                  Text('Delete', style: TextStyle(color: Colors.red)),
                ],
              ),
            ),
          ],
          onSelected: (value) {
            if (value == 'open') {
              _openDocument(doc);
            } else if (value == 'delete') {
              _deleteDocument(doc);
            }
          },
        ),
        onTap: () => _openDocument(doc),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);

    if (diff.inDays == 0) return 'Today';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays} days ago';

    return '${date.day}/${date.month}/${date.year}';
  }
}
