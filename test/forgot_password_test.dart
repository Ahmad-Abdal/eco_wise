import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ecowise/authentication/forgot_password_screen.dart';
import 'package:ecowise/core/providers/password_reset_provider.dart';
import 'package:ecowise/core/utils/form_validators.dart';

class _FakePasswordResetBackend implements PasswordResetBackend {
  final List<String> sentEmails = [];
  final List<String> verifiedOtps = [];
  String? updatedPassword;
  int abortCalls = 0;

  bool failSend = false;
  bool failOtp = false;

  @override
  Future<void> sendResetOtp(String email) async {
    final err = FormValidators.validateAllowedEmail(email);
    if (err != null) throw PasswordResetException(err);
    if (failSend) {
      throw const PasswordResetException('No EcoWise account found with this email address.');
    }
    sentEmails.add(email);
  }

  @override
  Future<void> verifyResetOtp({
    required String email,
    required String otp,
  }) async {
    if (failOtp || otp != '654321') {
      throw const PasswordResetException(
        'Invalid or expired verification code. Please check your email or tap Resend Code.',
      );
    }
    verifiedOtps.add(otp);
  }

  @override
  Future<void> completePasswordReset({required String newPassword}) async {
    updatedPassword = newPassword;
  }

  @override
  Future<void> abortRecoverySession() async {
    abortCalls++;
  }
}

void main() {
  group('FormValidators.validateOtpCode', () {
    test('enforces 6-8 numeric digits', () {
      expect(FormValidators.validateOtpCode(''), isNotNull);
      expect(FormValidators.validateOtpCode('12345'), isNotNull);
      expect(FormValidators.validateOtpCode('12a456'), isNotNull);
      expect(FormValidators.validateOtpCode('123456789'), isNotNull);
      expect(FormValidators.validateOtpCode('654321'), isNull);
      expect(FormValidators.validateOtpCode('12345678'), isNull);
    });
  });

  group('ForgotPasswordScreen flow', () {
    testWidgets('completes email -> OTP with resend -> password reset cleanly without overflow', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fake = _FakePasswordResetBackend();
      String? returnedEmail;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            passwordResetBackendProvider.overrideWithValue(fake),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () async {
                      returnedEmail = await Navigator.push<String>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ForgotPasswordScreen(
                            initialEmail: 'user@gmail.com',
                            resendCooldownSeconds: 2,
                          ),
                        ),
                      );
                    },
                    child: const Text('Open Reset'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Reset'));
      await tester.pumpAndSettle();

      // Step 1: Send OTP
      expect(find.text('Forgot Password?'), findsOneWidget);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Send Verification Code'));
      await tester.pumpAndSettle();

      expect(fake.sentEmails, equals(['user@gmail.com']));
      expect(find.text('Verify Your Email'), findsOneWidget);
      expect(find.text('Enter 6-digit verification code'), findsOneWidget);
      expect(find.text('Code sent! Check your inbox or spam folder.'), findsOneWidget);
      for (var i = 0; i < 6; i++) {
        expect(find.byKey(ValueKey('otp_box_$i')), findsOneWidget);
      }

      // Resend countdown active initially, then enables after 2s
      expect(find.text('Resend in 2s'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.text('Resend Code'), findsOneWidget);

      await tester.tap(find.text('Resend Code'));
      await tester.pumpAndSettle();
      expect(fake.sentEmails.length, equals(2));
      expect(find.text('New verification code sent. Check inbox or spam.'), findsOneWidget);

      // Typing single digits across all 6 OTP boxes works and shows error on wrong code
      final verifyBtn = find.widgetWithText(ElevatedButton, 'Verify Code');
      for (var i = 0; i < 6; i++) {
        await tester.enterText(find.byKey(ValueKey('otp_box_$i')), '1');
      }
      await tester.pump();
      expect(find.text('Clear'), findsOneWidget);

      await tester.ensureVisible(verifyBtn);
      await tester.pumpAndSettle();
      await tester.tap(verifyBtn);
      await tester.pumpAndSettle();
      expect(
        find.text('Invalid or expired verification code. Please check your email or tap Resend Code.'),
        findsOneWidget,
      );

      // Tapping Clear empties all 6 boxes cleanly
      await tester.ensureVisible(find.text('Clear'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();

      // Pasting 6-digit OTP into first box distributes across all 6 boxes and proceeds to Step 3
      await tester.enterText(find.byKey(const ValueKey('otp_box_0')), '654321');
      await tester.pumpAndSettle();
      expect(find.text('6'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);

      await tester.ensureVisible(verifyBtn);
      await tester.pumpAndSettle();
      await tester.tap(verifyBtn);
      await tester.pumpAndSettle();
      expect(find.text('Create New Password'), findsOneWidget);
      expect(find.text('Email verified successfully'), findsOneWidget);

      // Password mismatch validation check
      final fields = find.byType(TextFormField);
      final updateBtn = find.widgetWithText(ElevatedButton, 'Update Password');
      await tester.enterText(fields.at(0), 'NewPass123');
      await tester.enterText(fields.at(1), 'Different123');
      await tester.ensureVisible(updateBtn);
      await tester.pumpAndSettle();
      await tester.tap(updateBtn);
      await tester.pumpAndSettle();
      expect(find.text('Passwords do not match'), findsOneWidget);

      // Matching password finishes flow and pops with email
      await tester.enterText(fields.at(1), 'NewPass123');
      await tester.ensureVisible(updateBtn);
      await tester.pumpAndSettle();
      await tester.tap(updateBtn);
      await tester.pumpAndSettle();

      expect(fake.updatedPassword, equals('NewPass123'));
      expect(fake.abortCalls, equals(0));
      expect(returnedEmail, equals('user@gmail.com'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('cleans up temporary recovery session when backing out of Step 3', (tester) async {
      final fake = _FakePasswordResetBackend();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            passwordResetBackendProvider.overrideWithValue(fake),
          ],
          child: const MaterialApp(
            home: ForgotPasswordScreen(
              initialEmail: 'vendor@ecowise.pk',
              resendCooldownSeconds: 1,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ElevatedButton, 'Send Verification Code'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const ValueKey('otp_box_0')), '654321');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Verify Code'));
      await tester.pumpAndSettle();

      expect(find.text('Create New Password'), findsOneWidget);

      // User backs out before submitting new password -> abortRecoverySession runs
      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();

      expect(fake.abortCalls, equals(1));
      expect(tester.takeException(), isNull);
    });
  });
}
