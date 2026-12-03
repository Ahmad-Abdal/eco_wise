import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ecowise/admin/models/product.dart';
import 'package:ecowise/admin/providers/admin_vendor_providers.dart';
import 'package:ecowise/admin/providers/analytics_providers.dart';
import 'package:ecowise/admin/providers/dashboard_providers.dart';
import 'package:ecowise/admin/screens/admin_analytics_screen.dart';
import 'package:ecowise/admin/screens/admin_dashboard_screen.dart';

void main() {
  group('Admin Recent Activity helpers', () {
    test('formatActivityTimeAgo formats minutes, hours, days, and older dates accurately', () {
      final now = DateTime.utc(2026, 12, 2, 12, 0);
      expect(formatActivityTimeAgo(now.subtract(const Duration(seconds: 30)), now: now), equals('Just now'));
      expect(formatActivityTimeAgo(now.subtract(const Duration(minutes: 18)), now: now), equals('18m ago'));
      expect(formatActivityTimeAgo(now.subtract(const Duration(hours: 5)), now: now), equals('5h ago'));
      expect(formatActivityTimeAgo(now.subtract(const Duration(days: 3)), now: now), equals('3d ago'));
      expect(
        formatActivityTimeAgo(DateTime.utc(2026, 11, 20, 9, 0), now: now),
        matches(RegExp(r'^Nov 2[01]$')),
      );
    });

    test('mergeAndSortActivities orders newest first across all activity types and caps at limit', () {
      final now = DateTime.utc(2026, 12, 2, 12, 0);
      final items = mergeAndSortActivities(
        [
          (
            type: ActivityType.userJoined,
            title: 'Sara joined EcoWise',
            subtitle: 'New member',
            timestamp: now.subtract(const Duration(hours: 4)),
          ),
          (
            type: ActivityType.productScanned,
            title: 'Ali scanned Bamboo Straw',
            subtitle: 'User product scan',
            timestamp: now.subtract(const Duration(minutes: 10)),
          ),
          (
            type: ActivityType.supportTicket,
            title: 'Ticket: Store delivery',
            subtitle: 'From Bilal',
            timestamp: now.subtract(const Duration(hours: 1)),
          ),
          (
            type: ActivityType.productAdded,
            title: 'Product added: Hemp Bag',
            subtitle: 'Eco Score 90/100',
            timestamp: now.subtract(const Duration(days: 2)),
          ),
        ],
        limit: 3,
        now: now,
      );

      expect(items.length, equals(3));
      expect(items[0].title, equals('Ali scanned Bamboo Straw'));
      expect(items[0].timeAgo, equals('10m ago'));
      expect(items[1].title, equals('Ticket: Store delivery'));
      expect(items[2].title, equals('Sara joined EcoWise'));
    });
  });

  group('Admin Analytics bucketing & scan helpers', () {
    final now = DateTime(2026, 12, 2, 15, 30);

    final joinDates = [
      DateTime(2026, 12, 2, 9, 0),   // today (08h bucket)
      DateTime(2026, 12, 2, 14, 0),  // today (12h bucket)
      DateTime(2026, 11, 30, 11, 0), // 2 days ago (thisWeek + thisMonth)
      DateTime(2026, 11, 15, 16, 0), // 17 days ago (thisMonth)
      DateTime(2026, 10, 10, 12, 0), // allTime only
    ];

    test('countEventsInPeriod matches Today, This Week, This Month, and All Time', () {
      expect(countEventsInPeriod(joinDates, AnalyticsPeriod.today, now: now), equals(2));
      expect(countEventsInPeriod(joinDates, AnalyticsPeriod.thisWeek, now: now), equals(3));
      expect(countEventsInPeriod(joinDates, AnalyticsPeriod.thisMonth, now: now), equals(4));
      expect(countEventsInPeriod(joinDates, AnalyticsPeriod.allTime, now: now), equals(5));
    });

    test('buildDateBuckets preserves exact event totals across all periods', () {
      for (final period in AnalyticsPeriod.values) {
        final buckets = buildDateBuckets(joinDates, period, now: now);
        final sum = buckets.fold<int>(0, (acc, b) => acc + b.count);
        expect(sum, equals(countEventsInPeriod(joinDates, period, now: now)));
        expect(buckets.length, greaterThanOrEqualTo(6));
      }
    });

    test('computeMostScannedProducts aggregates scan frequency descending', () {
      final products = <String, Product>{
        'p1': const Product(
          id: 'p1',
          storeId: 's1',
          name: 'Bamboo Bottle',
          price: 1200,
          imageUrl: '',
          material: 'Bamboo',
          recyclable: 'yes',
          reusable: 'yes',
          certification: 'verified',
          packaging: 'low',
          ecoScore: 92,
        ),
        'p2': const Product(
          id: 'p2',
          storeId: 's1',
          name: 'Cotton Tote',
          price: 600,
          imageUrl: '',
          material: 'Cotton',
          recyclable: 'yes',
          reusable: 'yes',
          certification: 'verified',
          packaging: 'low',
          ecoScore: 86,
        ),
      };

      final scans = [
        {'product_id': 'p2'},
        {'product_id': 'p1'},
        {'product_id': 'p1'},
        {'product_id': 'p1'},
        {'product_id': 'missing-id'},
      ];

      final topScanned = computeMostScannedProducts(scans, products);
      expect(topScanned.length, equals(2));
      expect(topScanned[0].name, equals('Bamboo Bottle'));
      expect(topScanned[0].scanCount, equals(3));
      expect(topScanned[1].name, equals('Cotton Tote'));
      expect(topScanned[1].scanCount, equals(1));
    });
  });

  group('Admin Analytics & Dashboard UI rendering', () {
    testWidgets('AdminAnalyticsScreen plots real user joins, scan bars, and switches periods without overflow', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final now = DateTime.now();
      final snapshot = AnalyticsSnapshot(
        userCount: 26,
        productCount: 95,
        storeCount: 12,
        totalScanCount: 7,
        successfulScanCount: 7,
        uniqueScannerCount: 4,
        userJoinDates: [
          now.subtract(const Duration(days: 10)),
          now.subtract(const Duration(days: 4)),
          now.subtract(const Duration(days: 4)),
          now.subtract(const Duration(days: 1)),
          now,
        ],
        scanDates: [
          now.subtract(const Duration(days: 3)),
          now.subtract(const Duration(days: 1)),
          now,
          now,
        ],
        categoryBreakdown: const [
          CategoryShare(category: 'Kitchen', count: 40, percent: 42),
          CategoryShare(category: 'Personal Care', count: 30, percent: 32),
        ],
        topRatedProducts: const [
          Product(
            id: 'p1',
            storeId: 's1',
            name: 'Terracotta Water Bottle',
            price: 900,
            imageUrl: '',
            material: 'Clay',
            recyclable: 'yes',
            reusable: 'yes',
            certification: 'verified',
            packaging: 'low',
            ecoScore: 98,
          ),
        ],
        mostScannedProducts: const [
          MostScannedProduct(
            id: 'p1',
            name: 'Terracotta Water Bottle',
            scanCount: 5,
            ecoScore: 98,
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            analyticsSnapshotProvider.overrideWith((_) async => snapshot),
          ],
          child: const MaterialApp(home: AdminAnalyticsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('26'), findsOneWidget);
      expect(find.text('7'), findsWidgets);
      expect(find.text('95'), findsOneWidget);
      expect(find.text('User Joining Growth'), findsOneWidget);
      expect(find.text('Scan Activity'), findsOneWidget);
      expect(find.text('Most Scanned Products'), findsOneWidget);
      expect(find.text('5 scans'), findsOneWidget);

      // Switch period to Today via dropdown
      await tester.tap(find.byType(DropdownButton<AnalyticsPeriod>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Today').last);
      await tester.pumpAndSettle();

      expect(find.text('+1 joined'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('AdminDashboardScreen displays only newest 3 activity cards and opens full list via See All', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final activities = [
        const ActivityItem(
          type: ActivityType.supportTicket,
          title: 'Ticket: Store link',
          subtitle: 'From Abdal khan · Store: WBM Home',
          timeAgo: '31m ago',
        ),
        const ActivityItem(
          type: ActivityType.productScanned,
          title: 'Ali scanned Bamboo Straws',
          subtitle: 'User product scan',
          timeAgo: '1h ago',
        ),
        const ActivityItem(
          type: ActivityType.userJoined,
          title: 'Zara joined EcoWise',
          subtitle: 'New member · zara@gmail.com',
          timeAgo: '2h ago',
        ),
        const ActivityItem(
          type: ActivityType.productAdded,
          title: 'Product added: Eco Soap',
          subtitle: 'Eco Score 88/100',
          timeAgo: '5h ago',
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            adminDisplayNameProvider.overrideWithValue('Eco Admin'),
            dashboardStatsProvider.overrideWith(
              (_) async => const DashboardStats(
                storeCount: 12,
                productCount: 95,
                userCount: 26,
                scanCount: 7,
              ),
            ),
            recentActivityProvider.overrideWith((_) async => activities),
            pendingVendorCountProvider.overrideWith((_) async => 1),
            storeDeletionRequestsProvider.overrideWith((_) async => const []),
          ],
          child: const MaterialApp(
            home: Scaffold(body: AdminDashboardScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Dashboard shows only newest 3 + See All
      expect(find.text('See All'), findsOneWidget);
      expect(find.text('Ticket: Store link'), findsOneWidget);
      expect(find.text('Ali scanned Bamboo Straws'), findsOneWidget);
      expect(find.text('Zara joined EcoWise'), findsOneWidget);
      expect(find.text('Product added: Eco Soap'), findsNothing);
      expect(tester.takeException(), isNull);

      // Tapping See All opens full AdminRecentActivityScreen with all 4 items & filter chips
      await tester.ensureVisible(find.text('See All'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('See All'));
      await tester.pumpAndSettle();

      expect(find.text('All Recent Activity'), findsOneWidget);
      expect(find.text('Product added: Eco Soap'), findsOneWidget);
      expect(find.text('Tickets (1)'), findsOneWidget);

      await tester.tap(find.text('Tickets (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Ticket: Store link'), findsOneWidget);
      expect(find.text('Ali scanned Bamboo Straws'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
