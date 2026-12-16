import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/form_validators.dart';
import 'auth_providers.dart';

/// User-facing failure raised during the forgot-password OTP flow.
class PasswordResetException implements Exception {
  final String message;

  const PasswordResetException(this.message);

  @override
  String toString() => message;
}

/// Abstract backend so ForgotPasswordScreen can run cleanly against Supabase in
/// production and deterministic fakes in widget tests.
abstract class PasswordResetBackend {
  Future<void> sendResetOtp(String email);

  Future<void> verifyResetOtp({
    required String email,
    required String otp,
  });

  Future<void> completePasswordReset({required String newPassword});

  Future<void> abortRecoverySession();
}

class SupabasePasswordResetBackend implements PasswordResetBackend {
  SupabaseClient get _supabase => Supabase.instance.client;

  @override
  Future<void> sendResetOtp(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    final emailError = FormValidators.validateAllowedEmail(
      cleanEmail,
      emptyMessage: 'Enter your email',
    );
    if (emailError != null) {
      throw PasswordResetException(emailError);
    }

    if (cleanEmail == AdminIdentity.email.toLowerCase()) {
      throw const PasswordResetException(
        'Admin password cannot be reset from this screen.',
      );
    }

    // Check if the email belongs to any registered user/vendor when the RPC exists.
    try {
      final rpcRes = await _supabase.rpc(
        'check_email_registered',
        params: {'p_email': cleanEmail},
      );
      if (rpcRes is Map && rpcRes['exists'] == false) {
        throw const PasswordResetException(
          'No EcoWise account found with this email address.',
        );
      }
      if (rpcRes is Map && (rpcRes['role'] as String? ?? '') == 'admin') {
        throw const PasswordResetException(
          'Admin password cannot be reset from this screen.',
        );
      }
    } on PasswordResetException {
      rethrow;
    } catch (_) {
      // Proceed gracefully if the optional uniqueness RPC is not deployed.
    }

    try {
      await _supabase.auth.resetPasswordForEmail(cleanEmail);
    } on AuthException catch (error) {
      throw PasswordResetException(_friendlyResetError(error.message));
    } catch (error) {
      throw PasswordResetException(
        'Could not send verification code: ${error.toString()}',
      );
    }
  }

  @override
  Future<void> verifyResetOtp({
    required String email,
    required String otp,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final cleanOtp = otp.trim();
    final otpError = FormValidators.validateOtpCode(cleanOtp);
    if (otpError != null) {
      throw PasswordResetException(otpError);
    }

    try {
      final res = await _supabase.auth.verifyOTP(
        email: cleanEmail,
        token: cleanOtp,
        type: OtpType.recovery,
      );
      if (res.session == null && _supabase.auth.currentSession == null) {
        throw const PasswordResetException(
          'Verification failed. Please request a new code and try again.',
        );
      }
    } on PasswordResetException {
      rethrow;
    } on AuthException catch (error) {
      throw PasswordResetException(_friendlyOtpError(error.message));
    } catch (error) {
      throw PasswordResetException(
        'Could not verify code: ${error.toString()}',
      );
    }
  }

  @override
  Future<void> completePasswordReset({required String newPassword}) async {
    final passError = FormValidators.validatePassword(
      newPassword,
      emptyMessage: 'Enter your new password',
    );
    if (passError != null) {
      throw PasswordResetException(passError);
    }

    try {
      await _supabase.auth.updateUser(
        UserAttributes(password: newPassword),
      );
      await _supabase.auth.signOut();
    } on AuthException catch (error) {
      throw PasswordResetException(_friendlyUpdateError(error.message));
    } catch (error) {
      throw PasswordResetException(
        'Could not update password: ${error.toString()}',
      );
    }
  }

  @override
  Future<void> abortRecoverySession() async {
    try {
      if (_supabase.auth.currentSession != null) {
        await _supabase.auth.signOut();
      }
    } catch (_) {}
  }

  String _friendlyResetError(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('rate limit') ||
        lower.contains('security purposes') ||
        lower.contains('too many')) {
      return 'Too many reset requests. Please wait a minute before trying again.';
    }
    if (lower.contains('hook') || lower.contains('smtp') || lower.contains('500')) {
      return 'Email service could not send the code right now. Please check your email hook/Brevo setup and try again.';
    }
    return raw;
  }

  String _friendlyOtpError(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('expired') ||
        lower.contains('invalid') ||
        lower.contains('token')) {
      return 'Invalid or expired verification code. Please check your email or tap Resend Code.';
    }
    return raw;
  }

  String _friendlyUpdateError(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('same') || lower.contains('different')) {
      return 'New password must be different from your previous password.';
    }
    if (lower.contains('session')) {
      return 'Your verification session expired. Please request a new OTP code.';
    }
    return raw;
  }
}

final passwordResetBackendProvider = Provider<PasswordResetBackend>(
  (ref) => SupabasePasswordResetBackend(),
);
