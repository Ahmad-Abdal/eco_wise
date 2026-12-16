import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../admin/providers/dashboard_providers.dart';
import '../../core/utils/form_validators.dart';
import '../../core/widgets/country_phone_field.dart';
import '../../user/providers/home_providers.dart';
import '../../user/providers/profile_providers.dart';
import '../../vendor/providers/vendor_dashboard_providers.dart';
import '../../vendor/screens/vendor_edit_store_screen.dart';

enum AppSettingsRole { user, vendor, admin }

/// Pure validators for password-change fields so they remain directly unit-testable.
class SettingsValidators {
  static String? validateCurrentPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Enter your current password';
    }
    return null;
  }

  static String? validateNewPassword(String? value, {String? currentPassword}) {
    final baseError = FormValidators.validatePassword(value);
    if (baseError != null) return baseError;
    if (currentPassword != null &&
        currentPassword.isNotEmpty &&
        value == currentPassword) {
      return 'New password must be different from current password';
    }
    return null;
  }

  static String? validateConfirmPassword(String? value, String newPassword) {
    if (value == null || value.isEmpty) {
      return 'Confirm your new password';
    }
    if (value != newPassword) {
      return 'Passwords do not match';
    }
    return null;
  }
}

/// Shared Settings screen accessible from User, Vendor, and Admin drawers.
/// Supports editing account profile details and changing password with current
/// password verification.
class SettingsScreen extends ConsumerStatefulWidget {
  final AppSettingsRole role;

  const SettingsScreen({super.key, required this.role});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  static const Color pureWhite = Colors.white;
  static const Color sectionFill = Color(0xFFF7F8F6);
  static const Color borderGray = Color(0xFFE0E0E0);
  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color lightGreenBg = Color(0xFFE7F4EC);
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);

  final _profileFormKey = GlobalKey<FormState>();
  final _passwordFormKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _cityController = TextEditingController();
  final _bioController = TextEditingController();
  final _phoneController = TextEditingController();

  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  CountryDialCode _selectedCountry = FormValidators.defaultCountry;
  bool _initializedFields = false;
  bool _isSavingProfile = false;
  bool _isUpdatingPassword = false;

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  @override
  void dispose() {
    _nameController.dispose();
    _cityController.dispose();
    _bioController.dispose();
    _phoneController.dispose();
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _populateInitialFields(AsyncValue<UserProfile?> profileAsync) {
    if (_initializedFields) return;
    if (profileAsync.isLoading) return;
    _initializedFields = true;

    final profile = profileAsync.asData?.value;
    final authUser = Supabase.instance.client.auth.currentUser;
    final metaName = (authUser?.userMetadata?['name'] as String? ?? '').trim();
    _nameController.text =
        (profile?.name.trim().isNotEmpty == true) ? profile!.name.trim() : metaName;
    _cityController.text = profile?.city?.trim() ?? '';
    _bioController.text = profile?.bio?.trim() ?? '';

    final parsed = FormValidators.parseStoredPhone(profile?.contactNumber);
    _selectedCountry = parsed.country;
    _phoneController.text = parsed.localDigits;
  }

  Future<void> _saveDetails() async {
    if (!_profileFormKey.currentState!.validate() || _isSavingProfile) return;
    setState(() => _isSavingProfile = true);

    final supabase = Supabase.instance.client;
    final user = supabase.auth.currentUser;
    if (user == null) {
      setState(() => _isSavingProfile = false);
      return;
    }

    try {
      final cleanName = _nameController.text.trim();
      final Map<String, dynamic> profileUpdates = {'name': cleanName};

      if (widget.role == AppSettingsRole.user) {
        final city = _cityController.text.trim();
        final bio = _bioController.text.trim();
        profileUpdates['city'] = city.isEmpty ? null : city;
        profileUpdates['bio'] = bio.isEmpty ? null : bio;
      } else if (widget.role == AppSettingsRole.vendor) {
        final formattedPhone = FormValidators.formatPhoneWithCode(
          _selectedCountry,
          _phoneController.text.trim(),
        );
        profileUpdates['contact_number'] = formattedPhone;
      }

      final updatedRow = await supabase
          .from('profiles')
          .update(profileUpdates)
          .eq('id', user.id)
          .select()
          .maybeSingle();
      await supabase.auth.updateUser(UserAttributes(data: {'name': cleanName}));

      if (updatedRow != null) {
        ref
            .read(sessionProfileCacheProvider.notifier)
            .setProfile(UserProfile.fromMap(updatedRow));
      }
      ref.invalidate(currentProfileProvider);
      ref.invalidate(userDisplayNameProvider);
      ref.invalidate(adminDisplayNameProvider);
      ref.invalidate(currentVendorStoreProvider);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Account details updated successfully.'),
          backgroundColor: primaryGreen,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not update details: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSavingProfile = false);
    }
  }

  Future<void> _changePassword() async {
    if (!_passwordFormKey.currentState!.validate() || _isUpdatingPassword) return;
    setState(() => _isUpdatingPassword = true);

    final supabase = Supabase.instance.client;
    final email = supabase.auth.currentUser?.email?.trim() ?? '';

    try {
      if (email.isEmpty) {
        throw Exception('No active account email found. Please sign in again.');
      }

      // Verify current password before changing
      try {
        await supabase.auth.signInWithPassword(
          email: email,
          password: _currentPasswordController.text,
        );
      } on AuthException {
        throw Exception('Current password is incorrect.');
      }

      await supabase.auth.updateUser(
        UserAttributes(password: _newPasswordController.text),
      );

      _currentPasswordController.clear();
      _newPasswordController.clear();
      _confirmPasswordController.clear();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Password changed successfully!'),
          backgroundColor: primaryGreen,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) setState(() => _isUpdatingPassword = false);
    }
  }

  InputDecoration _inputDecoration(
    String label, {
    IconData? icon,
    Widget? suffixIcon,
  }) =>
      InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: textGray, fontSize: 13.5),
        prefixIcon: icon != null ? Icon(icon, color: primaryGreen, size: 20) : null,
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: sectionFill,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderGray),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderGray),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: primaryGreen, width: 1.5),
        ),
      );

  String get _roleBadge {
    switch (widget.role) {
      case AppSettingsRole.admin:
        return 'Super Admin';
      case AppSettingsRole.vendor:
        return 'Vendor Account';
      case AppSettingsRole.user:
        return 'EcoWise Member';
    }
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(currentProfileProvider);
    final profile = profileAsync.asData?.value;
    _populateInitialFields(profileAsync);

    final email = profile?.email?.trim().isNotEmpty == true
        ? profile!.email!.trim()
        : (Supabase.instance.client.auth.currentUser?.email ?? '');
    final storeAsync = widget.role == AppSettingsRole.vendor
        ? ref.watch(currentVendorStoreProvider)
        : null;

    return Scaffold(
      backgroundColor: sectionFill,
      appBar: AppBar(
        backgroundColor: pureWhite,
        elevation: 0,
        iconTheme: const IconThemeData(color: textDark),
        title: const Text(
          'Settings',
          style: TextStyle(color: textDark, fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 32),
          children: [
            // ---------- Account Summary Card ----------
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: pureWhite,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: borderGray),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: lightGreenBg,
                    backgroundImage: (profile?.avatarUrl?.trim().isNotEmpty == true)
                        ? NetworkImage(profile!.avatarUrl!.trim())
                        : null,
                    child: (profile?.avatarUrl?.trim().isEmpty ?? true)
                        ? Icon(
                            widget.role == AppSettingsRole.admin
                                ? Icons.admin_panel_settings_rounded
                                : (widget.role == AppSettingsRole.vendor
                                    ? Icons.storefront_rounded
                                    : Icons.person_rounded),
                            color: primaryGreen,
                            size: 28,
                          )
                        : null,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _nameController.text.trim().isEmpty
                              ? _roleBadge
                              : _nameController.text.trim(),
                          style: const TextStyle(
                            color: textDark,
                            fontSize: 16.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (email.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: textGray, fontSize: 13),
                          ),
                        ],
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: lightGreenBg,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            _roleBadge,
                            style: const TextStyle(
                              color: primaryGreen,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // ---------- Section 1: Edit Account Details ----------
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: pureWhite,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: borderGray),
              ),
              child: Form(
                key: _profileFormKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.manage_accounts_outlined, color: primaryGreen, size: 22),
                        SizedBox(width: 8),
                        Text(
                          'Edit Your Details',
                          style: TextStyle(
                            color: textDark,
                            fontSize: 16.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _nameController,
                      style: const TextStyle(color: textDark),
                      decoration: _inputDecoration('Full Name', icon: Icons.person_outline_rounded),
                      validator: (v) => FormValidators.validatePersonName(v),
                    ),
                    if (widget.role == AppSettingsRole.user) ...[
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _cityController,
                        style: const TextStyle(color: textDark),
                        decoration: _inputDecoration('City', icon: Icons.location_city_rounded),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _bioController,
                        maxLines: 3,
                        style: const TextStyle(color: textDark),
                        decoration: _inputDecoration('About / Bio', icon: Icons.notes_rounded),
                      ),
                    ],
                    if (widget.role == AppSettingsRole.vendor) ...[
                      const SizedBox(height: 14),
                      CountryPhoneField(
                        controller: _phoneController,
                        selectedCountry: _selectedCountry,
                        onCountryChanged: (c) => setState(() => _selectedCountry = c),
                        label: 'Contact Mobile Number',
                      ),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryGreen,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _isSavingProfile ? null : _saveDetails,
                        child: _isSavingProfile
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(color: pureWhite, strokeWidth: 2),
                              )
                            : const Text(
                                'Save Details',
                                style: TextStyle(
                                  color: pureWhite,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                      ),
                    ),
                    if (widget.role == AppSettingsRole.vendor &&
                        storeAsync?.asData?.value != null) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: primaryGreen,
                            side: const BorderSide(color: primaryGreen),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: const Icon(Icons.storefront_outlined, size: 19),
                          label: const Text(
                            'Edit Store Profile & Hours',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => VendorEditStoreScreen(
                                  store: storeAsync!.asData!.value!,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),

            // ---------- Section 2: Change Account Password ----------
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: pureWhite,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: borderGray),
              ),
              child: Form(
                key: _passwordFormKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.lock_reset_rounded, color: primaryGreen, size: 22),
                        SizedBox(width: 8),
                        Text(
                          'Change Password',
                          style: TextStyle(
                            color: textDark,
                            fontSize: 16.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Verify your current password to set a new account password.',
                      style: TextStyle(color: textGray, fontSize: 12.5),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _currentPasswordController,
                      obscureText: _obscureCurrent,
                      style: const TextStyle(color: textDark),
                      decoration: _inputDecoration(
                        'Current Password',
                        icon: Icons.lock_outline_rounded,
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureCurrent
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: textGray,
                            size: 20,
                          ),
                          onPressed: () => setState(() => _obscureCurrent = !_obscureCurrent),
                        ),
                      ),
                      validator: SettingsValidators.validateCurrentPassword,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _newPasswordController,
                      obscureText: _obscureNew,
                      style: const TextStyle(color: textDark),
                      decoration: _inputDecoration(
                        'Enter New Password',
                        icon: Icons.vpn_key_outlined,
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureNew
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: textGray,
                            size: 20,
                          ),
                          onPressed: () => setState(() => _obscureNew = !_obscureNew),
                        ),
                      ),
                      validator: (v) => SettingsValidators.validateNewPassword(
                        v,
                        currentPassword: _currentPasswordController.text,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _confirmPasswordController,
                      obscureText: _obscureConfirm,
                      style: const TextStyle(color: textDark),
                      decoration: _inputDecoration(
                        'Confirm New Password',
                        icon: Icons.verified_user_outlined,
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureConfirm
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: textGray,
                            size: 20,
                          ),
                          onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
                        ),
                      ),
                      validator: (v) => SettingsValidators.validateConfirmPassword(
                        v,
                        _newPasswordController.text,
                      ),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryGreen,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _isUpdatingPassword ? null : _changePassword,
                        child: _isUpdatingPassword
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(color: pureWhite, strokeWidth: 2),
                              )
                            : const Text(
                                'Update Password',
                                style: TextStyle(
                                  color: pureWhite,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
