import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../utils/form_validators.dart';

/// Enforces digits-only input, hard-caps length at [country.maxDigits] so the
/// user cannot type extra digits beyond the limit (e.g. 11 for PK), and inserts
/// the visual separator for Pakistan numbers ("0314 4242242").
class _CountryPhoneInputFormatter extends TextInputFormatter {
  final CountryDialCode country;

  const _CountryPhoneInputFormatter(this.country);

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digitsBeforeCursor = 0;
    final selEnd = newValue.selection.end.clamp(0, newValue.text.length);
    for (var i = 0; i < selEnd; i++) {
      final code = newValue.text.codeUnitAt(i);
      if (code >= 48 && code <= 57) digitsBeforeCursor++;
    }

    var digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length > country.maxDigits) {
      digits = digits.substring(0, country.maxDigits);
    }
    if (digitsBeforeCursor > digits.length) {
      digitsBeforeCursor = digits.length;
    }

    final formatted = FormValidators.formatDisplayPhone(country, digits);

    var newOffset = 0;
    var countedDigits = 0;
    while (newOffset < formatted.length && countedDigits < digitsBeforeCursor) {
      final code = formatted.codeUnitAt(newOffset);
      if (code >= 48 && code <= 57) countedDigits++;
      newOffset++;
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: newOffset),
    );
  }
}

/// EcoWise-styled required phone field with standalone country selector pill,
/// strict digit length cap, live format validation, and green checkmark tick.
class CountryPhoneField extends StatefulWidget {
  final TextEditingController controller;
  final CountryDialCode selectedCountry;
  final ValueChanged<CountryDialCode> onCountryChanged;
  final String label;
  final bool required;
  final Color fillColor;

  const CountryPhoneField({
    super.key,
    required this.controller,
    required this.selectedCountry,
    required this.onCountryChanged,
    this.label = 'Mobile Number',
    this.required = true,
    this.fillColor = const Color(0xFFF7F8F6),
  });

  @override
  State<CountryPhoneField> createState() => CountryPhoneFieldState();
}

class CountryPhoneFieldState extends State<CountryPhoneField> {
  static const Color pureWhite = Colors.white;
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);
  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color borderGray = Color(0xFFE0E0E0);

  late bool isPhoneValid;

  bool _computeValid() {
    return widget.controller.text.trim().isNotEmpty &&
        FormValidators.validatePhoneDigits(
              widget.controller.text,
              widget.selectedCountry,
              required: true,
            ) ==
            null;
  }

  @override
  void initState() {
    super.initState();
    isPhoneValid = _computeValid();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant CountryPhoneField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
    isPhoneValid = _computeValid();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    final validNow = _computeValid();
    if (validNow != isPhoneValid && mounted) {
      setState(() => isPhoneValid = validNow);
    }
  }

  Future<void> openCountryPicker() async {
    // Detach active keyboard/TextFormField focus cleanly before pushing
    // the modal sheet route to prevent Focus/InheritedElement conflicts.
    FocusManager.instance.primaryFocus?.unfocus();
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;

    final picked = await showModalBottomSheet<CountryDialCode>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: pureWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _CountryPickerSheet(selectedCountry: widget.selectedCountry),
    );

    if (picked != null && mounted) {
      final reformatted = FormValidators.formatDisplayPhone(picked, widget.controller.text);
      widget.controller.value = TextEditingValue(
        text: reformatted,
        selection: TextSelection.collapsed(offset: reformatted.length),
      );
      widget.onCountryChanged(picked);
      setState(() => isPhoneValid = _computeValid());
    }
  }

  OutlineInputBorder _outline(Color color, double width) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: width),
      );

  @override
  Widget build(BuildContext context) {
    final country = widget.selectedCountry;
    final helperText = country.isoCode == 'PK'
        ? '11 digits · format: 03XX XXXXXXX'
        : '${country.name} (${country.dialCode}) · e.g. ${country.hint}';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Standalone country selector pill outside InputDecorator so tapping it
        // never collides with TextFormField focus or keyboard transitions.
        Material(
          color: widget.fillColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: borderGray, width: 1),
          ),
          child: InkWell(
            onTap: openCountryPicker,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(country.flag, style: const TextStyle(fontSize: 18)),
                  const SizedBox(width: 5),
                  Text(
                    country.dialCode,
                    style: const TextStyle(
                      color: textDark,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(width: 2),
                  const Icon(Icons.keyboard_arrow_down_rounded, color: primaryGreen, size: 18),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TextFormField(
            controller: widget.controller,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            inputFormatters: [
              _CountryPhoneInputFormatter(country),
            ],
            style: const TextStyle(color: textDark, fontWeight: FontWeight.w600, letterSpacing: 0.4),
            decoration: InputDecoration(
              labelText: widget.label,
              hintText: country.hint,
              helperText: helperText,
              helperMaxLines: 2,
              errorMaxLines: 2,
              helperStyle: TextStyle(color: textGray.withValues(alpha: 0.85), fontSize: 11.5),
              hintStyle: TextStyle(color: textGray.withValues(alpha: 0.55), fontSize: 13.5),
              labelStyle: const TextStyle(color: textGray, fontWeight: FontWeight.w500, fontSize: 14),
              floatingLabelStyle: const TextStyle(color: primaryGreen, fontWeight: FontWeight.w600),
              suffixIcon: isPhoneValid
                  ? const Padding(
                      padding: EdgeInsets.only(right: 6),
                      child: Icon(
                        Icons.check_circle_rounded,
                        color: primaryGreen,
                        size: 22,
                      ),
                    )
                  : null,
              filled: true,
              fillColor: widget.fillColor,
              contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
              border: _outline(borderGray, 1),
              enabledBorder: _outline(
                isPhoneValid ? primaryGreen : borderGray,
                isPhoneValid ? 1.4 : 1,
              ),
              focusedBorder: _outline(primaryGreen, 1.6),
              errorBorder: _outline(Colors.redAccent, 1.2),
              focusedErrorBorder: _outline(Colors.redAccent, 1.5),
            ),
            validator: (value) => FormValidators.validatePhoneDigits(
              value,
              country,
              required: widget.required,
            ),
          ),
        ),
      ],
    );
  }
}

/// Dedicated StatefulWidget for the bottom sheet so [searchController] is
/// disposed strictly in [State.dispose] after the pop animation completes.
class _CountryPickerSheet extends StatefulWidget {
  final CountryDialCode selectedCountry;

  const _CountryPickerSheet({required this.selectedCountry});

  @override
  State<_CountryPickerSheet> createState() => _CountryPickerSheetState();
}

class _CountryPickerSheetState extends State<_CountryPickerSheet> {
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);
  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color lightGreenBg = Color(0xFFE7F4EC);
  static const Color borderGray = Color(0xFFE0E0E0);

  final searchController = TextEditingController();
  String query = '';

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = FormValidators.countries.where((c) {
      if (query.isEmpty) return true;
      final q = query.toLowerCase();
      return c.name.toLowerCase().contains(q) ||
          c.dialCode.contains(q) ||
          c.isoCode.toLowerCase().contains(q);
    }).toList();

    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final screenHeight = MediaQuery.sizeOf(context).height;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 14,
        bottom: bottomInset + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: borderGray,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Select Country Code',
            style: TextStyle(
              color: textDark,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: searchController,
            style: const TextStyle(color: textDark, fontSize: 14),
            onChanged: (v) => setState(() => query = v.trim()),
            decoration: InputDecoration(
              hintText: 'Search country or code (e.g. Pakistan, +92)',
              hintStyle: const TextStyle(color: textGray, fontSize: 13),
              prefixIcon: const Icon(Icons.search_rounded, color: primaryGreen),
              filled: true,
              fillColor: const Color(0xFFF7F8F6),
              contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: borderGray),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: borderGray),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: primaryGreen, width: 1.4),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: (screenHeight * 0.45).clamp(160.0, 360.0),
              ),
              child: filtered.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        heightFactor: 1,
                        child: Text(
                          'No matching country found',
                          style: TextStyle(color: textGray),
                        ),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 4),
                    itemBuilder: (context, index) {
                      final c = filtered[index];
                      final isSelected = c.isoCode == widget.selectedCountry.isoCode &&
                          c.dialCode == widget.selectedCountry.dialCode;
                      return ListTile(
                        onTap: () => Navigator.of(context).pop(c),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        tileColor: isSelected ? lightGreenBg : Colors.transparent,
                        leading: Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isSelected ? Colors.white : const Color(0xFFF7F8F6),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(c.flag, style: const TextStyle(fontSize: 20)),
                        ),
                        title: Text(
                          c.name,
                          style: TextStyle(
                            color: textDark,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                            fontSize: 14.5,
                          ),
                        ),
                        subtitle: Text(
                          c.isoCode == 'PK'
                              ? '${c.dialCode} · 11 digits (03XX XXXXXXX)'
                              : '${c.dialCode} · ${c.minDigits == c.maxDigits ? "${c.minDigits} digits" : "${c.minDigits}-${c.maxDigits} digits"}',
                          style: const TextStyle(color: textGray, fontSize: 12),
                        ),
                        trailing: isSelected
                            ? const Icon(Icons.check_circle_rounded, color: primaryGreen)
                            : Text(
                                c.dialCode,
                                style: const TextStyle(
                                  color: textDark,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      );
                    },
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
