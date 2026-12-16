/// Shared validation rules, email domain allow-list, phone country metadata,
/// and canonical phone normalization helpers used across EcoWise forms.
class CountryDialCode {
  final String isoCode;
  final String name;
  final String dialCode;
  final String flag;
  final int minDigits;
  final int maxDigits;
  final String hint;

  const CountryDialCode({
    required this.isoCode,
    required this.name,
    required this.dialCode,
    required this.flag,
    required this.minDigits,
    required this.maxDigits,
    required this.hint,
  });
}

class ParsedPhone {
  final CountryDialCode country;
  final String localDigits;

  const ParsedPhone({required this.country, required this.localDigits});
}

class FormValidators {
  static const List<String> allowedEmailDomains = [
    'gmail.com',
    'ecowise.com',
    'ecowise.pk',
  ];

  static final RegExp _emailRegex = RegExp(
    r'^[a-zA-Z0-9._%+\-]+@[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,}$',
  );

  static const CountryDialCode defaultCountry = CountryDialCode(
    isoCode: 'PK',
    name: 'Pakistan',
    dialCode: '+92',
    flag: '🇵🇰',
    minDigits: 11,
    maxDigits: 11,
    hint: '0314 4242242',
  );

  static const List<CountryDialCode> countries = [
    defaultCountry,
    CountryDialCode(
      isoCode: 'US',
      name: 'United States',
      dialCode: '+1',
      flag: '🇺🇸',
      minDigits: 10,
      maxDigits: 10,
      hint: '2025550123',
    ),
    CountryDialCode(
      isoCode: 'GB',
      name: 'United Kingdom',
      dialCode: '+44',
      flag: '🇬🇧',
      minDigits: 10,
      maxDigits: 11,
      hint: '7911123456',
    ),
    CountryDialCode(
      isoCode: 'AE',
      name: 'United Arab Emirates',
      dialCode: '+971',
      flag: '🇦🇪',
      minDigits: 9,
      maxDigits: 10,
      hint: '501234567',
    ),
    CountryDialCode(
      isoCode: 'SA',
      name: 'Saudi Arabia',
      dialCode: '+966',
      flag: '🇸🇦',
      minDigits: 9,
      maxDigits: 10,
      hint: '501234567',
    ),
    CountryDialCode(
      isoCode: 'IN',
      name: 'India',
      dialCode: '+91',
      flag: '🇮🇳',
      minDigits: 10,
      maxDigits: 10,
      hint: '9876543210',
    ),
    CountryDialCode(
      isoCode: 'CA',
      name: 'Canada',
      dialCode: '+1',
      flag: '🇨🇦',
      minDigits: 10,
      maxDigits: 10,
      hint: '4165550123',
    ),
    CountryDialCode(
      isoCode: 'AU',
      name: 'Australia',
      dialCode: '+61',
      flag: '🇦🇺',
      minDigits: 9,
      maxDigits: 10,
      hint: '412345678',
    ),
    CountryDialCode(
      isoCode: 'DE',
      name: 'Germany',
      dialCode: '+49',
      flag: '🇩🇪',
      minDigits: 10,
      maxDigits: 12,
      hint: '15123456789',
    ),
    CountryDialCode(
      isoCode: 'TR',
      name: 'Turkey',
      dialCode: '+90',
      flag: '🇹🇷',
      minDigits: 10,
      maxDigits: 10,
      hint: '5012345678',
    ),
    CountryDialCode(
      isoCode: 'MY',
      name: 'Malaysia',
      dialCode: '+60',
      flag: '🇲🇾',
      minDigits: 9,
      maxDigits: 11,
      hint: '123456789',
    ),
    CountryDialCode(
      isoCode: 'CN',
      name: 'China',
      dialCode: '+86',
      flag: '🇨🇳',
      minDigits: 11,
      maxDigits: 11,
      hint: '13800138000',
    ),
  ];

  /// Validates email format AND enforces the strict allow-list of domains:
  /// @gmail.com, @ecowise.com, and @ecowise.pk.
  static String? validateAllowedEmail(
    String? value, {
    String emptyMessage = 'Enter your email address',
  }) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return emptyMessage;
    if (trimmed.contains(RegExp(r'\s'))) {
      return 'Email address cannot contain spaces';
    }
    if (!_emailRegex.hasMatch(trimmed)) {
      return 'Enter a valid email address';
    }
    final domain = trimmed.split('@').last.toLowerCase();
    if (!allowedEmailDomains.contains(domain)) {
      return 'Only @gmail.com, @ecowise.com, or @ecowise.pk emails are allowed';
    }
    return null;
  }

  static String? validatePassword(
    String? value, {
    String emptyMessage = 'Enter your password',
  }) {
    if (value == null || value.isEmpty) return emptyMessage;
    if (value.trim().isEmpty) return 'Password cannot be only spaces';
    if (value.length < 6) return 'Password must be at least 6 characters';
    return null;
  }

  static String? validateConfirmPassword(String? value, String password) {
    if (value == null || value.isEmpty) return 'Confirm your password';
    if (value != password) return 'Passwords do not match';
    return null;
  }

  /// Validates an email verification OTP (6-8 numeric digits).
  static String? validateOtpCode(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return 'Enter the 6-digit verification code';
    if (!RegExp(r'^[0-9]{6,8}$').hasMatch(trimmed)) {
      return 'Enter a valid 6-digit numeric code';
    }
    return null;
  }

  static String? validatePersonName(
    String? value, {
    String emptyMessage = 'Enter your full name',
  }) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return emptyMessage;
    if (trimmed.length < 2) return 'Name must be at least 2 characters';
    if (!RegExp(r'[a-zA-Z\u0600-\u06FF]').hasMatch(trimmed)) {
      return 'Enter a valid name';
    }
    return null;
  }

  static String? validateShopName(
    String? value, {
    String emptyMessage = 'Enter store name',
  }) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return emptyMessage;
    if (trimmed.length < 2) return 'Store name must be at least 2 characters';
    return null;
  }

  static String? validateUrl(
    String? value, {
    bool required = false,
    String emptyMessage = "Enter the store's website or link",
  }) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return required ? emptyMessage : null;
    if (trimmed.contains(RegExp(r'\s'))) {
      return 'Website URL cannot contain spaces';
    }
    final withScheme = trimmed.startsWith('http://') || trimmed.startsWith('https://')
        ? trimmed
        : 'https://$trimmed';
    final uri = Uri.tryParse(withScheme);
    if (uri == null || uri.host.isEmpty || !uri.host.contains('.')) {
      return 'Enter a valid website URL (e.g. https://example.com)';
    }
    return null;
  }

  static String? validatePrice(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return 'Enter price';
    final parsed = double.tryParse(trimmed);
    if (parsed == null) return 'Enter a valid number';
    if (parsed <= 0) return 'Price must be greater than 0';
    return null;
  }

  /// Validates phone digits against the selected country.
  /// For Pakistan (PK +92), requires exact 11-digit mobile format starting with 03
  /// (e.g. 0314 4242242).
  static String? validatePhoneDigits(
    String? value,
    CountryDialCode country, {
    bool required = true,
  }) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      return required ? 'Enter mobile number' : null;
    }

    final withoutSeparators = trimmed.replaceAll(RegExp(r'[\s\-]'), '');
    final digits = withoutSeparators.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty || digits.length != withoutSeparators.length) {
      return 'Phone number must contain digits only';
    }

    if (country.isoCode == 'PK') {
      if (!digits.startsWith('03')) {
        return 'Pakistan mobile number must start with 03 (e.g. 0300 1234567)';
      }
      if (digits.length != 11) {
        return 'Enter complete 11-digit number (e.g. 0314 4242242)';
      }
      return null;
    }

    if (digits.length < country.minDigits) {
      return '${country.name} number must be at least ${country.minDigits} digits';
    }
    if (digits.length > country.maxDigits) {
      return '${country.name} number cannot exceed ${country.maxDigits} digits';
    }
    return null;
  }

  /// Formats raw digits nicely for display inside the input field (e.g. "0314 4242242").
  static String formatDisplayPhone(CountryDialCode country, String rawInput) {
    var digits = rawInput.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length > country.maxDigits) {
      digits = digits.substring(0, country.maxDigits);
    }
    if (country.isoCode == 'PK' && digits.length > 4) {
      return '${digits.substring(0, 4)} ${digits.substring(4)}';
    }
    return digits;
  }

  static String formatPhoneWithCode(CountryDialCode country, String rawInput) {
    var digits = rawInput.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';
    if (digits.length > country.maxDigits) {
      digits = digits.substring(0, country.maxDigits);
    }
    return '${country.dialCode} $digits';
  }

  static ParsedPhone parseStoredPhone(String? stored) {
    final trimmed = (stored ?? '').trim();
    if (trimmed.isEmpty) {
      return const ParsedPhone(country: defaultCountry, localDigits: '');
    }

    // Match longest dial code first (e.g., +971 before +9).
    final sorted = List<CountryDialCode>.from(countries)
      ..sort((a, b) => b.dialCode.length.compareTo(a.dialCode.length));

    for (final c in sorted) {
      if (trimmed.startsWith(c.dialCode)) {
        var digits = trimmed.substring(c.dialCode.length).replaceAll(RegExp(r'[^0-9]'), '');
        if (c.isoCode == 'PK' && digits.length == 10 && !digits.startsWith('0')) {
          digits = '0$digits';
        }
        return ParsedPhone(
          country: c,
          localDigits: formatDisplayPhone(c, digits),
        );
      }
    }

    final rawDigits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    return ParsedPhone(
      country: defaultCountry,
      localDigits: formatDisplayPhone(defaultCountry, rawDigits),
    );
  }

  /// Mirrors SQL public.normalize_phone_digits so fallback checks match identically.
  static String normalizePhoneForCompare(String? rawPhone) {
    var d = (rawPhone ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (d.isEmpty) return '';
    if (d.startsWith('00') && d.length > 4) {
      d = d.substring(2);
    }
    if (RegExp(r'^920[0-9]{9,}$').hasMatch(d)) {
      d = '92${d.substring(3)}';
    } else if (RegExp(r'^03[0-9]{9,}$').hasMatch(d)) {
      d = '92${d.substring(1)}';
    }
    return d;
  }
}
