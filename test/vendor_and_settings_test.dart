import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ecowise/admin/models/store.dart';
import 'package:ecowise/core/providers/review_feedback_providers.dart';
import 'package:ecowise/core/providers/support_providers.dart';
import 'package:ecowise/shared/screens/settings_screen.dart';
import 'package:ecowise/shared/screens/ticket_detail_screen.dart';
import 'package:ecowise/shared/widgets/eco_drawer_shell.dart';
import 'package:ecowise/shared/widgets/store_reviews_section.dart';
import 'package:ecowise/vendor/providers/vendor_dashboard_providers.dart';
import 'package:ecowise/vendor/screens/vendor_home_screen.dart';

class _RecordingSupportController extends SupportController {
  final List<({String role, String text})> sentMessages = [];
  final List<({String status, String? reason, String role})> statusUpdates = [];

  @override
  Future<void> sendMessage({
    required String ticketId,
    required String message,
    bool isAdmin = false,
    String? senderRole,
  }) async {
    sentMessages.add((role: senderRole ?? (isAdmin ? 'admin' : 'user'), text: message));
  }

  @override
  Future<void> updateTicketStatus({
    required String ticketId,
    required String status,
    String? reason,
    String updatedByRole = 'admin',
  }) async {
    statusUpdates.add((status: status, reason: reason, role: updatedByRole));
  }
}

class _FakeReviewFeedbackController extends ReviewFeedbackController {
  _FakeReviewFeedbackController(super.ref);
  final List<String> likedIds = [];
  final List<({String reviewId, String text, String role})> replies = [];

  @override
  Future<void> toggleLike({
    required String reviewId,
    required String storeId,
    required bool currentlyLiked,
  }) async {
    likedIds.add(reviewId);
  }

  @override
  Future<void> submitReply({
    required String reviewId,
    required String storeId,
    required String replyText,
    required String senderRole,
  }) async {
    replies.add((reviewId: reviewId, text: replyText, role: senderRole));
  }
}

void main() {
  group('maskReviewerName', () {
    test('masks complete customer names to first***last style like u***r', () {
      expect(maskReviewerName('user'), equals('u***r'));
      expect(maskReviewerName('Abdal'), equals('A***l'));
      expect(maskReviewerName('Sara Khan'), equals('S***n'));
      expect(maskReviewerName('Al'), equals('A***l'));
      expect(maskReviewerName('A'), equals('A***'));
      expect(maskReviewerName(''), equals('u***r'));
      expect(maskReviewerName(null), equals('u***r'));
    });
  });

  group('SupportTicket 3-way & 24h escalation rules', () {
    SupportTicket buildStoreTicket({
      required DateTime createdAt,
      String status = 'open',
    }) {
      return SupportTicket(
        id: 'st-1',
        userId: 'u-1',
        userName: 'Ali',
        userEmail: 'ali@gmail.com',
        storeId: 'store-1',
        storeName: 'WBM Home',
        vendorId: 'vendor-1',
        vendorName: 'Bilal',
        subject: 'Damaged bottle cap',
        category: 'Store / Vendor Issue',
        description: 'Cap arrived cracked',
        status: status,
        createdAt: createdAt,
        updatedAt: createdAt,
      );
    }

    test('blocks admin interference before 24h on store tickets and unlocks urgent review at >=24h', () {
      final created = DateTime.utc(2026, 12, 1, 10, 0);
      final ticket = buildStoreTicket(createdAt: created);

      expect(ticket.isStoreTicket, isTrue);

      final after10Hours = created.add(const Duration(hours: 10));
      expect(ticket.isEscalatedUrgent(now: after10Hours), isFalse);
      expect(ticket.canAdminInterfere(now: after10Hours), isFalse);
      expect(ticket.timeUntilAdminEscalation(now: after10Hours), equals(const Duration(hours: 14)));

      final after24Hours = created.add(const Duration(hours: 24));
      expect(ticket.isEscalatedUrgent(now: after24Hours), isTrue);
      expect(ticket.canAdminInterfere(now: after24Hours), isTrue);
      expect(ticket.timeUntilAdminEscalation(now: after24Hours), equals(Duration.zero));
    });

    test('does not escalate or let admin interfere once resolved (done)', () {
      final created = DateTime.utc(2026, 12, 1, 10, 0);
      final resolvedTicket = buildStoreTicket(createdAt: created, status: 'done');
      final after48Hours = created.add(const Duration(hours: 48));

      expect(resolvedTicket.isEscalatedUrgent(now: after48Hours), isFalse);
      expect(resolvedTicket.canAdminInterfere(now: after48Hours), isFalse);
    });

    test('general non-store ticket is always open to admin interference', () {
      final created = DateTime.utc(2026, 12, 1, 10, 0);
      final generalTicket = SupportTicket(
        id: 'gt-1',
        userId: 'u-1',
        userName: 'Ali',
        userEmail: 'ali@gmail.com',
        subject: 'App feedback',
        category: 'General Issue',
        description: 'Barcode scanner question',
        status: 'open',
        createdAt: created,
        updatedAt: created,
      );

      expect(generalTicket.isStoreTicket, isFalse);
      expect(generalTicket.isEscalatedUrgent(now: created), isFalse);
      expect(generalTicket.canAdminInterfere(now: created), isTrue);
    });
  });

  group('SettingsValidators', () {
    test('enforces current password, strong new password, and confirm match', () {
      expect(SettingsValidators.validateCurrentPassword(''), isNotNull);
      expect(SettingsValidators.validateCurrentPassword('oldpass1'), isNull);

      expect(SettingsValidators.validateNewPassword('12345', currentPassword: 'oldpass1'), isNotNull);
      expect(SettingsValidators.validateNewPassword('oldpass1', currentPassword: 'oldpass1'), isNotNull);
      expect(SettingsValidators.validateNewPassword('newpass123', currentPassword: 'oldpass1'), isNull);

      expect(SettingsValidators.validateConfirmPassword('', 'newpass123'), isNotNull);
      expect(SettingsValidators.validateConfirmPassword('wrong', 'newpass123'), isNotNull);
      expect(SettingsValidators.validateConfirmPassword('newpass123', 'newpass123'), isNull);
    });
  });

  group('3-way TicketDetailScreen controls, @mention & 24h escalation', () {
    final recentStoreTicket = SupportTicket(
      id: 'st-recent',
      userId: 'u-1',
      userName: 'Hamza',
      userEmail: 'hamza@gmail.com',
      storeId: 'store-1',
      storeName: 'Green Home',
      vendorId: 'v-1',
      vendorName: 'Bilal',
      subject: 'Missing cloth pack',
      category: 'Store / Vendor Issue',
      description: 'Only 2 cloths arrived instead of 4',
      status: 'open',
      createdAt: DateTime.now().toUtc().subtract(const Duration(hours: 2)),
      updatedAt: DateTime.now().toUtc().subtract(const Duration(hours: 1)),
    );

    final escalatedStoreTicket = SupportTicket(
      id: 'st-urgent',
      userId: 'u-1',
      userName: 'Hamza',
      userEmail: 'hamza@gmail.com',
      storeId: 'store-1',
      storeName: 'Green Home',
      vendorId: 'v-1',
      vendorName: 'Bilal',
      subject: 'Refund pending over 24h',
      category: 'Store / Vendor Issue',
      description: 'Vendor has not resolved yet',
      status: 'in_review',
      statusReason: 'Escalated after delay',
      createdAt: DateTime.now().toUtc().subtract(const Duration(hours: 30)),
      updatedAt: DateTime.now().toUtc().subtract(const Duration(hours: 1)),
    );

    testWidgets('admin sees read-only monitoring banner for <24h store tickets and cannot reply', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ticketByIdStreamProvider('st-recent').overrideWith((_) => Stream.value(recentStoreTicket)),
            ticketMessagesStreamProvider('st-recent').overrideWith((_) => Stream.value(const [])),
          ],
          child: const MaterialApp(
            home: TicketDetailScreen(
              ticketId: 'st-recent',
              isAdmin: true,
              viewerRole: TicketViewerRole.admin,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Monitoring User <-> Vendor chat'), findsOneWidget);
      expect(find.textContaining('Read-only monitoring'), findsOneWidget);
      expect(find.text('Mark Done'), findsNothing);
    });

    testWidgets('admin gets Urgent alert, @Vendor mention chip, and reason update after >=24h', (tester) async {
      final controller = _RecordingSupportController();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supportControllerProvider.overrideWithValue(controller),
            ticketByIdStreamProvider('st-urgent').overrideWith((_) => Stream.value(escalatedStoreTicket)),
            ticketMessagesStreamProvider('st-urgent').overrideWith(
              (_) => Stream.value([
                SupportTicketMessage(
                  id: 'm-1',
                  ticketId: 'st-urgent',
                  senderId: 'a-1',
                  senderRole: 'admin',
                  senderName: 'Super Admin',
                  message: 'Please follow up @Bilal urgently.',
                  createdAt: DateTime.now().toUtc(),
                ),
              ]),
            ),
          ],
          child: const MaterialApp(
            home: TicketDetailScreen(
              ticketId: 'st-urgent',
              isAdmin: true,
              viewerRole: TicketViewerRole.admin,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('URGENT NEED FOR REVIEW'), findsOneWidget);
      expect(find.text('Mention @Bilal'), findsOneWidget);

      await tester.tap(find.text('Mention @Bilal'));
      await tester.pumpAndSettle();
      final tf = tester.widget<TextField>(find.byType(TextField).last);
      expect(tf.controller?.text, contains('@Bilal'));
    });

    testWidgets('user does NOT get @mention picker on store tickets', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ticketByIdStreamProvider('st-urgent').overrideWith((_) => Stream.value(escalatedStoreTicket)),
            ticketMessagesStreamProvider('st-urgent').overrideWith((_) => Stream.value(const [])),
          ],
          child: const MaterialApp(
            home: TicketDetailScreen(
              ticketId: 'st-urgent',
              viewerRole: TicketViewerRole.user,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Mention @Bilal'), findsNothing);
      expect(find.text('Write a message...'), findsOneWidget);
    });

    testWidgets('vendor can update status to In Review with reason and collapses header card', (tester) async {
      final controller = _RecordingSupportController();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supportControllerProvider.overrideWithValue(controller),
            ticketByIdStreamProvider('st-recent').overrideWith((_) => Stream.value(recentStoreTicket)),
            ticketMessagesStreamProvider('st-recent').overrideWith((_) => Stream.value(const [])),
          ],
          child: const MaterialApp(
            home: TicketDetailScreen(
              ticketId: 'st-recent',
              viewerRole: TicketViewerRole.vendor,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('In Review'), findsOneWidget);
      await tester.tap(find.text('In Review'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).last, 'Dispatching missing 2 cloths tomorrow');
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();

      expect(controller.statusUpdates.length, equals(1));
      expect(controller.statusUpdates.first.status, equals('in_review'));
      expect(controller.statusUpdates.first.reason, equals('Dispatching missing 2 cloths tomorrow'));
      expect(controller.statusUpdates.first.role, equals('vendor'));
      expect(find.text('Details'), findsOneWidget);
    });
  });

  group('StoreReviewsSection masked names, likes & replies', () {
    testWidgets('masks complete user name for vendor and handles like & reply actions', (tester) async {
      late _FakeReviewFeedbackController fakeController;
      final sampleReviews = [
        StoreReviewItem(
          id: 'rev-1',
          storeId: 'store-1',
          userId: 'u-1',
          reviewerName: 'Abdal Khan',
          rating: 5,
          comment: 'Great eco packaging!',
          createdAt: DateTime.now().subtract(const Duration(hours: 3)),
          likeCount: 2,
          isLikedByMe: false,
          replies: [
            StoreReviewReply(
              id: 'rep-1',
              reviewId: 'rev-1',
              storeId: 'store-1',
              senderId: 'admin-1',
              senderRole: 'admin',
              senderName: 'Super Admin',
              replyText: 'Thank you for supporting sustainable stores!',
              createdAt: DateTime.now().subtract(const Duration(hours: 1)),
            ),
          ],
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            reviewFeedbackControllerProvider.overrideWith((ref) {
              fakeController = _FakeReviewFeedbackController(ref);
              return fakeController;
            }),
            storeReviewsWithFeedbackProvider('store-1').overrideWith(
              (_) async => sampleReviews,
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: StoreReviewsSection(
                  storeId: 'store-1',
                  maskReviewerNames: true,
                  allowLikes: true,
                  replyAsRole: 'vendor',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Abdal Khan'), findsNothing);
      expect(find.text('A***n'), findsOneWidget);
      expect(find.text('Great eco packaging!'), findsOneWidget);
      expect(find.text('Thank you for supporting sustainable stores!'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.favorite_border_rounded));
      await tester.pumpAndSettle();
      expect(fakeController.likedIds, equals(['rev-1']));

      await tester.tap(find.text('Reply'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Appreciate your kind words!');
      await tester.tap(find.text('Send Reply'));
      await tester.pumpAndSettle();
      expect(fakeController.replies.length, equals(1));
      expect(fakeController.replies.first.role, equals('vendor'));
      expect(fakeController.replies.first.text, equals('Appreciate your kind words!'));
    });
  });

  group('EcoDrawerShell & VendorHomeScreen 3-tab navbar', () {
    testWidgets('EcoDrawerShell renders cleanly without overflow on narrow viewport', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EcoDrawerShell(
              displayName: 'WBM Home Vendor',
              subtitle: 'vendor@ecowise.com',
              badgeLabel: 'Approved Vendor',
              onLogOut: () {},
              menuItems: [
                EcoDrawerMenuItem(icon: Icons.home_rounded, label: 'Home', isActive: true, onTap: () {}),
                EcoDrawerMenuItem(icon: Icons.support_agent_rounded, label: 'Support Tickets', badgeCount: 3, onTap: () {}),
                EcoDrawerMenuItem(icon: Icons.settings_outlined, label: 'Settings', onTap: () {}),
                EcoDrawerMenuItem(icon: Icons.info_outline_rounded, label: 'About EcoWise', isDividerBefore: true, onTap: () {}),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('WBM Home Vendor'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Log Out'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('VendorHomeScreen shows Home, Products, and Reviews bottom navbar tabs cleanly', (tester) async {
      const fakeStore = Store(
        id: 'store-1',
        name: 'WBM Home',
        imageUrl: '',
        address: 'Model Town, Lahore',
        ratingCount: 1,
        averageRating: 4.5,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentVendorStoreProvider.overrideWith((_) async => fakeStore),
            vendorStoreProductsProvider('store-1').overrideWith((_) async => const []),
            vendorMetricsProvider('store-1').overrideWith((_) async => (productCount: 0, averageEcoScore: 0)),
            storeReviewsWithFeedbackProvider('store-1').overrideWith((_) async => const []),
          ],
          child: const MaterialApp(
            home: VendorHomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Products'), findsOneWidget);
      expect(find.text('Reviews'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Products'));
      await tester.pumpAndSettle();
      expect(find.text('Search your products...'), findsOneWidget);

      await tester.tap(find.text('Reviews'));
      await tester.pumpAndSettle();
      expect(find.text('Store Reviews'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
