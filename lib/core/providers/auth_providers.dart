import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/form_validators.dart';

class AuthState {
  final bool isLoading;
  final String? errorMessage;
  final bool isAuthenticated;

  const AuthState({
    this.isLoading = false,
    this.errorMessage,
    this.isAuthenticated = false,
  });

  AuthState copyWith({
    bool? isLoading,
    String? errorMessage,
    bool? isAuthenticated,
  }) {
    return AuthState(
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
    );
  }
}

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() => const AuthState();

  SupabaseClient get supabase => Supabase.instance.client;

  Future<void> signIn({required String email, required String password}) async {
    final cleanEmail = email.trim().toLowerCase();
    final emailError = FormValidators.validateAllowedEmail(cleanEmail);
    if (emailError != null) {
      state = state.copyWith(isLoading: false, errorMessage: emailError, isAuthenticated: false);
      return;
    }

    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      await supabase.auth.signInWithPassword(email: cleanEmail, password: password);
      state = state.copyWith(isLoading: false, isAuthenticated: true);
    } on AuthException catch (error) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.message,
        isAuthenticated: false,
      );
    } catch (error) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.toString(),
        isAuthenticated: false,
      );
    }
  }

  /// Checks whether [cleanEmail] already belongs to any existing user, vendor,
  /// or pending/approved application before calling Supabase Auth signUp.
  Future<String?> _findExistingEmailRole(String cleanEmail) async {
    if (cleanEmail == AdminIdentity.email.toLowerCase()) {
      return 'admin';
    }

    try {
      final rpcRes = await supabase.rpc(
        'check_email_registered',
        params: {'p_email': cleanEmail},
      );
      if (rpcRes is Map && rpcRes['exists'] == true) {
        final r = (rpcRes['role'] as String? ?? '').trim();
        return r.isEmpty ? 'user' : r;
      }
    } catch (_) {
      // Fall back to direct profiles check if RPC migration hasn't been run yet.
    }

    try {
      final profileRow = await supabase
          .from('profiles')
          .select('id, role')
          .ilike('email', cleanEmail)
          .maybeSingle();
      if (profileRow != null) {
        return (profileRow['role'] as String?) ?? 'user';
      }
    } catch (_) {}

    return null;
  }

  Future<void> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    final cleanName = name.trim();
    final cleanEmail = email.trim().toLowerCase();

    final emailError = FormValidators.validateAllowedEmail(cleanEmail);
    if (emailError != null) {
      state = state.copyWith(isLoading: false, errorMessage: emailError, isAuthenticated: false);
      return;
    }

    state = state.copyWith(isLoading: true, errorMessage: null, isAuthenticated: false);
    try {
      final existingRole = await _findExistingEmailRole(cleanEmail);
      if (existingRole != null) {
        final msg = existingRole == 'vendor'
            ? 'This email is already registered as a vendor account. Please sign in instead.'
            : existingRole == 'admin'
                ? 'This email cannot be used to create a user account.'
                : 'An account with this email already exists. Please sign in instead.';
        state = state.copyWith(
          isLoading: false,
          errorMessage: msg,
          isAuthenticated: false,
        );
        return;
      }

      final response = await supabase.auth.signUp(
        email: cleanEmail,
        password: password,
        data: {'name': cleanName},
      );

      final user = response.user;
      // Supabase returns user with empty identities when email already exists
      // and email confirmation privacy protection is enabled.
      if (user == null || (user.identities != null && user.identities!.isEmpty)) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: 'An account with this email already exists. Please sign in instead.',
          isAuthenticated: false,
        );
        return;
      }

      // upsert (not insert) — the DB trigger may already have created this row.
      await supabase.from('profiles').upsert({
        'id': user.id,
        'name': cleanName,
        'email': cleanEmail,
      });

      state = state.copyWith(isLoading: false, isAuthenticated: true);
    } on AuthException catch (error) {
      final lower = error.message.toLowerCase();
      final friendly = (lower.contains('already') ||
              error.statusCode == '422' ||
              error.code == 'user_already_exists')
          ? 'An account with this email already exists. Please sign in instead.'
          : error.message;
      state = state.copyWith(
        isLoading: false,
        errorMessage: friendly,
        isAuthenticated: false,
      );
    } catch (error) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.toString(),
        isAuthenticated: false,
      );
    }
  }

  void reset() {
    state = const AuthState();
  }
}

final authNotifierProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);

class AdminIdentity {
  static const String email = 'admin@ecowise.com';
}

class AdminAuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() => const AuthState();

  SupabaseClient get supabase => Supabase.instance.client;

  Future<void> signIn({required String email, required String password}) async {
    final cleanEmail = email.trim().toLowerCase();
    final emailError = FormValidators.validateAllowedEmail(
      cleanEmail,
      emptyMessage: 'Enter the admin email',
    );
    if (emailError != null) {
      state = state.copyWith(isLoading: false, errorMessage: emailError, isAuthenticated: false);
      return;
    }

    state = state.copyWith(isLoading: true, errorMessage: null, isAuthenticated: false);
    try {
      final response = await supabase.auth.signInWithPassword(
        email: cleanEmail,
        password: password,
      );

      final user = response.user;
      final signedInEmail = user?.email?.toLowerCase() ?? '';
      if (user == null) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: 'Sign in failed. Please try again.',
          isAuthenticated: false,
        );
        return;
      }

      // Inspect profile role and vendor_applications to ensure vendors or shoppers
      // can NEVER access the Admin portal, even with valid credentials.
      String role = 'user';
      bool hasVendorApp = false;
      try {
        final profile = await supabase
            .from('profiles')
            .select('role')
            .eq('id', user.id)
            .maybeSingle();
        role = (profile?['role'] as String?) ?? 'user';

        final apps = await supabase
            .from('vendor_applications')
            .select('id')
            .eq('user_id', user.id)
            .limit(1);
        hasVendorApp = (apps as List<dynamic>).isNotEmpty;
      } catch (_) {}

      final isVendor = role == 'vendor' || hasVendorApp;
      final isAdminEmail = signedInEmail == AdminIdentity.email.toLowerCase();
      final isAdmin = (isAdminEmail || role == 'admin') && !isVendor;

      if (isAdmin) {
        state = state.copyWith(isLoading: false, isAuthenticated: true);
      } else {
        await supabase.auth.signOut();
        state = state.copyWith(
          isLoading: false,
          errorMessage: isVendor
              ? 'Vendor accounts cannot sign in from Admin login. Use the main Sign In screen.'
              : 'This account does not have admin access.',
          isAuthenticated: false,
        );
      }
    } on AuthException catch (error) {
      final lower = error.message.toLowerCase();
      final msg = lower.contains('invalid login')
          ? 'Incorrect admin email or password.'
          : error.message;
      state = state.copyWith(
        isLoading: false,
        errorMessage: msg,
        isAuthenticated: false,
      );
    } catch (error) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.toString(),
        isAuthenticated: false,
      );
    }
  }

  void reset() {
    state = const AuthState();
  }
}

final adminAuthNotifierProvider = NotifierProvider<AdminAuthNotifier, AuthState>(
  AdminAuthNotifier.new,
);
