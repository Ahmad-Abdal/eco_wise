import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/support_providers.dart';
import '../../shared/screens/ticket_detail_screen.dart';

/// Vendor Support Tickets inbox displaying customer tickets raised against
/// this vendor's store in real time. Vendors can reply and update status
/// (`Done`, `In Review`, `Not Done`) with a reason.
class VendorTicketsScreen extends ConsumerStatefulWidget {
  const VendorTicketsScreen({super.key});

  @override
  ConsumerState<VendorTicketsScreen> createState() => _VendorTicketsScreenState();
}

class _VendorTicketsScreenState extends ConsumerState<VendorTicketsScreen> {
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
      if (_selectedStatus != 'all') {
        final effectiveStatus = t.status == 'in_progress' ? 'in_review' : t.status;
        if (effectiveStatus != _selectedStatus) return false;
      }
      if (query.isEmpty) return true;
      return t.subject.toLowerCase().contains(query) ||
          t.description.toLowerCase().contains(query) ||
          t.userName.toLowerCase().contains(query) ||
          t.category.toLowerCase().contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final ticketsAsync = ref.watch(vendorTicketsStreamProvider);

    return Scaffold(
      backgroundColor: sectionFill,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: textDark),
        title: const Text(
          'Store Support Tickets',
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
                TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  decoration: InputDecoration(
                    hintText: 'Search customer tickets...',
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
                              : allTickets.where((t) {
                                  final s = t.status == 'in_progress' ? 'in_review' : t.status;
                                  return s == filter.key;
                                }).length;
                          final selected = _selectedStatus == filter.key;
                          return ChoiceChip(
                            label: Text('${filter.label} ($count)'),
                            selected: selected,
                            onSelected: (_) => setState(() => _selectedStatus = filter.key),
                            selectedColor: primaryGreen,
                            backgroundColor: sectionFill,
                            labelStyle: TextStyle(
                              color: selected ? Colors.white : textDark,
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                              side: BorderSide(color: selected ? primaryGreen : borderGray),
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
                  child: Text('Could not load store tickets: $error'),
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
                              Icons.support_agent_rounded,
                              color: primaryGreen,
                              size: 32,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            tickets.isEmpty ? 'No customer tickets yet' : 'No matching tickets',
                            style: const TextStyle(
                              color: textDark,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Tickets raised by customers for your store appear here for direct resolution within 24 hours.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: textGray, fontSize: 13),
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
                  itemBuilder: (context, index) {
                    final ticket = filtered[index];
                    final isEscalated = ticket.isEscalatedUrgent();
                    return Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => TicketDetailScreen(
                              ticketId: ticket.id,
                              viewerRole: TicketViewerRole.vendor,
                            ),
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: isEscalated
                                  ? Colors.redAccent.withValues(alpha: 0.55)
                                  : (ticket.isDone
                                      ? borderGray
                                      : ticket.statusColor.withValues(alpha: 0.3)),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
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
                                  if (isEscalated) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.redAccent.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: const Text(
                                        'Escalated to Admin',
                                        style: TextStyle(
                                          color: Colors.redAccent,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                  const Spacer(),
                                  Text(
                                    formatTicketTimestamp(ticket.updatedAt),
                                    style: const TextStyle(color: textGray, fontSize: 11),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                ticket.subject,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: textDark,
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                ticket.description,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: textGray, fontSize: 13, height: 1.38),
                              ),
                              if (ticket.statusReason != null && ticket.statusReason!.trim().isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text(
                                  'Reason: ${ticket.statusReason!}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: primaryGreen,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  const Icon(Icons.person_outline_rounded, size: 15, color: primaryGreen),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      ticket.userName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: textDark,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const Text(
                                    'Open chat',
                                    style: TextStyle(
                                      color: primaryGreen,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const Icon(Icons.chevron_right_rounded, size: 16, color: primaryGreen),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
