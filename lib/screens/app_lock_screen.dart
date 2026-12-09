import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/secure_storage_service.dart';
import '../services/biometric_auth_service.dart';
import '../widgets/dhanpath_logo.dart';

class AppLockScreen extends StatefulWidget {
  final bool isSettingUp; // true = setting up PIN, false = verifying PIN
  final VoidCallback? onSuccess;

  const AppLockScreen({super.key, this.isSettingUp = false, this.onSuccess});

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  final SecureStorageService _secureStorage = SecureStorageService();
  final BiometricAuthService _biometricAuth = BiometricAuthService();

  String _pin = '';
  String _confirmPin = '';
  bool _isConfirming = false;
  bool _showError = false;
  String _errorMessage = '';
  bool _biometricAvailable = false;
  static const int _targetLength = 4;

  // Brute-force protection (persisted in secure storage)
  int _failedAttempts = 0;
  DateTime? _lockoutUntil;
  static const int _maxAttempts = SecureStorageService.freePinAttempts;

  bool get _isLockedOut =>
      _lockoutUntil != null && DateTime.now().isBefore(_lockoutUntil!);

  int get _lockoutSecondsLeft =>
      _isLockedOut ? _lockoutUntil!.difference(DateTime.now()).inSeconds : 0;

  @override
  void initState() {
    super.initState();
    _initBiometric();
    _loadLockout();
  }

  Future<void> _loadLockout() async {
    final failures = await _secureStorage.pinFailureCount();
    final until = await _secureStorage.pinLockoutUntil();
    if (!mounted) return;
    setState(() {
      _failedAttempts = failures;
      _lockoutUntil = until;
      if (until != null) {
        _showError = true;
        _errorMessage = 'Too many attempts. Wait $_lockoutSecondsLeft seconds.';
      }
    });
  }

  Future<void> _initBiometric() async {
    final available = await _biometricAuth.isBiometricAvailable();
    final enabled = await _secureStorage.isBiometricEnabled();
    if (mounted) {
      setState(() {
        _biometricAvailable = available && enabled;
      });
      if (!widget.isSettingUp && _biometricAvailable) {
        _tryBiometricAuth();
      }
    }
  }

  Future<void> _tryBiometricAuth() async {
    if (!_biometricAvailable) return;

    final authenticated = await _biometricAuth.authenticate(
      localizedReason: 'Unlock DhanPath',
    );

    if (authenticated && mounted) {
      await _secureStorage.clearPinFailures();
      if (!mounted) return;
      widget.onSuccess?.call();
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      }
    }
  }

  void _onNumberPressed(String number) {
    HapticFeedback.lightImpact();
    if (widget.isSettingUp) {
      _handleSetupPin(number);
    } else {
      _handleVerifyPin(number);
    }
  }

  void _handleSetupPin(String number) {
    setState(() {
      _showError = false;
      if (_isConfirming) {
        if (_confirmPin.length < _targetLength) {
          _confirmPin += number;
          if (_confirmPin.length == _targetLength) {
            _verifyAndSavePin();
          }
        }
      } else {
        if (_pin.length < _targetLength) {
          _pin += number;
          if (_pin.length == _targetLength) {
            _isConfirming = true;
          }
        }
      }
    });
  }

  void _handleVerifyPin(String number) {
    setState(() {
      _showError = false;
      if (_pin.length < _targetLength) {
        _pin += number;
        if (_pin.length == _targetLength) {
          _checkPin();
        }
      }
    });
  }

  Future<void> _verifyAndSavePin() async {
    if (_pin == _confirmPin) {
      await _secureStorage.setPin(_pin);
      await _secureStorage.setAppLockEnabled(true);
      if (mounted) {
        widget.onSuccess?.call();
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop(true);
        }
      }
    } else {
      setState(() {
        _showError = true;
        _errorMessage = 'PINs do not match. Try again.';
        _pin = '';
        _confirmPin = '';
        _isConfirming = false;
      });
    }
  }

  Future<void> _checkPin() async {
    if (_isLockedOut) {
      setState(() {
        _showError = true;
        _errorMessage = 'Too many attempts. Wait $_lockoutSecondsLeft seconds.';
        _pin = '';
      });
      return;
    }

    final isCorrect = await _secureStorage.verifyPin(_pin);
    if (isCorrect) {
      _failedAttempts = 0;
      _lockoutUntil = null;
      await _secureStorage.clearPinFailures();
      if (mounted) {
        widget.onSuccess?.call();
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop(true);
        }
      }
    } else {
      final until = await _secureStorage.recordPinFailure();
      _failedAttempts++;
      if (!mounted) return;
      if (until != null) {
        _lockoutUntil = until;
        setState(() {
          _showError = true;
          _errorMessage =
              'Too many failed attempts. Try again in $_lockoutSecondsLeft seconds.';
          _pin = '';
        });
      } else {
        setState(() {
          _showError = true;
          _errorMessage =
              'Incorrect PIN. ${_maxAttempts - _failedAttempts} attempts left.';
          _pin = '';
        });
      }
    }
  }

  void _onBackspace() {
    HapticFeedback.lightImpact();
    setState(() {
      _showError = false;
      if (_isConfirming && _confirmPin.isNotEmpty) {
        _confirmPin = _confirmPin.substring(0, _confirmPin.length - 1);
      } else if (_pin.isNotEmpty) {
        _pin = _pin.substring(0, _pin.length - 1);
        _isConfirming = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    const bgGreen = Color(0xFF14532D);
    const saffronOrange = Color(0xFFD97706);
    const borderColor = Color(0xFF23553C);

    final currentPin = _isConfirming ? _confirmPin : _pin;

    return Scaffold(
      backgroundColor: bgGreen,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
          child: Column(
            children: [
              const SizedBox(height: 40),

              // Brand Logo (Dark mode variant: orange "धन", white "Path", orange underline)
              const DhanPathLogo(fontSize: 38, isDark: true),

              const SizedBox(height: 24),

              // Title / Subtitle
              Text(
                widget.isSettingUp
                    ? (_isConfirming
                          ? 'Confirm your 4-digit PIN'
                          : 'Set up your 4-digit PIN')
                    : 'Enter your 4-digit PIN',
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white70,
                ),
              ),

              const SizedBox(height: 24),

              // 4 Square PIN Indicators
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_targetLength, (index) {
                  final isFilled = index < currentPin.length;
                  return Container(
                    margin: const EdgeInsets.symmetric(horizontal: 7),
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: isFilled ? saffronOrange : Colors.transparent,
                      border: Border.all(
                        color: isFilled ? saffronOrange : Colors.white,
                        width: 1.5,
                      ),
                    ),
                  );
                }),
              ),

              if (_showError) ...[
                const SizedBox(height: 14),
                Text(
                  _errorMessage,
                  style: const TextStyle(
                    color: Color(0xFFFCA5A5),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],

              const Spacer(),

              // Numeric Keypad Grid (3 columns)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Column(
                  children: [
                    _buildRow(['1', '2', '3'], borderColor),
                    const SizedBox(height: 8),
                    _buildRow(['4', '5', '6'], borderColor),
                    const SizedBox(height: 8),
                    _buildRow(['7', '8', '9'], borderColor),
                    const SizedBox(height: 8),
                    _buildRow(['', '0', 'back'], borderColor),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // Use Fingerprint CTA
              if (_biometricAvailable && !widget.isSettingUp)
                GestureDetector(
                  onTap: _tryBiometricAuth,
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.fingerprint_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Use fingerprint',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRow(List<String> items, Color border) {
    return Row(
      children: items.map((item) {
        if (item.isEmpty) {
          return const Expanded(child: SizedBox(height: 58));
        }

        if (item == 'back') {
          return Expanded(
            child: GestureDetector(
              onTap: _onBackspace,
              child: Container(
                height: 58,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF164328),
                  border: Border.all(color: border, width: 1.0),
                ),
                child: const Center(
                  child: Icon(
                    Icons.backspace_outlined,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ),
            ),
          );
        }

        return Expanded(
          child: GestureDetector(
            onTap: () => _onNumberPressed(item),
            child: Container(
              height: 58,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF164328),
                border: Border.all(color: border, width: 1.0),
              ),
              child: Center(
                child: Text(
                  item,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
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
