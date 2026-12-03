import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/utils/form_validators.dart';
import '../models/store_model.dart';

class AddStoreState {
  final bool isSaving;
  final String? errorMessage;
  final bool isSaved;

  const AddStoreState({
    this.isSaving = false,
    this.errorMessage,
    this.isSaved = false,
  });

  AddStoreState copyWith({
    bool? isSaving,
    String? errorMessage,
    bool? isSaved,
  }) {
    return AddStoreState(
      isSaving: isSaving ?? this.isSaving,
      errorMessage: errorMessage,
      isSaved: isSaved ?? this.isSaved,
    );
  }
}

class AddStoreNotifier extends Notifier<AddStoreState> {
  @override
  AddStoreState build() => const AddStoreState();

  SupabaseClient get supabase => Supabase.instance.client;

  Future<void> saveStore({
    required File imageFile,
    required String name,
    required String storeType,
    String? address,
    double? latitude,
    double? longitude,
    String? phone,
    String? website,
    String? openingHours,
    String? description,
  }) async {
    state = state.copyWith(isSaving: true, errorMessage: null, isSaved: false);
    try {
      final cleanName = name.trim();
      final cleanPhone = (phone ?? '').trim();

      var shopTaken = false;
      var phoneTaken = false;
      try {
        final rpc = await supabase.rpc('check_store_uniqueness', params: {
          'p_shop_name': cleanName,
          'p_phone': cleanPhone.isEmpty ? null : cleanPhone,
        });
        if (rpc is Map) {
          shopTaken = rpc['shop_taken'] as bool? ?? false;
          phoneTaken = rpc['phone_taken'] as bool? ?? false;
        }
      } catch (_) {}

      final stores = await supabase.from('stores').select('name, phone');
      final normPhone = FormValidators.normalizePhoneForCompare(cleanPhone);
      for (final row in (stores as List<dynamic>)) {
        final m = row as Map<String, dynamic>;
        if (((m['name'] as String?) ?? '').trim().toLowerCase() == cleanName.toLowerCase()) {
          shopTaken = true;
        }
        if (normPhone.isNotEmpty &&
            FormValidators.normalizePhoneForCompare(m['phone'] as String?) == normPhone) {
          phoneTaken = true;
        }
      }

      if (shopTaken) {
        state = state.copyWith(isSaving: false, errorMessage: 'A store with this name already exists.');
        return;
      }
      if (phoneTaken) {
        state = state.copyWith(isSaving: false, errorMessage: 'This phone number is already used by another store.');
        return;
      }

      final fileExtension = imageFile.path.split('.').last;
      final fileName = '${DateTime.now().millisecondsSinceEpoch}.$fileExtension';

      await supabase.storage.from('store-images').upload(fileName, imageFile);
      final imageUrl = supabase.storage.from('store-images').getPublicUrl(fileName);

      final store = StoreModel(
        name: name,
        imageUrl: imageUrl,
        storeType: storeType,
        address: address,
        latitude: latitude,
        longitude: longitude,
        phone: phone,
        website: website,
        openingHours: openingHours,
        description: description,
      );

      await supabase.from('stores').insert(store.toMap());

      state = state.copyWith(isSaving: false, isSaved: true);
    } catch (error) {
      state = state.copyWith(isSaving: false, errorMessage: error.toString());
    }
  }

  void reset() {
    state = const AddStoreState();
  }
}

final addStoreNotifierProvider = NotifierProvider<AddStoreNotifier, AddStoreState>(
  AddStoreNotifier.new,
);