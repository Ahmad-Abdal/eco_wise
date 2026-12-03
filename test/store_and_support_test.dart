import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ecowise/admin/models/product.dart';
import 'package:ecowise/core/providers/support_providers.dart';
import 'package:ecowise/shared/screens/app_info_screens.dart';
import 'package:ecowise/shared/screens/ticket_detail_screen.dart';
import 'package:ecowise/user/providers/chatbot_providers.dart';
import 'package:ecowise/user/screens/store_products_screen.dart';

class _FakeSupportController extends SupportController {
  final List<({String status, String? reason, String role})> updates = [];

  @override
  Future<void> updateTicketStatus({
    required String ticketId,
    required String status,
    String? reason,
    String updatedByRole = 'admin',
  }) async {
    updates.add((status: status, reason: reason, role: updatedByRole));
  }
}

void main() {
  group('filterAndSortStoreProducts', () {
    final products = [
      const Product(
        id: 'p-low',
        storeId: 's1',
        name: 'Plastic Coffee Cups',
        category: 'Dining',
        price: 290,
        imageUrl: '',
        material: 'Conventional plastic',
        recyclable: 'no',
        reusable: 'no',
        certification: 'none',
        packaging: 'high',
        ecoScore: 15,
      ),
      const Product(
        id: 'p-mid',
        storeId: 's1',
        name: 'Wool Dryer Balls',
        category: 'Home',
        price: 1450,
        imageUrl: '',
        material: 'Natural wool',
        recyclable: 'yes',
        reusable: 'yes',
        certification: 'verified',
        packaging: 'low',
        ecoScore: 76,
      ),
      const Product(
        id: 'p-top',
        storeId: 's1',
        name: 'Bamboo Dish Set',
        category: 'Kitchen',
        price: 2800,
        imageUrl: '',
        material: 'Organic bamboo fiber',
        recyclable: 'yes',
        reusable: 'yes',
        certification: 'verified',
        packaging: 'low',
        ecoScore: 95,
      ),
      const Product(
        id: 'p-tie',
        storeId: 's1',
        name: 'Terracotta Water Bottle',
        category: 'Kitchen',
        price: 1200,
        imageUrl: '',
        material: 'Terracotta clay',
        recyclable: 'yes',
        reusable: 'yes',
        certification: 'verified',
        packaging: 'low',
        ecoScore: 95,
      ),
    ];

    test('default sort puts highest Eco-Score on top and breaks ties by lower price', () {
      final sorted = filterAndSortStoreProducts(products);
      expect(
        sorted.map((p) => p.id).toList(),
        equals(['p-tie', 'p-top', 'p-mid', 'p-low']),
      );
    });

    test('filters by eco score bands', () {
      final ecoChoice = filterAndSortStoreProducts(products, ecoFilter: StoreEcoFilter.ecoChoice);
      expect(ecoChoice.map((p) => p.id), equals(['p-tie', 'p-top']));

      final moderate = filterAndSortStoreProducts(products, ecoFilter: StoreEcoFilter.moderate);
      expect(moderate.map((p) => p.id), equals(['p-mid']));

      final lowImpact = filterAndSortStoreProducts(products, ecoFilter: StoreEcoFilter.lowImpact);
      expect(lowImpact.map((p) => p.id), equals(['p-low']));
    });

    test('filters by price bands and sorts by price ascending/descending', () {
      final under1000 = filterAndSortStoreProducts(products, priceFilter: StorePriceFilter.under1000);
      expect(under1000.map((p) => p.id), equals(['p-low']));

      final midRange = filterAndSortStoreProducts(products, priceFilter: StorePriceFilter.mid1000to2500);
      expect(midRange.map((p) => p.id), equals(['p-tie', 'p-mid']));

      final above2500 = filterAndSortStoreProducts(products, priceFilter: StorePriceFilter.above2500);
      expect(above2500.map((p) => p.id), equals(['p-top']));

      final lowHigh = filterAndSortStoreProducts(products, sort: StoreProductSort.priceLowToHigh);
      expect(lowHigh.map((p) => p.id), equals(['p-low', 'p-tie', 'p-mid', 'p-top']));

      final highLow = filterAndSortStoreProducts(products, sort: StoreProductSort.priceHighToLow);
      expect(highLow.map((p) => p.id), equals(['p-top', 'p-mid', 'p-tie', 'p-low']));
    });

    test('filters by query across name, category, and material', () {
      final bamboo = filterAndSortStoreProducts(products, query: 'bamboo');
      expect(bamboo.map((p) => p.id), equals(['p-top']));

      final kitchen = filterAndSortStoreProducts(products, query: 'kitchen');
      expect(kitchen.map((p) => p.id), equals(['p-tie', 'p-top']));
    });
  });

  group('SupportTicket models', () {
    test('parses statuses and isDone flag accurately', () {
      final openTicket = SupportTicket.fromMap({
        'id': 't1',
        'user_id': 'u1',
        'user_name': 'Ayesha',
        'user_email': 'ayesha@gmail.com',
        'subject': 'Late delivery update',
        'category': 'Service Complaint',
        'description': 'Need store contact update',
        'status': 'open',
        'created_at': '2026-12-01T10:00:00Z',
        'updated_at': '2026-12-01T10:00:00Z',
      });
      expect(openTicket.isDone, isFalse);
      expect(openTicket.statusLabel, equals('Open'));

      final notDoneTicket = SupportTicket.fromMap({
        'id': 't2',
        'status': 'not_done',
        'created_at': '2026-12-01T10:00:00Z',
        'updated_at': '2026-12-01T10:00:00Z',
      });
      expect(notDoneTicket.isDone, isFalse);
      expect(notDoneTicket.statusLabel, equals('Not Done'));

      final doneTicket = SupportTicket.fromMap({
        'id': 't3',
        'status': 'done',
        'created_at': '2026-12-01T10:00:00Z',
        'updated_at': '2026-12-01T12:00:00Z',
      });
      expect(doneTicket.isDone, isTrue);
      expect(doneTicket.statusLabel, equals('Done'));
    });

    test('SupportTicketMessage differentiates admin and user messages', () {
      final adminMsg = SupportTicketMessage.fromMap({
        'id': 'm1',
        'ticket_id': 't1',
        'sender_id': 'a1',
        'sender_role': 'admin',
        'sender_name': 'Super Admin',
        'message': 'We contacted the store for you.',
        'created_at': '2026-12-01T10:05:00Z',
      });
      final userMsg = SupportTicketMessage.fromMap({
        'id': 'm2',
        'ticket_id': 't1',
        'sender_id': 'u1',
        'sender_role': 'user',
        'sender_name': 'Ayesha',
        'message': 'Thank you!',
        'created_at': '2026-12-01T10:06:00Z',
      });

      expect(adminMsg.isAdminMessage, isTrue);
      expect(userMsg.isAdminMessage, isFalse);
    });
  });

  group('Info & Legal screens', () {
    for (final entry in <({String name, Widget screen})>[
      (name: 'AboutEcoWiseScreen', screen: const AboutEcoWiseScreen()),
      (name: 'PrivacyPolicyScreen', screen: const PrivacyPolicyScreen()),
      (name: 'TermsGuidelinesScreen', screen: const TermsGuidelinesScreen()),
      (name: 'FaqsSupportScreen', screen: const FaqsSupportScreen()),
    ]) {
      testWidgets('${entry.name} renders cleanly without overflow', (tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(MaterialApp(home: entry.screen));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      });
    }
  });

  group('TicketDetailScreen user lock when Done vs open', () {
    SupportTicket makeTicket(String status) => SupportTicket(
          id: 'ticket-1',
          userId: 'user-1',
          userName: 'Ali Khan',
          userEmail: 'ali@gmail.com',
          subject: 'Wrong eco score shown',
          category: 'Product Issue',
          description: 'Please recheck bamboo cup certification.',
          status: status,
          createdAt: DateTime(2026, 12, 1, 10, 0),
          updatedAt: DateTime(2026, 12, 1, 11, 0),
        );

    final sampleMessages = [
      SupportTicketMessage(
        id: 'm1',
        ticketId: 'ticket-1',
        senderId: 'admin-1',
        senderRole: 'admin',
        senderName: 'Super Admin',
        message: 'We have updated the certification details.',
        createdAt: DateTime(2026, 12, 1, 10, 30),
      ),
    ];

    testWidgets('allows user replies when ticket is open', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ticketByIdStreamProvider('ticket-1').overrideWith(
              (ref) => Stream.value(makeTicket('open')),
            ),
            ticketMessagesStreamProvider('ticket-1').overrideWith(
              (ref) => Stream.value(sampleMessages),
            ),
          ],
          child: const MaterialApp(
            home: TicketDetailScreen(ticketId: 'ticket-1', isAdmin: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('We have updated the certification details.'), findsOneWidget);
      expect(find.text('Write a message...'), findsOneWidget);
      expect(find.text('Create New Ticket'), findsNothing);
    });

    testWidgets('locks user composer when ticket is Done and prompts Create New Ticket', (tester) async {
      var createTapped = false;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ticketByIdStreamProvider('ticket-1').overrideWith(
              (ref) => Stream.value(makeTicket('done')),
            ),
            ticketMessagesStreamProvider('ticket-1').overrideWith(
              (ref) => Stream.value(sampleMessages),
            ),
          ],
          child: MaterialApp(
            home: TicketDetailScreen(
              ticketId: 'ticket-1',
              isAdmin: false,
              onCreateNewTicket: () => createTapped = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Write a message...'), findsNothing);
      expect(
        find.text('This ticket has been marked Done. Create a new ticket if you need further assistance.'),
        findsOneWidget,
      );
      expect(find.text('Create New Ticket'), findsOneWidget);

      await tester.tap(find.text('Create New Ticket'));
      await tester.pump();
      expect(createTapped, isTrue);
    });

    testWidgets('shows admin status actions and reply field when isAdmin is true', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ticketByIdStreamProvider('ticket-1').overrideWith(
              (ref) => Stream.value(makeTicket('in_progress')),
            ),
            ticketMessagesStreamProvider('ticket-1').overrideWith(
              (ref) => Stream.value(sampleMessages),
            ),
          ],
          child: const MaterialApp(
            home: TicketDetailScreen(ticketId: 'ticket-1', isAdmin: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Reply to user...'), findsOneWidget);
      expect(find.text('Not Done'), findsOneWidget);
      expect(find.text('Mark Done'), findsOneWidget);
      expect(find.text('In Review'), findsWidgets);
    });

    testWidgets('disposes expanded card into compact bar when admin taps Mark Done, In Review, or Not Done with reason', (tester) async {
      for (final target in <({String buttonLabel, String expectedStatus})>[
        (buttonLabel: 'Mark Done', expectedStatus: 'done'),
        (buttonLabel: 'In Review', expectedStatus: 'in_review'),
        (buttonLabel: 'Not Done', expectedStatus: 'not_done'),
      ]) {
        final fakeController = _FakeSupportController();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              supportControllerProvider.overrideWithValue(fakeController),
              ticketByIdStreamProvider('ticket-1').overrideWith(
                (ref) => Stream.value(makeTicket('open')),
              ),
              ticketMessagesStreamProvider('ticket-1').overrideWith(
                (ref) => Stream.value([
                  ...sampleMessages,
                  SupportTicketMessage(
                    id: 'm2',
                    ticketId: 'ticket-1',
                    senderId: 'admin-1',
                    senderRole: 'admin',
                    senderName: 'Super Admin · Auto-Reply',
                    message: 'Sorry for the inconvenience caused. We have received your message and will get back to you shortly.',
                    createdAt: DateTime(2026, 12, 1, 10, 31),
                  ),
                ]),
              ),
            ],
            child: const MaterialApp(
              home: TicketDetailScreen(ticketId: 'ticket-1', isAdmin: true),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Please recheck bamboo cup certification.'), findsOneWidget);
        expect(find.text('Super Admin · Auto-Reply'), findsOneWidget);

        await tester.tap(find.text(target.buttonLabel));
        await tester.pumpAndSettle();

        // Enter mandatory reason inside dialog and confirm
        await tester.enterText(find.byType(TextField).last, 'Checked certification with supplier');
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();

        expect(fakeController.updates.length, equals(1));
        expect(fakeController.updates.first.status, equals(target.expectedStatus));
        expect(fakeController.updates.first.reason, equals('Checked certification with supplier'));
        // Expanded card widgets are disposed and replaced by compact Details bar
        expect(find.text('Please recheck bamboo cup certification.'), findsNothing);
        expect(find.text('Mark Done'), findsNothing);
        expect(find.text('Not Done'), findsNothing);
        expect(find.text('Details'), findsOneWidget);

        // Admin can re-expand anytime via Details
        await tester.tap(find.text('Details'));
        await tester.pumpAndSettle();
        expect(find.text('Please recheck bamboo cup certification.'), findsOneWidget);
      }
    });
  });

  group('EcoWise Chatbot support guidance', () {
    test('detects service complaint / support questions and avoids false positives', () {
      expect(ChatNotifier.isSupportComplaintQuery('how can i complain about the service'), isTrue);
      expect(ChatNotifier.isSupportComplaintQuery('I am facing trouble with a vendor store'), isTrue);
      expect(ChatNotifier.isSupportComplaintQuery('how do I generate a support ticket?'), isTrue);
      expect(ChatNotifier.isSupportComplaintQuery('how can I contact super admin'), isTrue);

      expect(ChatNotifier.isSupportComplaintQuery('Which kitchen product has best eco score?'), isFalse);
      expect(ChatNotifier.isSupportComplaintQuery('Price of steel water bottle'), isFalse);
    });

    test('supportComplaintResponse apologizes first and points to FAQs & Support ticket section', () {
      final lower = ChatNotifier.supportComplaintResponse.toLowerCase();
      expect(lower.startsWith("i'm sorry"), isTrue);
      expect(lower.contains('trouble'), isTrue);
      expect(lower.contains('faqs & support'), isTrue);
      expect(lower.contains('generate ticket'), isTrue);
      expect(lower.contains('super admin'), isTrue);
    });
  });
}
