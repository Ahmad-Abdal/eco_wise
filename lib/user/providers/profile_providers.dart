import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class UserProfile {
  final String id;
  final String name;
  final String? email;
  final String? avatarUrl;
  final String? city;
  final String? bio;
  final DateTime? createdAt;
  final String role; // 'admin' | 'vendor' | 'user'
  final String vendorStatus; // 'none' | 'pending' | 'approved' | 'rejected'
  final String? rejectionReason;
  final String? contactNumber;

  const UserProfile({
    required this.id,
    required this.name,
    this.email,
    this.avatarUrl,
    this.city,
    this.bio,
    this.createdAt,
    this.role = 'user',
    this.vendorStatus = 'none',
    this.rejectionReason,
    this.contactNumber,
  });

  factory UserProfile.fromMap(Map<String, dynamic> map) => UserProfile(
        id: map['id'] as String,
        name: map['name'] as String? ?? '',
        email: map['email'] as String?,
        avatarUrl: map['avatar_url'] as String?,
        city: map['city'] as String?,
        bio: map['bio'] as String?,
        createdAt: map['created_at'] != null ? DateTime.tryParse(map['created_at'] as String) : null,
        role: map['role'] as String? ?? 'user',
        vendorStatus: map['vendor_status'] as String? ?? 'none',
        rejectionReason: map['rejection_reason'] as String?,
        contactNumber: map['contact_number'] as String?,
      );
}

/// All registered users — for the admin Users screen.
final allUsersProvider = FutureProvider.autoDispose<List<UserProfile>>((ref) async {
  final supabase = Supabase.instance.client;
  final data = await supabase.from('profiles').select().order('created_at', ascending: false);
  return (data as List).map((e) => UserProfile.fromMap(e)).toList();
});

/// Null → no profile row yet (first-time user, needs setup screen).
/// Non-null → returning user, skip straight to home.
final currentProfileProvider = FutureProvider.autoDispose<UserProfile?>((ref) async {
  final supabase = Supabase.instance.client;
  final userId = supabase.auth.currentUser?.id;
  if (userId == null) return null;

  final data = await supabase.from('profiles').select().eq('id', userId).maybeSingle();
  if (data == null) return null;
  return UserProfile.fromMap(data);
});

/// Holds the most recently fetched DB [UserProfile] so Home and Drawer render
/// the real database name immediately on frame 1 right after Sign In / Profile Setup.
class ProfileCacheNotifier extends Notifier<UserProfile?> {
  @override
  UserProfile? build() => null;

  void setProfile(UserProfile? profile) => state = profile;

  void clear() => state = null;
}

final sessionProfileCacheProvider =
    NotifierProvider<ProfileCacheNotifier, UserProfile?>(
  ProfileCacheNotifier.new,
);

class ProfileSetupState {
  final bool isSaving;
  final bool isSaved;
  final String? errorMessage;

  const ProfileSetupState({
    this.isSaving = false,
    this.isSaved = false,
    this.errorMessage,
  });

  ProfileSetupState copyWith({bool? isSaving, bool? isSaved, String? errorMessage}) =>
      ProfileSetupState(
        isSaving: isSaving ?? this.isSaving,
        isSaved: isSaved ?? this.isSaved,
        errorMessage: errorMessage,
      );
}

class ProfileSetupNotifier extends Notifier<ProfileSetupState> {
  @override
  ProfileSetupState build() => const ProfileSetupState();

  SupabaseClient get supabase => Supabase.instance.client;

  Future<void> saveProfile({
    required String name,
    File? avatarFile,
    String? city,
    String? bio,
  }) async {
    state = state.copyWith(isSaving: true, errorMessage: null);
    try {
      final userId = supabase.auth.currentUser?.id;
      final userEmail = supabase.auth.currentUser?.email;
      if (userId == null) throw Exception('No signed-in user');

      String? avatarUrl;
      if (avatarFile != null) {
        final fileExt = avatarFile.path.split('.').last;
        final fileName = '$userId.$fileExt';
        await supabase.storage.from('avatars').upload(
              fileName,
              avatarFile,
              fileOptions: const FileOptions(upsert: true),
            );
        avatarUrl = supabase.storage.from('avatars').getPublicUrl(fileName);
      }

      final savedRow = await supabase
          .from('profiles')
          .upsert({
            'id': userId,
            'name': name,
            'email': userEmail,
            'avatar_url': ?avatarUrl,
            'city': city,
            'bio': bio,
            'profile_completed': true,
          })
          .select()
          .maybeSingle();

      // Keep Supabase Auth metadata in sync so it never drifts behind `profiles.name`.
      try {
        await supabase.auth.updateUser(UserAttributes(data: {'name': name}));
      } catch (_) {}

      if (savedRow != null) {
        ref
            .read(sessionProfileCacheProvider.notifier)
            .setProfile(UserProfile.fromMap(savedRow));
      }
      ref.invalidate(currentProfileProvider);

      state = state.copyWith(isSaving: false, isSaved: true);
    } catch (error) {
      state = state.copyWith(isSaving: false, errorMessage: error.toString());
    }
  }
}

final profileSetupNotifierProvider =
    NotifierProvider.autoDispose<ProfileSetupNotifier, ProfileSetupState>(
  ProfileSetupNotifier.new,
);