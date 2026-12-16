import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ecowise/user/providers/home_providers.dart';
import 'package:ecowise/user/providers/notifications_providers.dart';
import 'package:ecowise/user/providers/personalized_products_provider.dart';
import 'package:ecowise/user/screens/home_screen.dart';

void main() {
  const sampleProducts = [
    ScoredProduct(
      id: 'p-1',
      name: 'Clay Water Bottle',
      category: 'Kitchen Accessories',
      imageUrl: '',
      price: 1650,
      ecoScore: 99,
    ),
    ScoredProduct(
      id: 'p-2',
      name: 'Organic Hemp Jacket',
      category: 'Fashion',
      imageUrl: '',
      price: 2900,
      ecoScore: 94,
    ),
    ScoredProduct(
      id: 'p-3',
      name: 'Bamboo Laundry Detergent Sheets',
      category: 'Cleaning',
      imageUrl: '',
      price: 850,
      ecoScore: 91,
    ),
  ];

  group('filterScoredProductsByCategory', () {
    test('returns all products for All or empty, and filters case-insensitively by category', () {
      expect(filterScoredProductsByCategory(sampleProducts, 'All').length, equals(3));
      expect(filterScoredProductsByCategory(sampleProducts, '').length, equals(3));

      final fashion = filterScoredProductsByCategory(sampleProducts, 'fashion');
      expect(fashion.map((p) => p.id), equals(['p-2']));

      final kitchen = filterScoredProductsByCategory(sampleProducts, 'Kitchen Accessories');
      expect(kitchen.map((p) => p.id), equals(['p-1']));
    });
  });

  group('UserHomeScreen interactive category chips', () {
    testWidgets('selecting a category chip filters displayed products and toggling/clearing resets to All', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userDisplayNameProvider.overrideWithValue('Abdal khan'),
            userEcoScoreProvider.overrideWith((_) async => 67),
            unreadCountProvider.overrideWith((_) async => 0),
            recommendedProductsProvider.overrideWith((_) async => sampleProducts),
            homeCategoryProductsProvider('Cleaning').overrideWith(
              (_) async => filterScoredProductsByCategory(sampleProducts, 'Cleaning'),
            ),
            homeCategoryProductsProvider('Storage').overrideWith((_) async => const []),
          ],
          child: const MaterialApp(
            home: Scaffold(body: UserHomeScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Default 'All' shows recommendations
      expect(find.text('Top Recommendations for You'), findsOneWidget);
      expect(find.text('Clay Water Bottle'), findsOneWidget);
      expect(find.text('Organic Hemp Jacket'), findsOneWidget);
      expect(find.text('Bamboo Laundry Detergent Sheets'), findsOneWidget);

      // Tap 'Cleaning' chip -> filters strictly to Cleaning products
      await tester.tap(find.widgetWithText(ChoiceChip, 'Cleaning'));
      await tester.pumpAndSettle();

      expect(find.text('Best in Cleaning'), findsOneWidget);
      expect(find.text('Bamboo Laundry Detergent Sheets'), findsOneWidget);
      expect(find.text('Clay Water Bottle'), findsNothing);
      expect(find.text('Clear'), findsOneWidget);

      // Tapping active 'Cleaning' chip again toggles back to All
      await tester.tap(find.widgetWithText(ChoiceChip, 'Cleaning'));
      await tester.pumpAndSettle();

      expect(find.text('Top Recommendations for You'), findsOneWidget);
      expect(find.text('Clay Water Bottle'), findsOneWidget);

      // Tap 'Cleaning' again, then verify 'Clear' also restores All
      await tester.tap(find.widgetWithText(ChoiceChip, 'Cleaning'));
      await tester.pumpAndSettle();
      expect(find.text('Best in Cleaning'), findsOneWidget);

      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();

      expect(find.text('Top Recommendations for You'), findsOneWidget);
      expect(find.text('Clay Water Bottle'), findsOneWidget);

      // Scroll chips horizontally to 'Storage' (empty in fixture) and verify reset CTA
      final chipsScrollable = find.descendant(
        of: find.byKey(const ValueKey('home_category_chips_list')),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.widgetWithText(ChoiceChip, 'Storage'),
        200,
        scrollable: chipsScrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Storage'));
      await tester.pumpAndSettle();

      expect(find.text('No products found in Storage.'), findsOneWidget);
      expect(find.text('Show All Recommendations'), findsOneWidget);

      await tester.tap(find.text('Show All Recommendations'));
      await tester.pumpAndSettle();
      expect(find.text('Top Recommendations for You'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
