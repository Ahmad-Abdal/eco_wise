import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ecowise/core/utils/form_validators.dart';
import 'package:ecowise/core/widgets/country_phone_field.dart';
import 'package:ecowise/vendor/screens/vendor_pending_screen.dart';
import 'package:ecowise/vendor/screens/vendor_rejected_screen.dart';

void main() {
  group('FormValidators.validateAllowedEmail', () {
    test('accepts @gmail.com, @ecowise.com, and @ecowise.pk (case-insensitive)', () {
      expect(FormValidators.validateAllowedEmail('user@gmail.com'), isNull);
      expect(FormValidators.validateAllowedEmail('USER@GMAIL.COM'), isNull);
      expect(FormValidators.validateAllowedEmail('admin@ecowise.com'), isNull);
      expect(FormValidators.validateAllowedEmail('greenupshot@ecowise.pk'), isNull);
      expect(FormValidators.validateAllowedEmail('  nashonuma@ecowise.pk  '), isNull);
    });

    test('rejects other email domains and malformed addresses', () {
      expect(FormValidators.validateAllowedEmail(''), isNotNull);
      expect(FormValidators.validateAllowedEmail('user@yahoo.com'), isNotNull);
      expect(FormValidators.validateAllowedEmail('user@outlook.com'), isNotNull);
      expect(FormValidators.validateAllowedEmail('user@hotmail.com'), isNotNull);
      expect(FormValidators.validateAllowedEmail('user@ecowise.org'), isNotNull);
      expect(FormValidators.validateAllowedEmail('user@fakegmail.com'), isNotNull);
      expect(FormValidators.validateAllowedEmail('user@gmail.com.evil.com'), isNotNull);
      expect(FormValidators.validateAllowedEmail('user name@gmail.com'), isNotNull);
      expect(FormValidators.validateAllowedEmail('notanemail'), isNotNull);
    });
  });

  group('FormValidators.validatePhoneDigits & country code helpers', () {
    test('enforces exact 11-digit 03XX format when Pakistan (PK +92) is selected', () {
      const pk = FormValidators.defaultCountry;
      expect(pk.isoCode, 'PK');
      expect(pk.dialCode, '+92');
      expect(pk.minDigits, 11);
      expect(pk.maxDigits, 11);

      expect(FormValidators.validatePhoneDigits('', pk, required: true), isNotNull);
      expect(FormValidators.validatePhoneDigits('0314424224', pk), isNotNull); // 10 digits
      expect(FormValidators.validatePhoneDigits('31122332212', pk), isNotNull); // doesn't start with 03
      expect(FormValidators.validatePhoneDigits('311223322123232', pk), isNotNull); // 15 digits
      expect(FormValidators.validatePhoneDigits('03144242242', pk), isNull); // exact 11 digits starting with 03
      expect(FormValidators.validatePhoneDigits('0314 4242242', pk), isNull); // formatted 11 digits
    });

    test('validates other country lengths accurately', () {
      final us = FormValidators.countries.firstWhere((c) => c.isoCode == 'US');
      final ae = FormValidators.countries.firstWhere((c) => c.isoCode == 'AE');

      expect(FormValidators.validatePhoneDigits('202555012', us), isNotNull); // 9 < 10
      expect(FormValidators.validatePhoneDigits('2025550123', us), isNull); // 10
      expect(FormValidators.validatePhoneDigits('50123456', ae), isNotNull); // 8 < 9
      expect(FormValidators.validatePhoneDigits('501234567', ae), isNull); // 9
    });

    test('normalizes Pakistan numbers identically across formats for duplicate checks', () {
      expect(
        FormValidators.normalizePhoneForCompare('03014512001'),
        equals('923014512001'),
      );
      expect(
        FormValidators.normalizePhoneForCompare('+92 301 4512001'),
        equals('923014512001'),
      );
      expect(
        FormValidators.normalizePhoneForCompare('+92 0301 4512001'),
        equals('923014512001'),
      );
      expect(
        FormValidators.normalizePhoneForCompare('0092-301-4512001'),
        equals('923014512001'),
      );
    });

    test('parses stored phone back into country + formatted local digits', () {
      final parsedPk = FormValidators.parseStoredPhone('+92 313 4912044');
      expect(parsedPk.country.isoCode, 'PK');
      expect(parsedPk.localDigits, '0313 4912044');

      final parsedLocal = FormValidators.parseStoredPhone('03014512001');
      expect(parsedLocal.country.isoCode, 'PK');
      expect(parsedLocal.localDigits, '0301 4512001');
    });
  });

  group('FormValidators other fields', () {
    test('password, name, shop, url, and price validators enforce rules', () {
      expect(FormValidators.validatePassword(''), isNotNull);
      expect(FormValidators.validatePassword('      '), isNotNull);
      expect(FormValidators.validatePassword('12345'), isNotNull);
      expect(FormValidators.validatePassword('GreenUp#2026'), isNull);

      expect(FormValidators.validateConfirmPassword('abc', 'abcd'), isNotNull);
      expect(FormValidators.validateConfirmPassword('abcd', 'abcd'), isNull);

      expect(FormValidators.validatePersonName('12345'), isNotNull);
      expect(FormValidators.validatePersonName('A'), isNotNull);
      expect(FormValidators.validatePersonName('Hamza Tariq'), isNull);

      expect(FormValidators.validateShopName(''), isNotNull);
      expect(FormValidators.validateShopName('A'), isNotNull);
      expect(FormValidators.validateShopName('Green Upshot'), isNull);

      expect(FormValidators.validateUrl('', required: false), isNull);
      expect(FormValidators.validateUrl('', required: true), isNotNull);
      expect(FormValidators.validateUrl('not a valid url', required: true), isNotNull);
      expect(FormValidators.validateUrl('https://ecowise.pk', required: true), isNull);

      expect(FormValidators.validatePrice('0'), isNotNull);
      expect(FormValidators.validatePrice('-50'), isNotNull);
      expect(FormValidators.validatePrice('abc'), isNotNull);
      expect(FormValidators.validatePrice('595'), isNull);
    });
  });

  group('CountryPhoneField widget behavior', () {
    testWidgets('stops typing at 11 digits for PK, formats 03XX XXXXXXX, and shows green tick', (tester) async {
      final controller = TextEditingController();
      final formKey = GlobalKey<FormState>();
      var selected = FormValidators.defaultCountry;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Form(
              key: formKey,
              child: CountryPhoneField(
                controller: controller,
                selectedCountry: selected,
                onCountryChanged: (c) => selected = c,
              ),
            ),
          ),
        ),
      );

      // Initially invalid & no green check tick
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
      expect(formKey.currentState!.validate(), isFalse);

      // Enter invalid 10 digits -> no green tick, validation fails
      await tester.enterText(find.byType(TextFormField), '0314424224');
      await tester.pump();
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
      expect(formKey.currentState!.validate(), isFalse);

      // Try typing 15 digits (like 031442422429999) -> formatter caps strictly at 11 digits + space
      await tester.enterText(find.byType(TextFormField), '031442422429999');
      await tester.pump();
      expect(controller.text, equals('0314 4242242'));
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      expect(formKey.currentState!.validate(), isTrue);

      // Non-03 prefix (31122332212) -> capped at 11 digits, NO green tick, validation fails
      await tester.enterText(find.byType(TextFormField), '311223322123232');
      await tester.pump();
      expect(controller.text, equals('3112 2332212'));
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
      expect(formKey.currentState!.validate(), isFalse);

      controller.dispose();
    });

    testWidgets('opens country picker safely while focused on narrow 360dp screen, searches, and switches country', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = TextEditingController();
      var selected = FormValidators.defaultCountry;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Form(
                child: StatefulBuilder(
                  builder: (ctx, setState) => CountryPhoneField(
                    controller: controller,
                    selectedCountry: selected,
                    onCountryChanged: (c) => setState(() => selected = c),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      // Focus the phone TextFormField first (just like when Android soft keyboard is open)
      await tester.tap(find.byType(TextFormField));
      await tester.pump();
      await tester.enterText(find.byType(TextFormField), '0314');
      await tester.pump();

      // Tap standalone country pill -> opens bottom sheet cleanly with zero assertions
      await tester.tap(find.text('+92'));
      await tester.pumpAndSettle();
      expect(find.text('Select Country Code'), findsOneWidget);

      // Type in bottom sheet search field
      await tester.enterText(find.byType(TextField).last, 'United');
      await tester.pump();
      final usTile = find.descendant(
        of: find.byType(ListTile),
        matching: find.text('United States'),
      );
      expect(usTile, findsOneWidget);

      // Select United States and confirm controller updates & closes without assertion
      await tester.tap(usTile);
      await tester.pumpAndSettle();
      expect(selected.isoCode, equals('US'));
      expect(find.text('+1'), findsOneWidget);

      // Reopen and switch back to Pakistan while simulating large soft keyboard inset (340px)
      await tester.tap(find.text('+1'));
      await tester.pumpAndSettle();
      // Inject keyboard viewInsets while bottom sheet search field is focused
      await tester.tap(find.byType(TextField).last);
      await tester.pump();
      tester.view.viewInsets = const FakeViewPadding(bottom: 340);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();

      // Even searching with no match while keyboard is open must not overflow
      await tester.enterText(find.byType(TextField).last, 'zzzz');
      await tester.pumpAndSettle();
      expect(find.text('No matching country found'), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, 'Pakistan');
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(ListTile), matching: find.text('Pakistan')));
      await tester.pumpAndSettle();
      expect(selected.isoCode, equals('PK'));
      expect(find.text('+92'), findsOneWidget);

      controller.dispose();
    });
  });

  group('Vendor status screens overflow guard', () {
    testWidgets('VendorPendingScreen and VendorRejectedScreen do not overflow on short 424px height', (tester) async {
      tester.view.physicalSize = const Size(360, 424);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: VendorPendingScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Application Under Review'), findsOneWidget);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: VendorRejectedScreen(rejectionReason: 'Incomplete store details'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Application Not Approved'), findsOneWidget);
    });
  });
}
