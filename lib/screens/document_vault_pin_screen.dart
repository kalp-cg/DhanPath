import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/document_vault_service.dart';

class DocumentVaultPinScreen extends StatefulWidget {
  final bool isSetup; // true = setting up PIN, false = verifying PIN

  const DocumentVaultPinScreen({super.key, required this.isSetup});

  @override
  State<DocumentVaultPinScreen> createState() => _DocumentVaultPinScreenState();
}

class _DocumentVaultPinScreenState extends State<DocumentVaultPinScreen> {
  final _vaultService = DocumentVaultService.instance;
  String _pin = '';
  String _confirmPin = '';
  bool _isConfirming = false;
  String _errorMessage = '';

  // Security question flow
  bool _showSecuritySetup = false; // After PIN setup, ask security Q
  bool _showForgotFlow = false; // Forgot PIN recovery
  bool _showNewPinAfterReset = false; // Set new PIN after recovery
  final _answerController = TextEditingController();
  final _newPinFromReset = TextEditingController();

  @override
  void dispose() {
    _answerController.dispose();
    _newPinFromReset.dispose();
    super.dispose();
  }

  void _onNumberPress(String number) {
    HapticFeedback.lightImpact();
    setState(() {
      _errorMessage = '';

      if (_showNewPinAfterReset) {
        // Setting new PIN after recovery
        if (!_isConfirming) {
          if (_pin.length < 4) {
            _pin += number;
            if (_pin.length == 4) {
              Future.delayed(const Duration(milliseconds: 200), () {
                setState(() => _isConfirming = true);
              });
            }
          }
        } else {
          if (_confirmPin.length < 4) {
            _confirmPin += number;
            if (_confirmPin.length == 4) {
              _saveResetPin();
            }
          }
        }
        return;
      }

      if (widget.isSetup) {
        if (!_isConfirming) {
          if (_pin.length < 4) {
            _pin += number;
            if (_pin.length == 4) {
              Future.delayed(const Duration(milliseconds: 200), () {
                setState(() => _isConfirming = true);
              });
            }
          }
        } else {
          if (_confirmPin.length < 4) {
            _confirmPin += number;
            if (_confirmPin.length == 4) {
              _verifySetup();
            }
          }
        }
      } else {
        if (_pin.length < 4) {
          _pin += number;
          if (_pin.length == 4) {
            _verifyPin();
          }
        }
      }
    });
  }

  void _onBackspace() {
    HapticFeedback.lightImpact();
    setState(() {
      _errorMessage = '';
      if ((_isConfirming) || (_showNewPinAfterReset && _isConfirming)) {
        if (_confirmPin.isNotEmpty) {
          _confirmPin = _confirmPin.substring(0, _confirmPin.length - 1);
        }
      } else {
        if (_pin.isNotEmpty) {
          _pin = _pin.substring(0, _pin.length - 1);
        }
      }
    });
  }

  Future<void> _verifySetup() async {
    if (_pin == _confirmPin) {
      await _vaultService.setupVaultPin(_pin);
      // Now ask security question
      setState(() {
        _showSecuritySetup = true;
      });
    } else {
      setState(() {
        _errorMessage = 'PINs do not match. Try again.';
        _pin = '';
        _confirmPin = '';
        _isConfirming = false;
      });
    }
  }

  Future<void> _saveSecurityAnswer() async {
    final answer = _answerController.text.trim();
    if (answer.isEmpty) {
      setState(() => _errorMessage = 'Please enter your answer');
      return;
    }
    await _vaultService.saveSecurityAnswer(answer);
    if (mounted) {
      Navigator.pop(context, true);
    }
  }

  Future<void> _verifyPin() async {
    final isValid = await _vaultService.verifyPin(_pin);
    if (isValid) {
      if (mounted) {
        Navigator.pop(context, true);
      }
    } else {
      setState(() {
        _errorMessage = 'Incorrect PIN';
        _pin = '';
      });
    }
  }

  Future<void> _verifySecurityAndReset() async {
    final answer = _answerController.text.trim();
    if (answer.isEmpty) {
      setState(() => _errorMessage = 'Please enter your answer');
      return;
    }
    final correct = await _vaultService.verifySecurityAnswer(answer);
    if (correct) {
      setState(() {
        _showForgotFlow = false;
        _showNewPinAfterReset = true;
        _pin = '';
        _confirmPin = '';
        _isConfirming = false;
        _errorMessage = '';
        _answerController.clear();
      });
    } else {
      setState(() {
        _errorMessage = 'Wrong answer. Try again.';
      });
    }
  }

  Future<void> _saveResetPin() async {
    if (_pin == _confirmPin) {
      await _vaultService.resetPin(_pin);
      if (mounted) {
        Navigator.pop(context, true);
      }
    } else {
      setState(() {
        _errorMessage = 'PINs do not match. Try again.';
        _pin = '';
        _confirmPin = '';
        _isConfirming = false;
      });
    }
  }

  void _showForgotPinFlow() async {
    final hasQ = await _vaultService.hasSecurityQuestion();
    if (!hasQ) {
      setState(() {
        _errorMessage = 'No security question set. Cannot recover PIN.';
      });
      return;
    }
    setState(() {
      _showForgotFlow = true;
      _errorMessage = '';
      _answerController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Security question setup after PIN created
    if (_showSecuritySetup) {
      return _buildSecuritySetupScreen(cs, isDark);
    }

    // Forgot PIN recovery flow
    if (_showForgotFlow) {
      return _buildForgotPinScreen(cs, isDark);
    }

    final currentPin = (_isConfirming) ? _confirmPin : _pin;

    String title;
    String subtitle;

    if (_showNewPinAfterReset) {
      title = _isConfirming ? 'Confirm New PIN' : 'Set New PIN';
      subtitle = _isConfirming
          ? 'Enter new PIN again'
          : 'Choose a new 4-digit PIN';
    } else if (widget.isSetup) {
      title = _isConfirming ? 'Confirm PIN' : 'Set up PIN';
      subtitle = _isConfirming
          ? 'Enter PIN again to confirm'
          : 'Enter a 4-digit PIN';
    } else {
      title = 'Enter PIN';
      subtitle = 'Unlock document vault';
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context, false),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 32),

            // Lock icon
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: cs.primary.withOpacity(0.1),
              ),
              child: Icon(
                widget.isSetup || _showNewPinAfterReset
                    ? Icons.lock_outline_rounded
                    : Icons.lock_rounded,
                size: 48,
                color: cs.primary,
              ),
            ),

            const SizedBox(height: 20),

            Text(
              title,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),

            const SizedBox(height: 6),

            Text(
              subtitle,
              style: TextStyle(
                fontSize: 14,
                color: cs.onSurface.withOpacity(0.5),
              ),
            ),

            const SizedBox(height: 36),

            // PIN dots
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(4, (index) {
                final filled = currentPin.length > index;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutBack,
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  width: filled ? 20 : 14,
                  height: filled ? 20 : 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: filled ? cs.primary : Colors.transparent,
                    border: Border.all(
                      color: filled
                          ? cs.primary
                          : isDark
                          ? Colors.white.withOpacity(0.2)
                          : Colors.grey.shade400,
                      width: filled ? 2 : 1.5,
                    ),
                  ),
                );
              }),
            ),

            const SizedBox(height: 16),

            // Error message
            if (_errorMessage.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  _errorMessage,
                  style: TextStyle(color: cs.error, fontSize: 14),
                  textAlign: TextAlign.center,
                ),
              ),

            // Forgot PIN button
            if (!widget.isSetup && !_showNewPinAfterReset) ...[
              const SizedBox(height: 12),
              TextButton(
                onPressed: _showForgotPinFlow,
                child: Text(
                  'Forgot PIN?',
                  style: TextStyle(
                    color: cs.primary,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
            ],

            const Spacer(),

            // Number pad
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Column(
                children: [
                  _buildNumberRow(['1', '2', '3'], cs, isDark),
                  const SizedBox(height: 14),
                  _buildNumberRow(['4', '5', '6'], cs, isDark),
                  const SizedBox(height: 14),
                  _buildNumberRow(['7', '8', '9'], cs, isDark),
                  const SizedBox(height: 14),
                  _buildNumberRow(['', '0', 'back'], cs, isDark),
                ],
              ),
            ),

            const SizedBox(height: 36),
          ],
        ),
      ),
    );
  }

  // ─── Security Question Setup Screen ───
  Widget _buildSecuritySetupScreen(ColorScheme cs, bool isDark) {
    return PopScope(
      canPop: false, // Prevent back button — security question is required
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          automaticallyImplyLeading: false, // No back button
          title: Text(
            'Security Question',
            style: TextStyle(fontWeight: FontWeight.w700, color: cs.onSurface),
          ),
          centerTitle: true,
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              children: [
                const SizedBox(height: 32),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: cs.secondary.withOpacity(0.1),
                  ),
                  child: Icon(
                    Icons.pets_rounded,
                    size: 48,
                    color: cs.secondary,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Set a Recovery Question',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'If you forget your PIN, you can reset it\nby answering this question.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: cs.onSurface.withOpacity(0.5),
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 32),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withOpacity(0.05)
                        : cs.primary.withOpacity(0.04),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withOpacity(0.1)
                          : cs.primary.withOpacity(0.1),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.help_outline_rounded,
                        size: 20,
                        color: cs.primary,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'What is your favourite animal?',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _answerController,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Your answer...',
                    hintStyle: TextStyle(
                      color: cs.onSurface.withOpacity(0.3),
                      fontWeight: FontWeight.w400,
                    ),
                    filled: true,
                    fillColor: isDark
                        ? Colors.white.withOpacity(0.05)
                        : cs.primary.withOpacity(0.04),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: cs.primary, width: 1.5),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    prefixIcon: Icon(
                      Icons.pets_rounded,
                      color: cs.primary.withOpacity(0.6),
                    ),
                  ),
                ),
                if (_errorMessage.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    _errorMessage,
                    style: TextStyle(color: cs.error, fontSize: 14),
                  ),
                ],
                const Spacer(),
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: FilledButton(
                    onPressed: _saveSecurityAnswer,
                    style: FilledButton.styleFrom(
                      backgroundColor: cs.primary,
                      foregroundColor: cs.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: const Text(
                      'Save & Continue',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─── Forgot PIN Recovery Screen ───
  Widget _buildForgotPinScreen(ColorScheme cs, bool isDark) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () {
            setState(() {
              _showForgotFlow = false;
              _errorMessage = '';
              _pin = '';
            });
          },
        ),
        title: Text(
          'Recover PIN',
          style: TextStyle(fontWeight: FontWeight.w700, color: cs.onSurface),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            children: [
              const SizedBox(height: 32),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: cs.error.withOpacity(0.1),
                ),
                child: Icon(
                  Icons.lock_reset_rounded,
                  size: 48,
                  color: cs.error,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Answer Security Question',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Answer correctly to reset your PIN',
                style: TextStyle(
                  fontSize: 14,
                  color: cs.onSurface.withOpacity(0.5),
                ),
              ),
              const SizedBox(height: 32),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withOpacity(0.05)
                      : cs.primary.withOpacity(0.04),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withOpacity(0.1)
                        : cs.primary.withOpacity(0.1),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.help_outline_rounded,
                      size: 20,
                      color: cs.primary,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'What is your favourite animal?',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _answerController,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurface,
                ),
                decoration: InputDecoration(
                  hintText: 'Your answer...',
                  hintStyle: TextStyle(
                    color: cs.onSurface.withOpacity(0.3),
                    fontWeight: FontWeight.w400,
                  ),
                  filled: true,
                  fillColor: isDark
                      ? Colors.white.withOpacity(0.05)
                      : cs.primary.withOpacity(0.04),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: cs.primary, width: 1.5),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                  prefixIcon: Icon(
                    Icons.pets_rounded,
                    color: cs.primary.withOpacity(0.6),
                  ),
                ),
              ),
              if (_errorMessage.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  _errorMessage,
                  style: TextStyle(color: cs.error, fontSize: 14),
                ),
              ],
              const Spacer(),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: FilledButton(
                  onPressed: _verifySecurityAndReset,
                  style: FilledButton.styleFrom(
                    backgroundColor: cs.primary,
                    foregroundColor: cs.onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text(
                    'Verify & Reset PIN',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNumberRow(List<String> numbers, ColorScheme cs, bool isDark) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: numbers.map((num) {
        if (num.isEmpty) {
          return const SizedBox(width: 72, height: 72);
        }

        if (num == 'back') {
          return Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: _onBackspace,
              borderRadius: BorderRadius.circular(36),
              splashColor: cs.primary.withOpacity(0.1),
              highlightColor: cs.primary.withOpacity(0.05),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isDark
                      ? Colors.white.withOpacity(0.06)
                      : Colors.grey.shade100,
                ),
                child: Icon(
                  Icons.backspace_outlined,
                  color: cs.onSurface.withOpacity(0.5),
                  size: 22,
                ),
              ),
            ),
          );
        }

        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _onNumberPress(num),
            borderRadius: BorderRadius.circular(36),
            splashColor: cs.primary.withOpacity(0.15),
            highlightColor: cs.primary.withOpacity(0.08),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDark
                    ? Colors.white.withOpacity(0.06)
                    : Colors.grey.shade100,
              ),
              child: Center(
                child: Text(
                  num,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w500,
                    color: cs.onSurface,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
