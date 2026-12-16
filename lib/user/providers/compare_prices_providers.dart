import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'scan_providers.dart';

/// How store offers are ordered on the comparison screen.
enum ComparisonSort { byEcoScore, byPrice, byDistance }

/// User-selected interest filters for store comparison.
class ComparisonFilter {
  final int minEcoScore;
  final double? maxPrice;
  final double? maxDistanceKm;
  final String storeType; // 'all', 'physical', 'online'

  const ComparisonFilter({
    this.minEcoScore = 0,
    this.maxPrice,
    this.maxDistanceKm,
    this.storeType = 'all',
  });

  bool get isActive =>
      minEcoScore > 0 ||
      maxPrice != null ||
      maxDistanceKm != null ||
      storeType != 'all';

  int get activeCount {
    var count = 0;
    if (minEcoScore > 0) count++;
    if (maxPrice != null) count++;
    if (maxDistanceKm != null) count++;
    if (storeType != 'all') count++;
    return count;
  }

  ComparisonFilter copyWith({
    int? minEcoScore,
    double? maxPrice,
    bool clearMaxPrice = false,
    double? maxDistanceKm,
    bool clearMaxDistanceKm = false,
    String? storeType,
  }) {
    return ComparisonFilter(
      minEcoScore: minEcoScore ?? this.minEcoScore,
      maxPrice: clearMaxPrice ? null : (maxPrice ?? this.maxPrice),
      maxDistanceKm: clearMaxDistanceKm ? null : (maxDistanceKm ?? this.maxDistanceKm),
      storeType: storeType ?? this.storeType,
    );
  }
}

class StoreOffer {
  final ProductDetail product;
  double? distanceKm;

  StoreOffer({required this.product, this.distanceKm});
}

class CompareResult {
  final List<StoreOffer> offers;
  final double originalPrice;

  const CompareResult({required this.offers, required this.originalPrice});

  bool get hasAlternatives => offers.length > 1;

  int otherStoreCountFor(String currentStoreId) {
    final trimmedCurrent = currentStoreId.trim();
    if (trimmedCurrent.isEmpty) {
      return offers.length > 1 ? offers.length - 1 : 0;
    }
    return offers.where((o) => o.product.storeId.trim() != trimmedCurrent).length;
  }

  bool get hasAnyDistances => offers.any((o) => o.distanceKm != null);

  double get minPrice {
    if (offers.isEmpty) return 0;
    return offers.map((o) => o.product.price).reduce((a, b) => a < b ? a : b);
  }

  double get maxPrice {
    if (offers.isEmpty) return 0;
    return offers.map((o) => o.product.price).reduce((a, b) => a > b ? a : b);
  }

  StoreOffer? get bestPriceOffer {
    if (offers.isEmpty) return null;
    return offers.reduce((a, b) {
      if (a.product.price != b.product.price) {
        return a.product.price < b.product.price ? a : b;
      }
      return a.product.ecoScore >= b.product.ecoScore ? a : b;
    });
  }

  StoreOffer? get bestEcoOffer {
    if (offers.isEmpty) return null;
    return offers.reduce((a, b) {
      if (a.product.ecoScore != b.product.ecoScore) {
        return a.product.ecoScore > b.product.ecoScore ? a : b;
      }
      return a.product.price <= b.product.price ? a : b;
    });
  }

  StoreOffer? get nearestOffer {
    final withDistance = offers.where((o) => o.distanceKm != null).toList();
    if (withDistance.isEmpty) return null;
    return withDistance.reduce((a, b) {
      if (a.distanceKm! != b.distanceKm!) {
        return a.distanceKm! < b.distanceKm! ? a : b;
      }
      return a.product.ecoScore >= b.product.ecoScore ? a : b;
    });
  }

  double? get savingsAmount {
    final best = bestPriceOffer;
    if (best == null || best.product.price >= originalPrice) return null;
    return originalPrice - best.product.price;
  }

  double? get savingsPercent {
    final savings = savingsAmount;
    if (savings == null || originalPrice == 0) return null;
    return (savings / originalPrice) * 100;
  }
}

/// Normalizes a product name so minor whitespace or casing differences across
/// stores still match as the same product.
String normalizeComparableName(String raw) {
  return raw.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
}

/// Applies Eco-Score, max price, max distance, and store type filters to offers.
List<StoreOffer> filterOffers(List<StoreOffer> offers, ComparisonFilter filter) {
  return offers.where((offer) {
    if (offer.product.ecoScore < filter.minEcoScore) return false;
    if (filter.maxPrice != null && offer.product.price > filter.maxPrice!) {
      return false;
    }
    if (filter.maxDistanceKm != null) {
      final dist = offer.distanceKm;
      if (dist == null || dist > filter.maxDistanceKm!) return false;
    }
    if (filter.storeType != 'all') {
      final type = offer.product.store.storeType.trim().toLowerCase();
      if (filter.storeType == 'online' && type != 'online') return false;
      if (filter.storeType == 'physical' && type == 'online') return false;
    }
    return true;
  }).toList();
}

/// Orders store offers by Eco-Score, Price, or Distance with deterministic tie-breakers.
List<StoreOffer> sortOffers(List<StoreOffer> offers, ComparisonSort sort) {
  final copy = List<StoreOffer>.from(offers);
  int compareDistances(StoreOffer a, StoreOffer b) {
    final aDist = a.distanceKm ?? double.infinity;
    final bDist = b.distanceKm ?? double.infinity;
    return aDist.compareTo(bDist);
  }

  copy.sort((a, b) {
    switch (sort) {
      case ComparisonSort.byEcoScore:
        final ecoCmp = b.product.ecoScore.compareTo(a.product.ecoScore);
        if (ecoCmp != 0) return ecoCmp;
        final priceCmp = a.product.price.compareTo(b.product.price);
        if (priceCmp != 0) return priceCmp;
        return compareDistances(a, b);
      case ComparisonSort.byPrice:
        final priceCmp = a.product.price.compareTo(b.product.price);
        if (priceCmp != 0) return priceCmp;
        final ecoCmp = b.product.ecoScore.compareTo(a.product.ecoScore);
        if (ecoCmp != 0) return ecoCmp;
        return compareDistances(a, b);
      case ComparisonSort.byDistance:
        final distCmp = compareDistances(a, b);
        if (distCmp != 0) return distCmp;
        final ecoCmp = b.product.ecoScore.compareTo(a.product.ecoScore);
        if (ecoCmp != 0) return ecoCmp;
        return a.product.price.compareTo(b.product.price);
    }
  });
  return copy;
}

/// Convenience helper combining filtering and sorting for store comparison.
List<StoreOffer> filterAndSortOffers(
  List<StoreOffer> offers, {
  required ComparisonSort sort,
  ComparisonFilter filter = const ComparisonFilter(),
}) {
  return sortOffers(filterOffers(offers, filter), sort);
}

SupabaseClient get _supabase => Supabase.instance.client;

const _productWithStoreSelect =
    '*, stores(id, name, store_type, address, phone, website, latitude, longitude)';

String _escapeLikePattern(String input) {
  return input
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');
}

/// Finds offers for [original] across all stores (one offer per store).
/// Set [includeDistances] to false when checking store count quickly on
/// the product detail screen so location lookup does not delay availability checks.
Future<CompareResult> fetchPriceComparison(
  ProductDetail original, {
  bool includeDistances = true,
}) async {
  final targetName = normalizeComparableName(original.name);
  if (targetName.isEmpty) {
    return CompareResult(
      offers: [StoreOffer(product: original)],
      originalPrice: original.price,
    );
  }

  try {
    final escaped = _escapeLikePattern(original.name.trim());
    final response = await _supabase
        .from('products')
        .select(_productWithStoreSelect)
        .ilike('name', '%$escaped%');

    final byStore = <String, ProductDetail>{};
    for (final row in (response as List<dynamic>)) {
      final product = ProductDetail.fromMap(row as Map<String, dynamic>);
      if (normalizeComparableName(product.name) != targetName) continue;
      final storeKey = product.storeId.trim();
      if (storeKey.isEmpty) continue;
      // Preserve the opened listing itself for its store; otherwise keep one per store.
      if (!byStore.containsKey(storeKey) || product.id == original.id) {
        byStore[storeKey] = product;
      }
    }

    // Ensure the currently viewed product/store is represented cleanly.
    final origStoreKey = original.storeId.trim();
    if (origStoreKey.isNotEmpty && !byStore.containsKey(origStoreKey)) {
      byStore[origStoreKey] = original;
    }

    final offers = byStore.values.map((p) => StoreOffer(product: p)).toList();
    if (offers.isEmpty) {
      offers.add(StoreOffer(product: original));
    }

    if (includeDistances && offers.length > 1) {
      await _attachDistances(offers);
    }

    return CompareResult(offers: offers, originalPrice: original.price);
  } catch (error) {
    debugPrint('fetchPriceComparison failed: $error');
    return CompareResult(
      offers: [StoreOffer(product: original)],
      originalPrice: original.price,
    );
  }
}

Future<void> _attachDistances(List<StoreOffer> offers) async {
  try {
    final hasPermission = await _ensureLocationPermission();
    if (!hasPermission) return;

    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium),
    );

    for (final offer in offers) {
      final store = offer.product.store;
      // Online stores (or any store missing coordinates) simply have
      // no distance to show — not an error, just nothing to compute.
      if (store.latitude == null || store.longitude == null) continue;
      offer.distanceKm = Geolocator.distanceBetween(
            position.latitude,
            position.longitude,
            store.latitude!,
            store.longitude!,
          ) /
          1000;
    }
  } catch (error) {
    debugPrint('Distance lookup failed (showing prices without distance): $error');
  }
}

Future<bool> _ensureLocationPermission() async {
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  return permission == LocationPermission.always || permission == LocationPermission.whileInUse;
}
