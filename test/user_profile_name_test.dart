import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ecowise/user/providers/home_providers.dart';
import 'package:ecowise/user/providers/notifications_providers.dart';
import 'package:ecowise/user/providers/profile_providers.dart';
import 'package:ecowise/user/screens/home_screen.dart';

void main() {
  group('resolveUserDisplayName', () {
    const dbProfile = UserProfile(
      id: 'user-1',
      name: 'abdal',
      email: 'claudeusage379@gmail.com',
    );

    const otherUserProfile = UserProfile(
      id: 'user-2',
      name: 'Umar khan',
      email: 'umar@gmail.com',
    );

    test('prefers DB profile name and never flashes stale auth metadata while loading', () {
      // 1. Live DB profile always wins over stale signup metadata
      expect(
        resolveUserDisplayName(
          loadedProfile: dbProfile,
          isProfileLoading: false,
          cachedProfile: otherUserProfile,
          currentUserId: 'user-1',
          authMetadataName: 'Umar khan',
        ),
        equals('abdal'),
      );

      // 2. While live query is still loading, cached DB profile for the SAME user renders on frame 1
      expect(
        resolveUserDisplayName(
          loadedProfile: null,
          isProfileLoading: true,
          cachedProfile: dbProfile,
          currentUserId: 'user-1',
          authMetadataName: 'Umar khan',
        ),
        equals('abdal'),
      );

      // 3. Cached profile from another user is ignored, and stale auth metadata is NOT flashed while loading
      expect(
        resolveUserDisplayName(
          loadedProfile: null,
          isProfileLoading: true,
          cachedProfile: otherUserProfile,
          currentUserId: 'user-1',
          authMetadataName: 'Umar khan',
        ),
        isNull,
      );

      // 4. Only after DB load finishes with no profile name does it fall back to auth metadata
      expect(
        resolveUserDisplayName(
          loadedProfile: null,
          isProfileLoading: false,
          cachedProfile: null,
          currentUserId: 'user-1',
          authMetadataName: 'abdal',
        ),
        equals('abdal'),
      );
    });
  });

  group('UserHomeScreen immediate DB display name', () {
    testWidgets('shows neutral Hello! rather than flashing stale name while profile loads, then shows DB name immediately when loaded', (tester) async {
      final profileCompleter = Completer<UserProfile?>();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentProfileProvider.overrideWith((ref) => profileCompleter.future),
            userEcoScoreProvider.overrideWith((_) async => null),
            unreadCountProvider.overrideWith((_) async => 0),
            recommendedProductsProvider.overrideWith((_) async => const []),
          ],
          child: const MaterialApp(
            home: Scaffold(body: UserHomeScreen()),
          ),
        ),
      );
      await tester.pump();

      // While DB profile is still fetching and no cache exists, displays Hello! (no stale name)
      expect(find.text('Hello!'), findsOneWidget);
      expect(find.textContaining('Umar khan'), findsNothing);

      // Once DB profile resolves, updates cleanly to the DB name
      profileCompleter.complete(
        const UserProfile(
          id: 'user-1',
          name: 'abdal',
          email: 'claudeusage379@gmail.com',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hello, abdal!'), findsOneWidget);
    });
  });
}
