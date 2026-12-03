import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ecowise/core/widgets/double_back_exit_scope.dart';
import 'package:ecowise/user/providers/scan_providers.dart';
import 'package:ecowise/user/providers/wishlist_providers.dart';
import 'package:ecowise/user/screens/product_detail_screen.dart';

void main() {
  group('DoubleBackExitScope', () {
    testWidgets('returns from sub-tab to home on 1st back and asks confirmation dialog on 2nd back', (tester) async {
      var tab = 4; // e.g., Wishlist or Analytics

      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) => DoubleBackExitScope(
              isOnHomeTab: tab == 0,
              onNavigateHomeTab: () => setState(() => tab = 0),
              child: Scaffold(
                body: Center(child: Text('Tab $tab')),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Tab 4'), findsOneWidget);

      // 1st Back press from sub-tab -> returns to Tab 0 & shows warning SnackBar (no dialog yet)
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(tab, equals(0));
      expect(find.text('Tab 0'), findsOneWidget);
      expect(find.text('Press back again to close EcoWise'), findsOneWidget);
      expect(find.text('Close EcoWise?'), findsNothing);

      // 2nd Back press -> opens confirmation dialog "Do you want to close the app?"
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Close EcoWise?'), findsOneWidget);
      expect(find.text('Do you want to close the app?'), findsOneWidget);

      // Tapping Cancel dismisses dialog and stays on Tab 0
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Close EcoWise?'), findsNothing);
      expect(find.text('Tab 0'), findsOneWidget);
    });

    testWidgets('on home tab requires two back presses before showing exit confirmation dialog', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: DoubleBackExitScope(
            child: Scaffold(body: Center(child: Text('Home'))),
          ),
        ),
      );

      // 1st Back press warns without closing or showing dialog
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text('Press back again to close EcoWise'), findsOneWidget);
      expect(find.text('Close EcoWise?'), findsNothing);

      // 2nd Back press shows confirmation dialog
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Close EcoWise?'), findsOneWidget);
    });
  });

  group('confirmSignOut', () {
    testWidgets('prompts before signing out and respects Cancel vs Confirm', (tester) async {
      bool? lastResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () async {
                  lastResult = await confirmSignOut(ctx, confirmLabel: 'Log Out');
                },
                child: const Text('Logout'),
              ),
            ),
          ),
        ),
      );

      // Cancel keeps user signed in
      await tester.tap(find.text('Logout'));
      await tester.pumpAndSettle();
      expect(find.text('Sign Out?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(lastResult, isFalse);

      // Confirm allows logout
      await tester.tap(find.text('Logout'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Log Out'));
      await tester.pumpAndSettle();
      expect(lastResult, isTrue);
    });
  });

  group('ProductDetailScreen complete sustainability details', () {
    testWidgets('shows all 5 sustainability details without hiding or truncating conventional attributes', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const conventionalProduct = ProductDetail(
        id: 'prod-1',
        storeId: 'store-1',
        name: 'Plastic Coffee Cups',
        imageUrl: '',
        price: 290,
        brand: 'CupQuick',
        category: 'Dining',
        productType: 'Cups & Mugs',
        description: 'Single-use white polystyrene disposable hot drink cups.',
        material: 'Conventional plastic',
        recyclable: 'No',
        reusable: 'No',
        certification: 'Explicitly conventional/non-organic',
        packaging: 'High',
        ecoScore: 10,
        store: StoreSummary(
          id: 'store-1',
          name: 'Central Mart',
          storeType: 'online',
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isWishlistedProvider('prod-1').overrideWith((ref) async => false),
          ],
          child: const MaterialApp(
            home: ProductDetailScreen(
              product: conventionalProduct,
              initialStoreCount: 1,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('5/5 Factors'), findsOneWidget);
      expect(find.text('Conventional plastic'), findsOneWidget);
      expect(find.text('Explicitly conventional/non-organic'), findsOneWidget);
      expect(find.text('High'), findsOneWidget);
      expect(find.text('No'), findsNWidgets(2));
      expect(find.text('MATERIAL'), findsOneWidget);
      expect(find.text('REUSABLE'), findsOneWidget);
      expect(find.text('RECYCLABLE'), findsOneWidget);
      expect(find.text('PACKAGING'), findsOneWidget);
      expect(find.text('CERTIFICATION'), findsOneWidget);
      expect(find.text('10/100'), findsOneWidget);

      // Only 1 store -> Compare card is hidden and bottom CTA shows View Store
      expect(find.text('Tap to compare store prices & eco scores'), findsNothing);
      expect(find.text('Compare Prices'), findsNothing);
      expect(find.text('View Store'), findsOneWidget);

      // Multiple stores -> Compare card + Compare Prices CTA appear
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isWishlistedProvider('prod-1').overrideWith((ref) async => false),
          ],
          child: const MaterialApp(
            home: ProductDetailScreen(
              product: conventionalProduct,
              initialStoreCount: 2,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Available at 2 stores'), findsOneWidget);
      expect(find.text('Compare'), findsOneWidget);
      expect(find.text('Compare Prices'), findsOneWidget);
    });
  });
}
