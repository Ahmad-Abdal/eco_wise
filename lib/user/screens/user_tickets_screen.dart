import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/support_providers.dart';
import '../../shared/screens/app_info_screens.dart';
import '../../shared/screens/ticket_detail_screen.dart';

/// User FAQs & Support hub linking straight to ticket generation & live ticket threads.
class UserFaqsAndSupportPage extends ConsumerWidget {
  const UserFaqsAndSupportPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ticketsAsync = ref.watch(userTicketsStreamProvider);
    final openCount = ticketsAsync.maybeWhen(
      data: (list) => list.where((t) => !t.isDone).length,
      orElse: () => 0,
    );

    return FaqsSupportScreen(
      supportTicketsBanner: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFF1B7A43).withValues(alpha: 0.3)),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF1B7A43).withValues(alpha: 0.06),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE7F4EC),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.support_agent_rounded, color: Color(0xFF1B7A43), size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Need Help? Contact Super Admin',
                        style: TextStyle(
                          color: Color(0xFF1A1A1A),
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        openCount > 0
                            ? 'You have $openCount active support ticket${openCount == 1 ? '' : 's'}'
                            : 'Generate a ticket to report an issue or service complaint',
                        style: const TextStyle(color: Color(0xFF6B6B6B), fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFF1B7A43)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const UserTicketsScreen()),
                      );
                    },
                    child: const Text(
                      'My Tickets',
                      style: TextStyle(color: Color(0xFF1B7A43), fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1B7A43),
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const UserTicketsScreen(openComposerOnStart: true),
                        ),
                      );
                    },
                    icon: const Icon(Icons.add_rounded, color: Colors.white, size: 18),
                    label: const Text(
                      'Generate Ticket',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class UserTicketsScreen extends ConsumerStatefulWidget {
  final bool openComposerOnStart;

  const UserTicketsScreen({super.key, this.openComposerOnStart = false});

  @override
  ConsumerState<UserTicketsScreen> createState() => UserTicketsScreenState();
}

class UserTicketsScreenState extends ConsumerState<UserTicketsScreen> {
  static const Color pureWhite = Colors.white;
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);
  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color lightGreenBg = Color(0xFFE7F4EC);
  static const Color borderGray = Color(0xFFE0E0E0);
  static const Color sectionFill = Color(0xFFF7F8F6);

  @override
  void initState() {
    super.initState();
    if (widget.openComposerOnStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) openCreateTicketSheet();
      });
    }
  }

  Future<void> openCreateTicketSheet() async {
    final created = await showModalBottomSheet<SupportTicket>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: pureWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const _CreateTicketBottomSheet(),
    );

    if (created != null && mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TicketDetailScreen(
            ticketId: created.id,
            isAdmin: false,
            onCreateNewTicket: openCreateTicketSheet,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ticketsAsync = ref.watch(userTicketsStreamProvider);

    return Scaffold(
      backgroundColor: sectionFill,
      appBar: AppBar(
        backgroundColor: pureWhite,
        elevation: 0,
        iconTheme: const IconThemeData(color: textDark),
        title: const Text(
          'My Support Tickets',
          style: TextStyle(color: textDark, fontWeight: FontWeight.bold),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: primaryGreen,
        onPressed: openCreateTicketSheet,
        icon: const Icon(Icons.add_rounded, color: pureWhite),
        label: const Text('New Ticket', style: TextStyle(color: pureWhite, fontWeight: FontWeight.bold)),
      ),
      body: ticketsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator(color: primaryGreen)),
        error: (_, _) => const Center(child: Text('Could not load support tickets.')),
        data: (tickets) {
          if (tickets.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 82,
                      height: 82,
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: lightGreenBg),
                      child: const Icon(Icons.support_agent_rounded, color: primaryGreen, size: 40),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'No Support Tickets Yet',
                      style: TextStyle(color: textDark, fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Facing an issue with a service, store, or product? Generate a ticket and Super Admin will review it shortly.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: textGray, fontSize: 13.5, height: 1.45),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryGreen,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                      ),
                      onPressed: openCreateTicketSheet,
                      icon: const Icon(Icons.add_circle_outline_rounded, color: pureWhite),
                      label: const Text(
                        'Generate Support Ticket',
                        style: TextStyle(color: pureWhite, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
            itemCount: tickets.length,
            itemBuilder: (context, index) {
              final t = tickets[index];
              return GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => TicketDetailScreen(
                        ticketId: t.id,
                        isAdmin: false,
                        onCreateNewTicket: openCreateTicketSheet,
                      ),
                    ),
                  );
                },
                child: Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: pureWhite,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: borderGray),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: lightGreenBg,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              t.category,
                              style: const TextStyle(color: primaryGreen, fontSize: 11, fontWeight: FontWeight.w700),
                            ),
                          ),
                          if (t.isStoreTicket)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color: sectionFill,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: borderGray),
                              ),
                              child: Text(
                                t.storeName ?? 'Store',
                                style: const TextStyle(color: textDark, fontSize: 11, fontWeight: FontWeight.w600),
                              ),
                            ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: t.statusColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              t.statusLabel,
                              style: TextStyle(color: t.statusColor, fontSize: 11, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        t.subject,
                        style: const TextStyle(color: textDark, fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        t.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: textGray, fontSize: 12.5, height: 1.4),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Updated ${formatTicketTimestamp(t.updatedAt)}',
                            style: const TextStyle(color: textGray, fontSize: 11),
                          ),
                          const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('Open chat', style: TextStyle(color: primaryGreen, fontSize: 12, fontWeight: FontWeight.w700)),
                              Icon(Icons.chevron_right_rounded, color: primaryGreen, size: 16),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _CreateTicketBottomSheet extends ConsumerStatefulWidget {
  const _CreateTicketBottomSheet();

  @override
  ConsumerState<_CreateTicketBottomSheet> createState() => _CreateTicketBottomSheetState();
}

class _CreateTicketBottomSheetState extends ConsumerState<_CreateTicketBottomSheet> {
  static const Color pureWhite = Colors.white;
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);
  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color borderGray = Color(0xFFE0E0E0);
  static const Color sectionFill = Color(0xFFF7F8F6);

  final formKey = GlobalKey<FormState>();
  final subjectController = TextEditingController();
  final descriptionController = TextEditingController();
  String selectedCategory = ticketCategories.first;
  SupportStoreChoice? selectedStore;
  bool isSubmitting = false;

  @override
  void dispose() {
    subjectController.dispose();
    descriptionController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!formKey.currentState!.validate() || isSubmitting) return;
    setState(() => isSubmitting = true);
    try {
      final ticket = await ref.read(supportControllerProvider).createTicket(
            subject: subjectController.text.trim(),
            category: selectedCategory,
            description: descriptionController.text.trim(),
            storeId: selectedStore?.id,
            storeName: selectedStore?.name,
            vendorId: selectedStore?.vendorId,
            vendorName: selectedStore?.vendorName,
          );
      if (!mounted) return;
      Navigator.pop(context, ticket);
    } catch (e) {
      if (!mounted) return;
      setState(() => isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not submit ticket: $e'), backgroundColor: Colors.redAccent),
      );
    }
  }

  InputDecoration _decoration(String label, {String? hint}) => InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: const TextStyle(color: textGray, fontSize: 13.5),
        filled: true,
        fillColor: sectionFill,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: borderGray)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: borderGray)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: primaryGreen, width: 1.5)),
      );

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final storesAsync = ref.watch(supportStoreChoicesProvider);
    final storeChoices = storesAsync.asData?.value ?? const <SupportStoreChoice>[];

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 14, 20, inset + 24),
      child: Form(
        key: formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: borderGray, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Generate Support Ticket',
              style: TextStyle(color: textDark, fontSize: 19, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            const Text(
              'Select a store to connect directly with its vendor (or leave general for Super Admin).',
              style: TextStyle(color: textGray, fontSize: 13),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<SupportStoreChoice?>(
              initialValue: selectedStore,
              decoration: _decoration('Related Store (Optional)'),
              dropdownColor: pureWhite,
              isExpanded: true,
              items: [
                const DropdownMenuItem<SupportStoreChoice?>(
                  value: null,
                  child: Text('General EcoWise / Super Admin'),
                ),
                ...storeChoices.map(
                  (s) => DropdownMenuItem<SupportStoreChoice?>(
                    value: s,
                    child: Text(
                      s.vendorId != null ? '${s.name} (Vendor Support)' : s.name,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
              onChanged: (v) => setState(() => selectedStore = v),
            ),
            if (selectedStore != null && selectedStore!.vendorId != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFE7F4EC),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.storefront_rounded, size: 16, color: primaryGreen),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${selectedStore!.name} vendor joins this ticket immediately. Super Admin steps in if unresolved after 24 hours.',
                        style: const TextStyle(color: primaryGreen, fontSize: 11.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: selectedCategory,
              decoration: _decoration('Issue Category'),
              dropdownColor: pureWhite,
              items: ticketCategories
                  .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => selectedCategory = v);
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: subjectController,
              style: const TextStyle(color: textDark),
              decoration: _decoration('Subject', hint: 'Short summary of your issue'),
              validator: (v) {
                final t = (v ?? '').trim();
                if (t.isEmpty) return 'Enter a subject';
                if (t.length < 4) return 'Subject must be at least 4 characters';
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: descriptionController,
              maxLines: 4,
              style: const TextStyle(color: textDark),
              decoration: _decoration(
                'Describe your problem',
                hint: 'Share details (store/product/service issue, what happened, etc.)',
              ),
              validator: (v) {
                final t = (v ?? '').trim();
                if (t.isEmpty) return 'Describe your problem';
                if (t.length < 10) return 'Please add at least 10 characters explaining the issue';
                return null;
              },
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryGreen,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: isSubmitting ? null : _submit,
                child: isSubmitting
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(color: pureWhite, strokeWidth: 2.2),
                      )
                    : const Text(
                        'Submit Ticket to Super Admin',
                        style: TextStyle(color: pureWhite, fontSize: 15, fontWeight: FontWeight.bold),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
