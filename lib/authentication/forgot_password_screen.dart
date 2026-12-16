import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/providers/password_reset_provider.dart';
import '../core/utils/form_validators.dart';

enum _ForgotPasswordStep { email, otp, newPassword }

/// Three-step Forgot Password flow backed by Supabase Auth + email OTP:
/// 1) Request 6-digit recovery OTP by email
/// 2) Verify OTP via 6 individual digit boxes (`OtpType.recovery`) with resend timer
/// 3) Set and confirm new password, then return to Sign In
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  final String initialEmail;
  final int resendCooldownSeconds;

  const ForgotPasswordScreen({
    super.key,
    this.initialEmail = '',
    this.resendCooldownSeconds = 60,
  });

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  static const int _otpLength = 6;
  static const Color pureWhite = Colors.white;
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);
  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color deepGreen = Color(0xFF12562E);
  static const Color accentGreen = Color(0xFF2FA362);
  static const Color lightGreenBg = Color(0xFFE7F4EC);
  static const Color borderGray = Color(0xFFE0E0E0);
  static const Color sectionFill = Color(0xFFF7F8F6);

  final _emailFormKey = GlobalKey<FormState>();
  final _otpFormKey = GlobalKey<FormState>();
  final _passwordFormKey = GlobalKey<FormState>();
  final _otpFieldKey = GlobalKey<FormFieldState<String>>();

  late final TextEditingController _emailController;
  late final List<TextEditingController> _otpControllers;
  late final List<FocusNode> _otpFocusNodes;
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  _ForgotPasswordStep _step = _ForgotPasswordStep.email;
  bool _isLoading = false;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _hasActiveRecoverySession = false;
  String? _inlineError;
  String? _otpStatusNotice;

  Timer? _resendTimer;
  int _secondsRemaining = 0;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail);
    _otpControllers = List.generate(_otpLength, (_) => TextEditingController());
    _otpFocusNodes = List.generate(_otpLength, (index) {
      final node = FocusNode(
        onKeyEvent: (node, event) => _handleOtpKeyEvent(index, event),
      );
      node.addListener(() {
        if (mounted) setState(() {});
      });
      return node;
    });
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _emailController.dispose();
    for (final c in _otpControllers) {
      c.dispose();
    }
    for (final n in _otpFocusNodes) {
      n.dispose();
    }
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String get _currentOtpCode =>
      _otpControllers.map((c) => c.text.trim()).join();

  void _clearOtpBoxes() {
    for (final c in _otpControllers) {
      c.clear();
    }
    _otpFieldKey.currentState?.didChange('');
    setState(() {});
  }

  KeyEventResult _handleOtpKeyEvent(int index, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.backspace &&
        _otpControllers[index].text.isEmpty &&
        index > 0) {
      _otpControllers[index - 1].clear();
      _otpFocusNodes[index - 1].requestFocus();
      _otpFieldKey.currentState?.didChange(_currentOtpCode);
      setState(() {});
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _onOtpBoxChanged(
    int index,
    String rawValue,
    FormFieldState<String> fieldState,
  ) {
    final digits = rawValue.replaceAll(RegExp(r'[^0-9]'), '');

    if (digits.isEmpty) {
      _otpControllers[index].clear();
      fieldState.didChange(_currentOtpCode);
      setState(() {});
      return;
    }

    // Paste or multi-digit entry (e.g. copied 6-digit OTP from email).
    if (digits.length > 1) {
      final start = digits.length >= _otpLength ? 0 : index;
      var cursor = start;
      for (var i = 0; i < digits.length && cursor < _otpLength; i++) {
        _otpControllers[cursor].text = digits[i];
        cursor++;
      }
      if (cursor >= _otpLength) {
        _otpFocusNodes[_otpLength - 1].unfocus();
      } else {
        _otpFocusNodes[cursor].requestFocus();
      }
      fieldState.didChange(_currentOtpCode);
      setState(() {});
      return;
    }

    // Single digit typed.
    _otpControllers[index].text = digits;
    _otpControllers[index].selection = const TextSelection.collapsed(offset: 1);
    if (index < _otpLength - 1) {
      _otpFocusNodes[index + 1].requestFocus();
    } else {
      _otpFocusNodes[index].unfocus();
    }
    fieldState.didChange(_currentOtpCode);
    setState(() {});
  }

  void _startResendCooldown() {
    _resendTimer?.cancel();
    setState(() => _secondsRemaining = widget.resendCooldownSeconds);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsRemaining <= 1) {
        timer.cancel();
        setState(() => _secondsRemaining = 0);
      } else {
        setState(() => _secondsRemaining -= 1);
      }
    });
  }

  String _errorMessage(Object error) {
    if (error is PasswordResetException) return error.message;
    return error.toString().replaceFirst('Exception: ', '');
  }

  Future<void> _sendOtp({bool isResend = false}) async {
    if (!isResend && !_emailFormKey.currentState!.validate()) return;
    if (_isLoading) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _isLoading = true;
      _inlineError = null;
    });

    try {
      final cleanEmail = _emailController.text.trim().toLowerCase();
      await ref.read(passwordResetBackendProvider).sendResetOtp(cleanEmail);
      if (!mounted) return;
      _startResendCooldown();
      if (isResend) {
        _clearOtpBoxes();
      }
      setState(() {
        _step = _ForgotPasswordStep.otp;
        _otpStatusNotice = isResend
            ? 'New verification code sent. Check inbox or spam.'
            : 'Code sent! Check your inbox or spam folder.';
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _step == _ForgotPasswordStep.otp) {
          _otpFocusNodes[0].requestFocus();
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _inlineError = _errorMessage(error));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _verifyOtp() async {
    if (!_otpFormKey.currentState!.validate() || _isLoading) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _isLoading = true;
      _inlineError = null;
    });

    try {
      await ref.read(passwordResetBackendProvider).verifyResetOtp(
            email: _emailController.text.trim().toLowerCase(),
            otp: _currentOtpCode,
          );
      if (!mounted) return;
      _resendTimer?.cancel();
      setState(() {
        _hasActiveRecoverySession = true;
        _step = _ForgotPasswordStep.newPassword;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _inlineError = _errorMessage(error));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _updatePassword() async {
    if (!_passwordFormKey.currentState!.validate() || _isLoading) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _isLoading = true;
      _inlineError = null;
    });

    final resetEmail = _emailController.text.trim().toLowerCase();

    try {
      await ref.read(passwordResetBackendProvider).completePasswordReset(
            newPassword: _newPasswordController.text,
          );
      if (!mounted) return;
      _hasActiveRecoverySession = false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Password updated! Sign in with your new password.'),
          backgroundColor: primaryGreen,
        ),
      );
      Navigator.pop(context, resetEmail);
    } catch (error) {
      if (!mounted) return;
      setState(() => _inlineError = _errorMessage(error));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleBackNavigation() async {
    if (_isLoading) return;
    if (_step == _ForgotPasswordStep.otp) {
      setState(() {
        _step = _ForgotPasswordStep.email;
        _inlineError = null;
      });
      return;
    }

    if (_hasActiveRecoverySession) {
      await ref.read(passwordResetBackendProvider).abortRecoverySession();
      _hasActiveRecoverySession = false;
    }

    if (mounted) {
      Navigator.pop(context);
    }
  }

  InputDecoration _inputDecoration({
    required String label,
    required String hint,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    OutlineInputBorder outline(Color color, double width) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: color, width: width),
        );

    return InputDecoration(
      labelText: label,
      hintText: hint,
      hintStyle: TextStyle(color: textGray.withValues(alpha: 0.55), fontSize: 13.5),
      labelStyle: const TextStyle(color: textGray, fontWeight: FontWeight.w500, fontSize: 14),
      floatingLabelStyle: const TextStyle(color: primaryGreen, fontWeight: FontWeight.w600),
      prefixIcon: Icon(icon, color: primaryGreen, size: 20),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: sectionFill,
      contentPadding: const EdgeInsets.symmetric(vertical: 17, horizontal: 16),
      border: outline(borderGray, 1),
      enabledBorder: outline(borderGray, 1),
      focusedBorder: outline(primaryGreen, 1.6),
      errorBorder: outline(Colors.redAccent, 1.2),
      focusedErrorBorder: outline(Colors.redAccent, 1.6),
    );
  }

  Widget _buildHeroHeader() {
    final stepNumber = _step.index + 1;
    final headerIcon = switch (_step) {
      _ForgotPasswordStep.email => Icons.mark_email_unread_outlined,
      _ForgotPasswordStep.otp => Icons.dialpad_rounded,
      _ForgotPasswordStep.newPassword => Icons.lock_reset_rounded,
    };
    final headerTitle = switch (_step) {
      _ForgotPasswordStep.email => 'Forgot Password?',
      _ForgotPasswordStep.otp => 'Verify Your Email',
      _ForgotPasswordStep.newPassword => 'Create New Password',
    };
    final headerSubtitle = switch (_step) {
      _ForgotPasswordStep.email => 'We will email a 6-digit verification code to reset your password.',
      _ForgotPasswordStep.otp => 'Enter the 6-digit OTP code from your inbox below.',
      _ForgotPasswordStep.newPassword => 'Verified! Choose a strong new password for your account.',
    };

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [deepGreen, primaryGreen, accentGreen],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Positioned(
              right: -24,
              top: -16,
              child: Container(
                width: 130,
                height: 130,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: pureWhite.withValues(alpha: 0.08),
                ),
              ),
            ),
            Positioned(
              left: -26,
              bottom: -24,
              child: Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: pureWhite.withValues(alpha: 0.06),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 20, 26),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: _handleBackNavigation,
                        style: IconButton.styleFrom(
                          backgroundColor: pureWhite.withValues(alpha: 0.16),
                          foregroundColor: pureWhite,
                        ),
                        icon: const Icon(Icons.arrow_back_rounded, size: 20),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: pureWhite.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Step $stepNumber of 3',
                          style: const TextStyle(
                            color: pureWhite,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: pureWhite.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: Icon(headerIcon, color: pureWhite, size: 24),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                headerTitle,
                                style: const TextStyle(
                                  color: pureWhite,
                                  fontSize: 21,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                headerSubtitle,
                                style: TextStyle(
                                  color: pureWhite.withValues(alpha: 0.88),
                                  fontSize: 12.5,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepIndicator() {
    final currentIndex = _step.index;
    const labels = ['Email', 'Verify OTP', 'Password'];

    return Row(
      children: List.generate(labels.length, (i) {
        final done = i < currentIndex;
        final active = i == currentIndex;
        return Expanded(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      height: 4,
                      decoration: BoxDecoration(
                        color: (done || active) ? primaryGreen : borderGray,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${i + 1}. ${labels[i]}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: (done || active) ? FontWeight.w700 : FontWeight.w500,
                        color: (done || active) ? primaryGreen : textGray,
                      ),
                    ),
                  ],
                ),
              ),
              if (i < labels.length - 1) const SizedBox(width: 8),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildErrorBanner() {
    if (_inlineError == null) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF2F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline_rounded, color: Colors.redAccent, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _inlineError!,
              style: const TextStyle(
                color: Colors.redAccent,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPrimaryButton({
    required String label,
    required VoidCallback onPressed,
    IconData? icon,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryGreen,
          foregroundColor: pureWhite,
          disabledBackgroundColor: primaryGreen.withValues(alpha: 0.7),
          elevation: 3,
          shadowColor: primaryGreen.withValues(alpha: 0.28),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        onPressed: _isLoading ? null : onPressed,
        child: _isLoading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  valueColor: AlwaysStoppedAnimation<Color>(pureWhite),
                ),
              )
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
                    ),
                    if (icon != null) ...[
                      const SizedBox(width: 8),
                      Icon(icon, size: 19),
                    ],
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildEmailStep() {
    return Form(
      key: _emailFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Account Email',
            style: TextStyle(color: textDark, fontSize: 16.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          const Text(
            'Enter the email linked with your EcoWise account. We will send a 6-digit verification code.',
            style: TextStyle(color: textGray, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 20),
          _buildErrorBanner(),
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _sendOtp(),
            style: const TextStyle(color: textDark, fontWeight: FontWeight.w500),
            decoration: _inputDecoration(
              label: 'Email Address',
              hint: 'you@gmail.com',
              icon: Icons.mail_outline_rounded,
            ),
            validator: (value) => FormValidators.validateAllowedEmail(
              value,
              emptyMessage: 'Enter your email address',
            ),
          ),
          const SizedBox(height: 22),
          _buildPrimaryButton(
            label: 'Send Verification Code',
            icon: Icons.arrow_forward_rounded,
            onPressed: _sendOtp,
          ),
        ],
      ),
    );
  }

  Widget _buildOtpStep() {
    final cleanEmail = _emailController.text.trim().toLowerCase();
    final hasAnyOtpDigit = _currentOtpCode.isNotEmpty;

    return Form(
      key: _otpFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: lightGreenBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: primaryGreen.withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: pureWhite,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.mark_email_read_outlined, color: primaryGreen, size: 18),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cleanEmail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: textDark,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      if (_otpStatusNotice != null)
                        Text(
                          _otpStatusNotice!,
                          style: const TextStyle(
                            color: primaryGreen,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: _isLoading
                      ? null
                      : () => setState(() {
                            _step = _ForgotPasswordStep.email;
                            _inlineError = null;
                          }),
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Change',
                    style: TextStyle(color: primaryGreen, fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _buildErrorBanner(),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Enter 6-digit verification code',
                  style: TextStyle(
                    color: textDark,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ),
              if (hasAnyOtpDigit)
                TextButton(
                  onPressed: _isLoading ? null : _clearOtpBoxes,
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Clear',
                    style: TextStyle(color: textGray, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          FormField<String>(
            key: _otpFieldKey,
            initialValue: _currentOtpCode,
            validator: (_) => FormValidators.validateOtpCode(_currentOtpCode),
            builder: (fieldState) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: List.generate(_otpLength, (i) {
                      final isFocused = _otpFocusNodes[i].hasFocus;
                      final hasDigit = _otpControllers[i].text.isNotEmpty;
                      final hasError = fieldState.hasError;

                      final borderColor = hasError
                          ? Colors.redAccent
                          : isFocused
                              ? primaryGreen
                              : hasDigit
                                  ? primaryGreen.withValues(alpha: 0.65)
                                  : borderGray;

                      final fillColor = hasError
                          ? const Color(0xFFFFF5F5)
                          : isFocused
                              ? lightGreenBg.withValues(alpha: 0.55)
                              : hasDigit
                                  ? lightGreenBg.withValues(alpha: 0.35)
                                  : sectionFill;

                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            left: i == 0 ? 0 : 3.5,
                            right: i == _otpLength - 1 ? 0 : 3.5,
                          ),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            height: 54,
                            decoration: BoxDecoration(
                              color: fillColor,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: borderColor,
                                width: isFocused ? 1.8 : 1.2,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: TextField(
                              key: ValueKey('otp_box_$i'),
                              controller: _otpControllers[i],
                              focusNode: _otpFocusNodes[i],
                              keyboardType: TextInputType.number,
                              textInputAction: i == _otpLength - 1
                                  ? TextInputAction.done
                                  : TextInputAction.next,
                              textAlign: TextAlign.center,
                              maxLength: i == 0 ? _otpLength : 2,
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                              onSubmitted: (_) {
                                if (i == _otpLength - 1) _verifyOtp();
                              },
                              onChanged: (v) => _onOtpBoxChanged(i, v, fieldState),
                              style: const TextStyle(
                                color: textDark,
                                fontWeight: FontWeight.w800,
                                fontSize: 21,
                              ),
                              decoration: const InputDecoration(
                                counterText: '',
                                border: InputBorder.none,
                                isCollapsed: true,
                                contentPadding: EdgeInsets.symmetric(vertical: 12),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                  if (fieldState.hasError) ...[
                    const SizedBox(height: 8),
                    Text(
                      fieldState.errorText!,
                      style: const TextStyle(
                        color: Colors.redAccent,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: sectionFill,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                const Text(
                  "Didn't receive the code?",
                  style: TextStyle(color: textGray, fontSize: 12.5, fontWeight: FontWeight.w500),
                ),
                TextButton(
                  onPressed: (_secondsRemaining > 0 || _isLoading)
                      ? null
                      : () => _sendOtp(isResend: true),
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    _secondsRemaining > 0
                        ? 'Resend in ${_secondsRemaining}s'
                        : 'Resend Code',
                    style: TextStyle(
                      color: _secondsRemaining > 0 ? textGray : primaryGreen,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _buildPrimaryButton(
            label: 'Verify Code',
            icon: Icons.verified_outlined,
            onPressed: _verifyOtp,
          ),
        ],
      ),
    );
  }

  Widget _buildNewPasswordStep() {
    return Form(
      key: _passwordFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: lightGreenBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              children: [
                Icon(Icons.check_circle_rounded, color: primaryGreen, size: 18),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Email verified successfully',
                    style: TextStyle(
                      color: primaryGreen,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _buildErrorBanner(),
          TextFormField(
            controller: _newPasswordController,
            obscureText: _obscureNew,
            textInputAction: TextInputAction.next,
            style: const TextStyle(color: textDark, fontWeight: FontWeight.w500),
            decoration: _inputDecoration(
              label: 'New Password',
              hint: 'At least 6 characters',
              icon: Icons.lock_outline_rounded,
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureNew ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  color: textGray,
                  size: 20,
                ),
                onPressed: () => setState(() => _obscureNew = !_obscureNew),
              ),
            ),
            validator: (value) => FormValidators.validatePassword(
              value,
              emptyMessage: 'Enter your new password',
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _confirmPasswordController,
            obscureText: _obscureConfirm,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _updatePassword(),
            style: const TextStyle(color: textDark, fontWeight: FontWeight.w500),
            decoration: _inputDecoration(
              label: 'Confirm New Password',
              hint: 'Re-enter your new password',
              icon: Icons.lock_outline_rounded,
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureConfirm ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  color: textGray,
                  size: 20,
                ),
                onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
              ),
            ),
            validator: (value) => FormValidators.validateConfirmPassword(
              value,
              _newPasswordController.text,
            ),
          ),
          const SizedBox(height: 22),
          _buildPrimaryButton(
            label: 'Update Password',
            icon: Icons.check_rounded,
            onPressed: _updatePassword,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleBackNavigation();
        }
      },
      child: Scaffold(
        backgroundColor: sectionFill,
        body: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeroHeader(),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildStepIndicator(),
                    const SizedBox(height: 18),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: pureWhite,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: borderGray),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: switch (_step) {
                        _ForgotPasswordStep.email => _buildEmailStep(),
                        _ForgotPasswordStep.otp => _buildOtpStep(),
                        _ForgotPasswordStep.newPassword => _buildNewPasswordStep(),
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
