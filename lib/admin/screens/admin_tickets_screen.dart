import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/support_providers.dart';
import '../../shared/screens/ticket_detail_screen.dart';

/// Admin Support Tickets inbox displaying all tickets (highlighting urgent
/// >=24h unresolved User <-> Vendor disputes while keeping under-24h store
/// tickets in monitoring view until escalation).
class AdminTicketsScreen extends ConsumerStatefulWidget {
  const AdminTicketsScreen({super.key});

  @override
  ConsumerState<AdminTicketsScreen> createState() => _AdminTicketsScreenState();
}

class _AdminTicketsScreenState extends ConsumerState<AdminTicketsScreen> {
  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color lightGreenBg = Color(0xFFE7F4EC);
  static const Color sectionFill = Color(0xFFF7F8F6);
  static const Color borderGray = Color(0xFFE0E0E0);
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);

  String _selectedStatus = 'all';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  static const List<({String key, String label})> _filters = [
    (key: 'all', label: 'All'),
    (key: 'urgent', label: 'Urgent 24h+'),
    (key: 'open', label: 'Open'),
    (key: 'in_review', label: 'In Review'),
    (key: 'not_done', label: 'Not Done'),
    (key: 'done', label: 'Done'),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<SupportTicket> _applyFilter(List<SupportTicket> tickets) {
    final query = _searchQuery.trim().toLowerCase();
    return tickets.where((t) {
      if (_selectedStatus == 'urgent') {
        if (!t.isEscalatedUrgent()) return false;
      } else if (_selectedStatus != 'all') {
        final effectiveStatus = t.status == 'in_progress' ? 'in_review' : t.status;
        if (effectiveStatus != _selectedStatus) return false;
      }
      if (query.isEmpty) return true;
      return t.subject.toLowerCase().contains(query) ||
          t.description.toLowerCase().contains(query) ||
          t.userName.toLowerCase().contains(query) ||
          t.userEmail.toLowerCase().contains(query) ||
          (t.storeName ?? '').toLowerCase().contains(query) ||
          t.category.toLowerCase().contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final ticketsAsync = ref.watch(adminAllTicketsStreamProvider);
    final urgentCount = ref.watch(adminUrgentTicketsCountProvider);

    return Scaffold(
      backgroundColor: sectionFill,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: textDark),
        title: const Text(
          'Support Tickets',
          style: TextStyle(color: textDark, fontWeight: FontWeight.bold),
        ),
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            child: Column(
              children: [
                if (urgentCount > 0)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFEFEF),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.redAccent.withValues(alpha: 0.45)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.notification_important_rounded, color: Colors.redAccent, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Urgent Review Needed: $urgentCount store ticket${urgentCount == 1 ? ' has' : 's have'} exceeded 24 hours without resolution.',
                            style: const TextStyle(
                              color: Color(0xFFB3261E),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                TextField(
                  controller: _searchController,
                  onChanged: (val) => setState(() => _searchQuery = val),
                  decoration: InputDecoration(
                    hintText: 'Search by subject, store, user, email...',
                    hintStyle: const TextStyle(color: textGray, fontSize: 13.5),
                    prefixIcon: const Icon(Icons.search_rounded, color: textGray),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18, color: textGray),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: sectionFill,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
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
                      borderSide: const BorderSide(color: primaryGreen, width: 1.5),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ticketsAsync.when(
                  loading: () => const SizedBox.shrink(),
                  error: (_, _) => const SizedBox.shrink(),
                  data: (allTickets) {
                    return SizedBox(
                      height: 36,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _filters.length,
                        separatorBuilder: (context, index) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final filter = _filters[index];
                          final count = filter.key == 'all'
                              ? allTickets.length
                              : (filter.key == 'urgent'
                                  ? allTickets.where((t) => t.isEscalatedUrgent()).length
                                  : allTickets.where((t) {
                                      final s = t.status == 'in_progress' ? 'in_review' : t.status;
                                      return s == filter.key;
                                    }).length);
                          final isSelected = _selectedStatus == filter.key;
                          final isUrgentTab = filter.key == 'urgent';
                          return ChoiceChip(
                            label: Text('${filter.label} ($count)'),
                            selected: isSelected,
                            onSelected: (_) => setState(() => _selectedStatus = filter.key),
                            selectedColor: isUrgentTab ? Colors.redAccent : primaryGreen,
                            backgroundColor: isUrgentTab && count > 0
                                ? const Color(0xFFFFEFEF)
                                : sectionFill,
                            labelStyle: TextStyle(
                              color: isSelected
                                  ? Colors.white
                                  : (isUrgentTab && count > 0 ? Colors.redAccent : textDark),
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                              side: BorderSide(
                                color: isSelected
                                    ? (isUrgentTab ? Colors.redAccent : primaryGreen)
                                    : borderGray,
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: ticketsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator(color: primaryGreen)),
              error: (error, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline_rounded, color: Colors.redAccent, size: 42),
                      const SizedBox(height: 12),
                      const Text(
                        'Unable to load support tickets.',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: textDark),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '$error',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: textGray, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
              data: (tickets) {
                final filtered = _applyFilter(tickets);
                if (filtered.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 68,
                            height: 68,
                            decoration: const BoxDecoration(
                              color: lightGreenBg,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.mark_chat_read_outlined,
                              color: primaryGreen,
                              size: 32,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            tickets.isEmpty
                                ? 'No support tickets yet'
                                : 'No tickets match your filter',
                            style: const TextStyle(
                              color: textDark,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            tickets.isEmpty
                                ? 'User complaints and vendor disputes will appear here in real time.'
                                : 'Try clearing your search or selecting a different status filter.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: textGray, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                  itemCount: filtered.length,
                  separatorBuilder: (context, index) => const SizedBox(height: 12),
                  itemBuilder: (context, index) => _AdminTicketCard(
                    ticket: filtered[index],
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => TicketDetailScreen(
                          ticketId: filtered[index].id,
                          isAdmin: true,
                          viewerRole: TicketViewerRole.admin,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminTicketCard extends StatelessWidget {
  final SupportTicket ticket;
  final VoidCallback onTap;

  const _AdminTicketCard({required this.ticket, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final updatedLabel = formatTicketTimestamp(ticket.updatedAt);
    final isUrgent = ticket.isEscalatedUrgent();
    final isMonitoringOnly = ticket.isStoreTicket && !ticket.canAdminInterfere();
    final remaining = ticket.timeUntilAdminEscalation();

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isUrgent
                  ? Colors.redAccent.withValues(alpha: 0.65)
                  : (ticket.isDone
                      ? const Color(0xFFE0E0E0)
                      : ticket.statusColor.withValues(alpha: 0.3)),
              width: isUrgent ? 1.4 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: ticket.statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      ticket.statusLabel,
                      style: TextStyle(
                        color: ticket.statusColor,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (isUrgent)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFEFEF),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.priority_high_rounded, size: 13, color: Colors.redAccent),
                          SizedBox(width: 2),
                          Text(
                            'Urgent Review (24h+)',
                            style: TextStyle(
                              color: Colors.redAccent,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (isMonitoringOnly)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF5FD),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        'Vendor Handling · ${remaining.inHours}h ${remaining.inMinutes % 60}m left',
                        style: const TextStyle(
                          color: Color(0xFF1E4E79),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (ticket.isStoreTicket)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3F5F3),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        ticket.storeName ?? 'Store',
                        style: const TextStyle(
                          color: Color(0xFF4B554E),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                ticket.subject,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF1A1A1A),
                  fontSize: 15.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                ticket.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF5E5E5E),
                  fontSize: 13,
                  height: 1.38,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(Icons.person_outline_rounded, size: 16, color: Color(0xFF1B7A43)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      ticket.userEmail.isNotEmpty
                          ? '${ticket.userName} · $updatedLabel'
                          : '${ticket.userName} · $updatedLabel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF424242),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isMonitoringOnly ? 'Monitor' : 'Open',
                    style: const TextStyle(
                      color: Color(0xFF1B7A43),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 2),
                  const Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 12,
                    color: Color(0xFF1B7A43),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
