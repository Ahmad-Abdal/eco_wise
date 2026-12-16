import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ecowise/authentication/splash_screen.dart';
import 'package:ecowise/core/widgets/double_back_exit_scope.dart';
import 'package:ecowise/user/providers/scan_providers.dart';
import 'package:ecowise/user/providers/search_results_providers.dart';
import 'package:ecowise/user/providers/wishlist_providers.dart';
import 'package:ecowise/user/screens/filters_screen.dart';
import 'package:ecowise/user/screens/product_detail_screen.dart';
import 'package:ecowise/user/screens/profile_setup_screen.dart';
import 'package:ecowise/user/screens/sign_in_screen.dart';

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

      // Only 1 store -> clear unavailable message shown, Compare buttons hidden, bottom CTA shows View Store
      expect(find.text('Store Availability & Comparison'), findsOneWidget);
      expect(find.text('This product is not available at any other store'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Compare'), findsNothing);
      expect(find.text('Compare Stores'), findsNothing);
      expect(find.text('View Store'), findsOneWidget);

      // 2 total stores -> "Available at 1 other store" + Compare button + Compare Stores CTA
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

      expect(find.text('Available at 1 other store'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Compare'), findsOneWidget);
      expect(find.text('Compare Stores'), findsOneWidget);

      // 3 total stores -> plural "Available at 2 other stores"
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isWishlistedProvider('prod-1').overrideWith((ref) async => false),
          ],
          child: const MaterialApp(
            home: ProductDetailScreen(
              product: conventionalProduct,
              initialStoreCount: 3,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Available at 2 other stores'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Compare'), findsOneWidget);
    });
  });

  group('SplashScreen navigation flow', () {
    testWidgets('tapping Get Started always opens SignInScreen instead of skipping to ProfileSetupScreen', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: SplashScreen(),
          ),
        ),
      );

      // Wait past any delayed leaf animation triggers to ensure no auto-bypass happens
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Get Started'), findsOneWidget);

      await tester.tap(find.text('Get Started'));
      await tester.pumpAndSettle();

      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.text('Welcome Back!'), findsOneWidget);
    });
  });

  group('ProfileSetupScreen back button', () {
    testWidgets('tapping back icon on Set up your profile returns to SignInScreen', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: ProfileSetupScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Set up your profile'), findsOneWidget);
      final backBtn = find.byKey(const ValueKey('profile_setup_back_btn'));
      expect(backBtn, findsOneWidget);

      await tester.tap(backBtn);
      await tester.pumpAndSettle();

      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.text('Welcome Back!'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('FiltersScreen sections', () {
    testWidgets('hides Availability / In Stock while preserving Eco Score, Price, Brand, and Material', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: FiltersScreen(initialFilters: FilterState()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Eco Score'), findsOneWidget);
      expect(find.text('Price Range'), findsOneWidget);
      expect(find.text('Apply Filters'), findsOneWidget);

      final listScrollable = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('Material'),
        200,
        scrollable: listScrollable,
      );

      expect(find.text('Brand'), findsOneWidget);
      expect(find.text('Material'), findsOneWidget);
      expect(find.text('Availability'), findsNothing);
      expect(find.text('In Stock'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
