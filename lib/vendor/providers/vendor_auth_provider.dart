import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/providers/auth_providers.dart';
import '../../core/utils/form_validators.dart';

class VendorRegistrationData {
  final String ownerName;
  final String email;
  final String password;
  final String contactNumber;
  final String storeName;
  final String storeType;
  final String storeAddress;
  final double? latitude;
  final double? longitude;
  final String storeCategory;
  final String? storeDescription;
  final File storeImageFile;

  const VendorRegistrationData({
    required this.ownerName,
    required this.email,
    required this.password,
    required this.contactNumber,
    required this.storeName,
    required this.storeType,
    required this.storeAddress,
    this.latitude,
    this.longitude,
    required this.storeCategory,
    this.storeDescription,
    required this.storeImageFile,
  });
}

class VendorAuthState {
  final bool isLoading;
  final String? errorMessage;
  final bool isRegistered;
  final String? vendorStatus; // 'none' | 'pending' | 'approved' | 'rejected'
  final String? rejectionReason;

  const VendorAuthState({
    this.isLoading = false,
    this.errorMessage,
    this.isRegistered = false,
    this.vendorStatus,
    this.rejectionReason,
  });

  VendorAuthState copyWith({
    bool? isLoading,
    String? errorMessage,
    bool? isRegistered,
    String? vendorStatus,
    String? rejectionReason,
  }) {
    return VendorAuthState(
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
      isRegistered: isRegistered ?? this.isRegistered,
      vendorStatus: vendorStatus ?? this.vendorStatus,
      rejectionReason: rejectionReason ?? this.rejectionReason,
    );
  }
}

class VendorAuthNotifier extends Notifier<VendorAuthState> {
  @override
  VendorAuthState build() => const VendorAuthState();

  SupabaseClient get supabase => Supabase.instance.client;

  /// Checks email, shop name, and normalized mobile number across existing
  /// vendors, applications, stores, and user accounts before creating any user.
  Future<({bool emailTaken, bool shopTaken, bool phoneTaken})> _checkUniqueness({
    required String email,
    required String shopName,
    required String phone,
  }) async {
    var emailTaken = email == AdminIdentity.email.toLowerCase();
    var shopTaken = false;
    var phoneTaken = false;

    try {
      final res = await supabase.rpc(
        'check_vendor_uniqueness',
        params: {
          'p_email': email,
          'p_shop_name': shopName,
          'p_phone': phone,
        },
      );
      if (res is Map) {
        emailTaken = emailTaken || (res['email_taken'] as bool? ?? false);
        shopTaken = shopTaken || (res['shop_taken'] as bool? ?? false);
        phoneTaken = phoneTaken || (res['phone_taken'] as bool? ?? false);
      }
    } catch (_) {
      // Client-side fallback below still catches publicly visible records
      // if supabase_validation_rpc.sql hasn't been executed yet.
    }

    final normPhone = FormValidators.normalizePhoneForCompare(phone);
    final lowerShop = shopName.toLowerCase();

    try {
      final profileMatch = await supabase
          .from('profiles')
          .select('id')
          .ilike('email', email)
          .limit(1);
      if ((profileMatch as List<dynamic>).isNotEmpty) {
        emailTaken = true;
      }

      if (normPhone.isNotEmpty) {
        final vendorPhones = await supabase
            .from('profiles')
            .select('contact_number')
            .or('role.eq.vendor,vendor_status.in.(pending,approved)');
        for (final row in (vendorPhones as List<dynamic>)) {
          final existingNorm = FormValidators.normalizePhoneForCompare(
            (row as Map<String, dynamic>)['contact_number'] as String?,
          );
          if (existingNorm.isNotEmpty && existingNorm == normPhone) {
            phoneTaken = true;
            break;
          }
        }
      }

      final stores = await supabase.from('stores').select('name, phone');
      for (final row in (stores as List<dynamic>)) {
        final m = row as Map<String, dynamic>;
        final existingName = ((m['name'] as String?) ?? '').trim().toLowerCase();
        if (existingName == lowerShop) {
          shopTaken = true;
        }
        if (normPhone.isNotEmpty) {
          final existingPhone = FormValidators.normalizePhoneForCompare(m['phone'] as String?);
          if (existingPhone.isNotEmpty && existingPhone == normPhone) {
            phoneTaken = true;
          }
        }
      }
    } catch (_) {}

    return (
      emailTaken: emailTaken,
      shopTaken: shopTaken,
      phoneTaken: phoneTaken,
    );
  }

  Future<bool> registerVendor(VendorRegistrationData data) async {
    state = state.copyWith(isLoading: true, errorMessage: null, isRegistered: false);
    try {
      final cleanEmail = data.email.trim().toLowerCase();
      final cleanOwner = data.ownerName.trim();
      final cleanShop = data.storeName.trim();
      final cleanPhone = data.contactNumber.trim();

      final emailErr = FormValidators.validateAllowedEmail(cleanEmail);
      if (emailErr != null) {
        throw AuthException(emailErr);
      }

      if (cleanPhone.isEmpty) {
        throw const AuthException('Enter mobile number.');
      }
      final parsedPhone = FormValidators.parseStoredPhone(cleanPhone);
      final phoneErr = FormValidators.validatePhoneDigits(
        parsedPhone.localDigits,
        parsedPhone.country,
        required: true,
      );
      if (phoneErr != null) {
        throw AuthException(phoneErr);
      }

      // 0. Check Email, Shop Name, and Mobile Number BEFORE creating any auth user.
      final conflicts = await _checkUniqueness(
        email: cleanEmail,
        shopName: cleanShop,
        phone: cleanPhone,
      );

      final conflictMessages = <String>[];
      if (conflicts.emailTaken) {
        conflictMessages.add('this email address is already registered');
      }
      if (conflicts.shopTaken) {
        conflictMessages.add('a store with this shop name already exists');
      }
      if (conflicts.phoneTaken) {
        conflictMessages.add('this mobile number is already used by an existing vendor');
      }
      if (conflictMessages.isNotEmpty) {
        final joined = conflictMessages.join('; ');
        throw AuthException(
          'Cannot register vendor: ${joined[0].toUpperCase()}${joined.substring(1)}.',
        );
      }

      // 1. Create new user in Supabase Auth (duplicate emails are blocked above).
      final authResponse = await supabase.auth.signUp(
        email: cleanEmail,
        password: data.password,
        data: {
          'name': cleanOwner,
          'role': 'vendor',
          'contact_number': cleanPhone,
        },
      );

      final user = authResponse.user;
      if (user == null || (user.identities != null && user.identities!.isEmpty)) {
        throw const AuthException(
          'Cannot register vendor: An account with this email already exists.',
        );
      }

      // Ensure active session for storage uploads and table operations
      if (supabase.auth.currentSession == null) {
        try {
          await supabase.auth.signInWithPassword(
            email: cleanEmail,
            password: data.password,
          );
        } catch (_) {}
      }

      // 2. Upload store image to store-images bucket with fallback
      String imageUrl = 'https://images.unsplash.com/photo-1441986300917-64674bd600d8?w=800';
      try {
        final ext = data.storeImageFile.path.split('.').last;
        final fileName = 'vendor_${user.id}_${DateTime.now().millisecondsSinceEpoch}.$ext';
        await supabase.storage.from('store-images').upload(
              fileName,
              data.storeImageFile,
              fileOptions: const FileOptions(upsert: true),
            );
        imageUrl = supabase.storage.from('store-images').getPublicUrl(fileName);
      } catch (_) {
        // Fallback placeholder image ensures registration completes
      }

      // 3. Upsert profile with vendor role & pending status
      await supabase.from('profiles').upsert({
        'id': user.id,
        'name': cleanOwner,
        'email': cleanEmail,
        'role': 'vendor',
        'vendor_status': 'pending',
        'contact_number': cleanPhone,
        'profile_completed': true,
        'onboarding_completed': true,
      });

      // 4. Create the store record marked as not approved yet
      final storeRow = await supabase.from('stores').insert({
        'name': cleanShop,
        'image_url': imageUrl,
        'store_type': data.storeType,
        'address': data.storeType == 'physical' ? data.storeAddress.trim() : null,
        'website': data.storeType == 'online' ? data.storeAddress.trim() : null,
        'latitude': data.latitude,
        'longitude': data.longitude,
        'phone': cleanPhone,
        'description': data.storeDescription?.trim(),
        'category': data.storeCategory,
        'vendor_id': user.id,
        'is_approved': false,
      }).select().single();

      final storeId = storeRow['id'] as String;

      // 5. Create the vendor application record for Admin review
      await supabase.from('vendor_applications').insert({
        'user_id': user.id,
        'owner_name': cleanOwner,
        'email': cleanEmail,
        'contact_number': cleanPhone,
        'store_name': cleanShop,
        'store_address': data.storeAddress.trim(),
        'store_description': data.storeDescription?.trim(),
        'store_category': data.storeCategory,
        'store_type': data.storeType,
        'store_image_url': imageUrl,
        'status': 'pending',
        'store_id': storeId,
      });

      state = state.copyWith(
        isLoading: false,
        isRegistered: true,
        vendorStatus: 'pending',
      );
      return true;
    } on AuthException catch (e) {
      final lower = e.message.toLowerCase();
      final msg = (lower.contains('already registered') || e.code == 'user_already_exists')
          ? 'Cannot register vendor: This email address already exists.'
          : e.message;
      state = state.copyWith(
        isLoading: false,
        errorMessage: msg,
        isRegistered: false,
      );
      return false;
    } on PostgrestException catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.message,
        isRegistered: false,
      );
      return false;
    } on StorageException catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Storage error: ${e.message}',
        isRegistered: false,
      );
      return false;
    } catch (error) {
      final errStr = error.toString();
      String cleanMsg = errStr;
      if (errStr.contains('SocketException') ||
          errStr.contains('Connection reset') ||
          errStr.contains('AuthRetryableFetchException') ||
          errStr.contains('ClientException')) {
        cleanMsg = 'Connection error: Connection dropped. Please check your internet connection and try again.';
      } else if (errStr.contains('AuthApiException')) {
        final match = RegExp(r'message:\s*([^,)]+)').firstMatch(errStr);
        cleanMsg = match != null ? match.group(1)!.trim() : 'Authentication error';
      } else {
        cleanMsg = cleanMsg.replaceFirst(RegExp(r'^Exception:\s*'), '');
      }
      state = state.copyWith(
        isLoading: false,
        errorMessage: cleanMsg,
        isRegistered: false,
      );
      return false;
    }
  }

  Future<void> checkCurrentVendorStatus() async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      state = const VendorAuthState();
      return;
    }

    try {
      final profile = await supabase
          .from('profiles')
          .select('role, vendor_status, rejection_reason')
          .eq('id', user.id)
          .maybeSingle();

      if (profile != null) {
        state = state.copyWith(
          vendorStatus: profile['vendor_status'] as String? ?? 'none',
          rejectionReason: profile['rejection_reason'] as String?,
        );
      }
    } catch (e) {
      // Keep existing state on transient error
    }
  }

  void reset() {
    state = const VendorAuthState();
  }
}

final vendorAuthNotifierProvider =
    NotifierProvider<VendorAuthNotifier, VendorAuthState>(
  VendorAuthNotifier.new,
);
