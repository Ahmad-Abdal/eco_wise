import 'package:flutter/material.dart';

class _EcoColors {
  static const Color pureWhite = Colors.white;
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);
  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color accentGreen = Color(0xFF2FA362);
  static const Color lightGreenBg = Color(0xFFE7F4EC);
  static const Color borderGray = Color(0xFFE0E0E0);
  static const Color sectionFill = Color(0xFFF7F8F6);
}

Widget _buildSectionCard({
  required IconData icon,
  required String title,
  required String body,
}) {
  return Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: _EcoColors.pureWhite,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: _EcoColors.borderGray),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.03),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: _EcoColors.lightGreenBg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: _EcoColors.primaryGreen, size: 21),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: _EcoColors.textDark,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                body,
                style: const TextStyle(
                  color: _EcoColors.textGray,
                  fontSize: 13.2,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

Widget _buildHeroBanner({
  required IconData icon,
  required String title,
  required String subtitle,
}) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    margin: const EdgeInsets.only(bottom: 20),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [_EcoColors.primaryGreen, _EcoColors.accentGreen],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(22),
    ),
    child: Row(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(icon, color: Colors.white, size: 28),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.88),
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Unique "About EcoWise" screen explaining mission, 5-factor Eco-Score & AI swaps.
class AboutEcoWiseScreen extends StatelessWidget {
  const AboutEcoWiseScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _EcoColors.sectionFill,
      appBar: AppBar(
        backgroundColor: _EcoColors.pureWhite,
        elevation: 0,
        iconTheme: const IconThemeData(color: _EcoColors.textDark),
        title: const Text(
          'About EcoWise',
          style: TextStyle(color: _EcoColors.textDark, fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 32),
        children: [
          _buildHeroBanner(
            icon: Icons.eco_rounded,
            title: 'Smart Sustainable Shopping',
            subtitle: 'Helping everyday shoppers find verified eco-friendly swaps across local and online stores in Pakistan.',
          ),
          _buildSectionCard(
            icon: Icons.analytics_outlined,
            title: 'How Eco-Score Is Calculated',
            body: 'Every product receives a dynamic 0-100 score averaged evenly across 5 sustainability pillars: Material, Reusability, Recyclability, Packaging Footprint, and Eco Certification.',
          ),
          _buildSectionCard(
            icon: Icons.auto_awesome_rounded,
            title: 'AI Greener Swaps',
            body: 'When you scan a QR code or inspect a low-scoring product, EcoWise semantic AI compares items of the exact same product type and highlights higher Eco-Score replacements.',
          ),
          _buildSectionCard(
            icon: Icons.storefront_rounded,
            title: 'Verified Local & Online Vendors',
            body: 'Partners apply with full store verification and admin approval so buyers can compare prices, read community reviews, and get directions or visit official store websites safely.',
          ),
        ],
      ),
    );
  }
}

/// Dedicated Privacy Policy screen.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _EcoColors.sectionFill,
      appBar: AppBar(
        backgroundColor: _EcoColors.pureWhite,
        elevation: 0,
        iconTheme: const IconThemeData(color: _EcoColors.textDark),
        title: const Text(
          'Privacy Policy',
          style: TextStyle(color: _EcoColors.textDark, fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 32),
        children: [
          _buildHeroBanner(
            icon: Icons.privacy_tip_outlined,
            title: 'Your Privacy Matters',
            subtitle: 'Last updated December 2026 · Clear practices on how EcoWise protects your account and activity.',
          ),
          _buildSectionCard(
            icon: Icons.person_outline_rounded,
            title: 'Account & Profile Data',
            body: 'We collect only the information needed to run your EcoWise experience: your name, verified email address, optional profile photo, city, and sustainability preferences.',
          ),
          _buildSectionCard(
            icon: Icons.qr_code_scanner_rounded,
            title: 'Scans, Wishlist & Support Tickets',
            body: 'Your product scans, saved wishlist items, and support ticket conversations with Super Admin are scoped privately to your account under Supabase Row Level Security.',
          ),
          _buildSectionCard(
            icon: Icons.location_on_outlined,
            title: 'Location Access',
            body: 'Location permission is requested only to calculate distances to nearby physical eco-friendly stores and compare store proximity. Online stores never track location.',
          ),
          _buildSectionCard(
            icon: Icons.lock_outline_rounded,
            title: 'No Third-Party Data Selling',
            body: 'EcoWise never sells your personal email, phone number, or shopping history to external advertisers or brokers.',
          ),
        ],
      ),
    );
  }
}

/// Unique Terms & Community Guidelines screen.
class TermsGuidelinesScreen extends StatelessWidget {
  const TermsGuidelinesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _EcoColors.sectionFill,
      appBar: AppBar(
        backgroundColor: _EcoColors.pureWhite,
        elevation: 0,
        iconTheme: const IconThemeData(color: _EcoColors.textDark),
        title: const Text(
          'Terms & Guidelines',
          style: TextStyle(color: _EcoColors.textDark, fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 32),
        children: [
          _buildHeroBanner(
            icon: Icons.gavel_rounded,
            title: 'Platform Terms & Eco Pledge',
            subtitle: 'Fair marketplace standards keeping EcoWise honest and reliable for shoppers and vendors.',
          ),
          _buildSectionCard(
            icon: Icons.verified_user_outlined,
            title: '1. Authentic Accounts Only',
            body: 'Users and vendors must register with valid, unique credentials (@gmail.com, @ecowise.com, or @ecowise.pk). Duplicate shop names or phone numbers are not permitted.',
          ),
          _buildSectionCard(
            icon: Icons.fact_check_outlined,
            title: '2. Honest Sustainability Claims',
            body: 'Vendors must accurately report product materials, packaging levels, reusability, recyclability, and certifications. Misleading eco-claims may lead to listing removal.',
          ),
          _buildSectionCard(
            icon: Icons.star_outline_rounded,
            title: '3. Respectful Reviews & Support',
            body: 'Store ratings and support tickets must remain respectful and accurate. Abusive language or spam tickets may result in account suspension.',
          ),
          _buildSectionCard(
            icon: Icons.info_outline_rounded,
            title: '4. Informational Guidance',
            body: 'Prices, stock availability, and distances shown in EcoWise reflect vendor updates; please confirm final availability directly with the store before purchase.',
          ),
        ],
      ),
    );
  }
}

class _FaqEntry {
  final String question;
  final String answer;
  const _FaqEntry(this.question, this.answer);
}

/// Frequently Asked Questions screen with direct entry into Support Tickets (Super Admin).
class FaqsSupportScreen extends StatefulWidget {
  final Widget? supportTicketsBanner;

  const FaqsSupportScreen({super.key, this.supportTicketsBanner});

  @override
  State<FaqsSupportScreen> createState() => _FaqsSupportScreenState();
}

class _FaqsSupportScreenState extends State<FaqsSupportScreen> {
  static const List<_FaqEntry> _faqs = [
    _FaqEntry(
      'How do I complain or report an issue with a service or store?',
      'Scroll down to the "Contact Super Admin" section on this page and tap "Generate Support Ticket". Describe your issue clearly and our Admin team will review it and reply directly in real time.',
    ),
    _FaqEntry(
      'How is the Eco-Score calculated?',
      'Eco-Score averages 5 sustainability factors from 0 to 100: Material, Reusable, Recyclable, Packaging footprint, and Certification status.',
    ),
    _FaqEntry(
      'Why does Compare Prices only appear on some products?',
      'Price comparison appears whenever 2 or more stores carry the same product name. Single-store products show "View Store" instead so buyers are not confused.',
    ),
    _FaqEntry(
      'How can I reply after my ticket is marked Done?',
      'Once Super Admin marks a ticket Done, that thread is closed cleanly. Simply create a new ticket from FAQs & Support whenever you have a new question or problem.',
    ),
    _FaqEntry(
      'How do vendors join EcoWise?',
      'Tap "Register as Vendor / Partner" on the Sign In screen, submit your verified mobile number, unique shop name, and store details, and wait for Admin review.',
    ),
  ];

  int? _expandedIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _EcoColors.sectionFill,
      appBar: AppBar(
        backgroundColor: _EcoColors.pureWhite,
        elevation: 0,
        iconTheme: const IconThemeData(color: _EcoColors.textDark),
        title: const Text(
          'FAQs & Support',
          style: TextStyle(color: _EcoColors.textDark, fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 32),
        children: [
          _buildHeroBanner(
            icon: Icons.help_outline_rounded,
            title: 'Frequently Asked Questions',
            subtitle: 'Find quick answers below or generate a support ticket to message Super Admin directly.',
          ),
          if (widget.supportTicketsBanner != null) ...[
            widget.supportTicketsBanner!,
            const SizedBox(height: 18),
          ],
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(
              'Common Questions',
              style: TextStyle(
                color: _EcoColors.textDark,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          for (var i = 0; i < _faqs.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: _EcoColors.pureWhite,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: _expandedIndex == i
                      ? _EcoColors.primaryGreen.withValues(alpha: 0.45)
                      : _EcoColors.borderGray,
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => setState(() => _expandedIndex = _expandedIndex == i ? null : i),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _faqs[i].question,
                              style: const TextStyle(
                                color: _EcoColors.textDark,
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          Icon(
                            _expandedIndex == i
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            color: _EcoColors.primaryGreen,
                          ),
                        ],
                      ),
                      if (_expandedIndex == i) ...[
                        const SizedBox(height: 10),
                        Text(
                          _faqs[i].answer,
                          style: const TextStyle(
                            color: _EcoColors.textGray,
                            fontSize: 13.2,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
