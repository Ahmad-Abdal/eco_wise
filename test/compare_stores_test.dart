import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ecowise/user/providers/compare_prices_providers.dart';
import 'package:ecowise/user/providers/scan_providers.dart';
import 'package:ecowise/user/screens/compare_prices_screen.dart';

ProductDetail _makeOfferProduct({
  required String id,
  required String storeId,
  required String storeName,
  String storeType = 'physical',
  String name = 'Bamboo Water Bottle',
  required double price,
  required int ecoScore,
  double? lat,
  double? lng,
  String? website,
  String? address,
}) {
  return ProductDetail(
    id: id,
    storeId: storeId,
    name: name,
    imageUrl: '',
    price: price,
    brand: 'EcoBrand',
    category: 'Kitchen Accessories',
    material: 'Organic Bamboo',
    recyclable: 'Yes',
    reusable: 'Yes',
    certification: 'FSC',
    packaging: 'Cardboard',
    ecoScore: ecoScore,
    store: StoreSummary(
      id: storeId,
      name: storeName,
      storeType: storeType,
      latitude: lat,
      longitude: lng,
      website: website,
      address: address,
    ),
  );
}

void main() {
  final offerOriginal = StoreOffer(
    product: _makeOfferProduct(
      id: 'p-1',
      storeId: 's-1',
      storeName: 'Green Mart',
      price: 1500,
      ecoScore: 72,
      lat: 31.50,
      lng: 74.30,
      address: 'Gulberg III, Lahore',
    ),
    distanceKm: 1.8,
  );

  final offerHighEco = StoreOffer(
    product: _makeOfferProduct(
      id: 'p-2',
      storeId: 's-2',
      storeName: 'Pure Earth Store',
      price: 1650,
      ecoScore: 94,
      lat: 31.55,
      lng: 74.35,
      address: 'DHA Phase 5, Lahore',
    ),
    distanceKm: 8.4,
  );

  final offerOnlineCheap = StoreOffer(
    product: _makeOfferProduct(
      id: 'p-3',
      storeId: 's-3',
      storeName: 'EcoBazaar Online',
      storeType: 'online',
      price: 1100,
      ecoScore: 84,
      website: 'https://ecobazaar.pk',
    ),
    distanceKm: null,
  );

  final sampleResult = CompareResult(
    offers: [offerOriginal, offerHighEco, offerOnlineCheap],
    originalPrice: 1500,
  );

  group('Comparison logic & filters', () {
    test('normalizeComparableName ignores casing and extra whitespace', () {
      expect(
        normalizeComparableName('  Bamboo   Water Bottle '),
        equals('bamboo water bottle'),
      );
    });

    test('CompareResult computes best eco, best price, nearest, otherStoreCount, and savings', () {
      expect(sampleResult.otherStoreCountFor('s-1'), equals(2));
      expect(sampleResult.bestEcoOffer?.product.storeId, equals('s-2'));
      expect(sampleResult.bestPriceOffer?.product.storeId, equals('s-3'));
      expect(sampleResult.nearestOffer?.product.storeId, equals('s-1'));
      expect(sampleResult.savingsAmount, equals(400));
      expect(sampleResult.savingsPercent?.round(), equals(27));
    });

    test('filterAndSortOffers sorts by ecoScore, price, and distance accurately', () {
      final byEco = filterAndSortOffers(sampleResult.offers, sort: ComparisonSort.byEcoScore);
      expect(byEco.map((o) => o.product.storeId), equals(['s-2', 's-3', 's-1']));

      final byPrice = filterAndSortOffers(sampleResult.offers, sort: ComparisonSort.byPrice);
      expect(byPrice.map((o) => o.product.storeId), equals(['s-3', 's-1', 's-2']));

      final byDist = filterAndSortOffers(sampleResult.offers, sort: ComparisonSort.byDistance);
      expect(byDist.map((o) => o.product.storeId), equals(['s-1', 's-2', 's-3']));
    });

    test('filterAndSortOffers filters by minEcoScore, maxPrice, maxDistanceKm, and storeType', () {
      final eco80Plus = filterAndSortOffers(
        sampleResult.offers,
        sort: ComparisonSort.byPrice,
        filter: const ComparisonFilter(minEcoScore: 80),
      );
      expect(eco80Plus.map((o) => o.product.storeId), equals(['s-3', 's-2']));

      final nearbyAndBudget = filterAndSortOffers(
        sampleResult.offers,
        sort: ComparisonSort.byEcoScore,
        filter: const ComparisonFilter(maxDistanceKm: 5, maxPrice: 1550),
      );
      expect(nearbyAndBudget.map((o) => o.product.storeId), equals(['s-1']));

      final onlineOnly = filterAndSortOffers(
        sampleResult.offers,
        sort: ComparisonSort.byEcoScore,
        filter: const ComparisonFilter(storeType: 'online'),
      );
      expect(onlineOnly.map((o) => o.product.storeId), equals(['s-3']));
    });
  });

  group('ComparePricesScreen widget behavior', () {
    testWidgets('supports sorting by Eco Score, Price, Distance and interactive filtering without overflow', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: ComparePricesScreen(
              originalProduct: offerOriginal.product,
              initialResult: sampleResult,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Header + highlights strip + default Eco Score sort shows all 3 stores
      expect(find.text('Compare Stores'), findsOneWidget);
      expect(find.text('Available at 2 other stores (3 total)'), findsOneWidget);
      expect(find.text('Showing 3 of 3 stores'), findsOneWidget);
      expect(find.text('Highest Eco Score first'), findsOneWidget);
      expect(find.text('Pure Earth Store'), findsWidgets);

      // Switch sort to Price and verify label updates
      await tester.tap(find.byKey(const ValueKey('compare_sort_byPrice')));
      await tester.pumpAndSettle();
      expect(find.text('Lowest price first'), findsOneWidget);

      // Switch sort to Distance
      await tester.tap(find.byKey(const ValueKey('compare_sort_byDistance')));
      await tester.pumpAndSettle();
      expect(find.text('Nearest store first'), findsOneWidget);

      // Apply quick Eco 80+ filter -> Green Mart (eco 72) filtered out
      await tester.tap(find.widgetWithText(ChoiceChip, 'Eco 80+'));
      await tester.pumpAndSettle();
      expect(find.text('Showing 2 of 3 stores'), findsOneWidget);

      // Open detailed Filters panel and choose Online -> only EcoBazaar Online remains
      await tester.tap(find.widgetWithText(ChoiceChip, 'Filters (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Filter by Your Preferences'), findsOneWidget);

      final onlineChip = find.widgetWithText(ChoiceChip, 'Online').last;
      await tester.ensureVisible(onlineChip);
      await tester.pumpAndSettle();
      await tester.tap(onlineChip);
      await tester.pumpAndSettle();
      expect(find.text('Showing 1 of 3 stores'), findsOneWidget);

      // Combine <= 5 km distance filter with Eco 80+ & Online -> empty filtered state + Reset Filters
      final within5Chip = find.widgetWithText(ChoiceChip, '<= 5 km');
      await tester.ensureVisible(within5Chip);
      await tester.pumpAndSettle();
      await tester.tap(within5Chip);
      await tester.pumpAndSettle();
      expect(find.text('Showing 0 of 3 stores'), findsOneWidget);
      expect(find.text('No stores match your selected filters.'), findsOneWidget);

      final resetBtn = find.widgetWithText(ElevatedButton, 'Reset Filters');
      await tester.ensureVisible(resetBtn);
      await tester.pumpAndSettle();
      await tester.tap(resetBtn);
      await tester.pumpAndSettle();
      expect(find.text('Showing 3 of 3 stores'), findsOneWidget);

      final mainScrollable = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('Best deal at EcoBazaar Online: save Rs. 400 (27%)'),
        250,
        scrollable: mainScrollable,
      );
      expect(find.text('Best deal at EcoBazaar Online: save Rs. 400 (27%)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
