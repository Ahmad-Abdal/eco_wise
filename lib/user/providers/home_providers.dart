import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'personalized_products_provider.dart';
import 'profile_providers.dart';

/// Personalized recommendations — scores products against the user's
/// onboarding preferences (categories, sustainability priorities,
/// price band). Falls back to a plain eco-score ranking automatically
/// when the user skipped onboarding or set no preferences.
final recommendedProductsProvider = FutureProvider.autoDispose<List<ScoredProduct>>((ref) async {
  return fetchPersonalizedProducts(limit: 20);
});

/// Fetches products for a selected Home category chip sorted highest Eco-Score first.
final homeCategoryProductsProvider =
    FutureProvider.autoDispose.family<List<ScoredProduct>, String>((ref, category) async {
  final clean = category.trim();
  if (clean.isEmpty || clean == 'All') {
    return ref.watch(recommendedProductsProvider.future);
  }

  final supabase = Supabase.instance.client;
  final rows = await supabase
      .from('products')
      .select()
      .ilike('category', clean)
      .order('eco_score', ascending: false)
      .limit(30);

  return (rows as List<dynamic>).map((raw) {
    final row = raw as Map<String, dynamic>;
    return ScoredProduct(
      id: row['id'] as String,
      name: row['name'] as String? ?? 'Unnamed product',
      brand: row['brand'] as String?,
      category: row['category'] as String?,
      imageUrl: row['image_url'] as String? ?? '',
      price: ((row['price'] as num?) ?? 0).toDouble(),
      ecoScore: ((row['eco_score'] as num?) ?? 0).toInt(),
    );
  }).toList();
});

/// Pure filter helper matching products against [selectedCategory] ('All' returns all).
List<ScoredProduct> filterScoredProductsByCategory(
  List<ScoredProduct> products,
  String selectedCategory,
) {
  final clean = selectedCategory.trim().toLowerCase();
  if (clean.isEmpty || clean == 'all') return products;
  return products
      .where((p) => (p.category ?? '').trim().toLowerCase() == clean)
      .toList();
}

/// User's own eco score. Returns null until the interaction-tracking
/// engine (user_product_interactions table + scoring) is built —
/// UI shows "Not calculated yet" in that case rather than a fake number.
/// User's Eco-Score = average eco_score of the distinct products they scanned.
/// Returns null until they've scanned at least 3 different products.
final userEcoScoreProvider = FutureProvider.autoDispose<int?>((ref) async {
  final supabase = Supabase.instance.client;
  final userId = supabase.auth.currentUser?.id;
  if (userId == null) return null;

  // 1. Which products has this user scanned?
  final scanRows = await supabase
      .from('scans')
      .select('product_id')
      .eq('user_id', userId);

  final productIds = (scanRows as List)
      .map((row) => row['product_id']?.toString())
      .whereType<String>()
      .toSet() // each product counted once
      .toList();

  if (productIds.length < 3) return null;

  // 2. Get their eco scores and average them.
  final productRows = await supabase
      .from('products')
      .select('eco_score')
      .inFilter('id', productIds);

  final scores = (productRows as List)
      .map((row) => (row['eco_score'] as num?)?.toDouble())
      .whereType<double>()
      .toList();

  if (scores.isEmpty) return null;
  return (scores.reduce((a, b) => a + b) / scores.length).round();
});

/// Resolves the user's display name strictly from the DB profile first,
/// falling back to [cachedProfile] (only if it belongs to [currentUserId]) so
/// the real DB name shows on the very first frame without flashing stale auth metadata.
String? resolveUserDisplayName({
  required UserProfile? loadedProfile,
  required bool isProfileLoading,
  required UserProfile? cachedProfile,
  required String? currentUserId,
  required String? authMetadataName,
}) {
  final dbName = loadedProfile?.name.trim();
  if (dbName != null && dbName.isNotEmpty) return dbName;

  if (cachedProfile != null &&
      currentUserId != null &&
      cachedProfile.id == currentUserId) {
    final cachedName = cachedProfile.name.trim();
    if (cachedName.isNotEmpty) return cachedName;
  }

  // Wait for the DB profile query rather than flashing stale signup metadata.
  if (isProfileLoading) return null;

  final meta = authMetadataName?.trim();
  return (meta != null && meta.isNotEmpty) ? meta : null;
}

/// Provides the effective [UserProfile] immediately using [sessionProfileCacheProvider]
/// when its user id matches the signed-in user until [currentProfileProvider] resolves.
final effectiveCurrentProfileProvider = Provider.autoDispose<UserProfile?>((ref) {
  final profileAsync = ref.watch(currentProfileProvider);
  final live = profileAsync.asData?.value;
  if (live != null) return live;

  String? currentUserId;
  try {
    currentUserId = Supabase.instance.client.auth.currentUser?.id;
  } catch (_) {}

  final cached = ref.watch(sessionProfileCacheProvider);
  if (cached != null && currentUserId != null && cached.id == currentUserId) {
    return cached;
  }
  return null;
});

final userDisplayNameProvider = Provider.autoDispose<String?>((ref) {
  final profileAsync = ref.watch(currentProfileProvider);
  final cached = ref.watch(sessionProfileCacheProvider);

  String? currentUserId;
  String? authMetaName;
  try {
    final user = Supabase.instance.client.auth.currentUser;
    currentUserId = user?.id;
    authMetaName = user?.userMetadata?['name'] as String?;
  } catch (_) {}

  return resolveUserDisplayName(
    loadedProfile: profileAsync.asData?.value,
    isProfileLoading: profileAsync.isLoading,
    cachedProfile: cached,
    currentUserId: currentUserId,
    authMetadataName: authMetaName,
  );
});