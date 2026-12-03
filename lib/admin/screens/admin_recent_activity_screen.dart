import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/dashboard_providers.dart';

IconData iconForAdminActivity(ActivityType type) {
  switch (type) {
    case ActivityType.productAdded:
      return Icons.inventory_2_outlined;
    case ActivityType.productUpdated:
      return Icons.edit_outlined;
    case ActivityType.productScanned:
      return Icons.qr_code_scanner_rounded;
    case ActivityType.userJoined:
      return Icons.person_add_alt_1_outlined;
    case ActivityType.vendorApplied:
      return Icons.storefront_rounded;
    case ActivityType.supportTicket:
      return Icons.support_agent_rounded;
  }
}

/// Shared card widget for displaying a platform activity entry on both the
/// Admin Dashboard preview and the full Recent Activity screen.
class AdminActivityCard extends StatelessWidget {
  final ActivityItem item;
  final Color accentColor;

  const AdminActivityCard({
    super.key,
    required this.item,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE0E0E0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accentColor.withValues(alpha: 0.12),
            ),
            child: Icon(
              iconForAdminActivity(item.type),
              color: accentColor,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF1A1A1A),
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                if (item.subtitle != null && item.subtitle!.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    item.subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF6B6B6B),
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            item.timeAgo,
            style: TextStyle(
              color: const Color(0xFF6B6B6B).withValues(alpha: 0.78),
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-screen Admin Recent Activity feed with category filtering & pull-to-refresh.
class AdminRecentActivityScreen extends ConsumerStatefulWidget {
  const AdminRecentActivityScreen({super.key});

  @override
  ConsumerState<AdminRecentActivityScreen> createState() =>
      _AdminRecentActivityScreenState();
}

class _AdminRecentActivityScreenState
    extends ConsumerState<AdminRecentActivityScreen> {
  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color lightGreenBg = Color(0xFFE7F4EC);
  static const Color sectionFill = Color(0xFFF7F8F6);
  static const Color borderGray = Color(0xFFE0E0E0);
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);

  static const activityIconColors = [
    primaryGreen,
    Color(0xFF2FA362),
    Color(0xFF0E8A6E),
    Color(0xFF3E9B5E),
  ];

  ActivityType? _selectedFilter;

  static const List<({ActivityType? type, String label})> _filters = [
    (type: null, label: 'All'),
    (type: ActivityType.supportTicket, label: 'Tickets'),
    (type: ActivityType.productScanned, label: 'Scans'),
    (type: ActivityType.userJoined, label: 'Users'),
    (type: ActivityType.productAdded, label: 'Products'),
    (type: ActivityType.vendorApplied, label: 'Vendors'),
  ];

  @override
  Widget build(BuildContext context) {
    final activityAsync = ref.watch(recentActivityProvider);

    return Scaffold(
      backgroundColor: sectionFill,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: textDark),
        title: const Text(
          'All Recent Activity',
          style: TextStyle(color: textDark, fontWeight: FontWeight.bold),
        ),
      ),
      body: Column(
        children: [
          activityAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
            data: (allItems) => Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _filters.length,
                  separatorBuilder: (context, index) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final f = _filters[index];
                    final count = f.type == null
                        ? allItems.length
                        : allItems.where((a) => a.type == f.type).length;
                    final selected = _selectedFilter == f.type;
                    return ChoiceChip(
                      label: Text('${f.label} ($count)'),
                      selected: selected,
                      onSelected: (_) => setState(() => _selectedFilter = f.type),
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
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: primaryGreen,
              onRefresh: () async => ref.invalidate(recentActivityProvider),
              child: activityAsync.when(
                loading: () => const Center(
                  child: CircularProgressIndicator(color: primaryGreen),
                ),
                error: (error, _) => Center(
                  child: Text(
                    'Could not load activity: $error',
                    style: const TextStyle(color: textDark),
                  ),
                ),
                data: (items) {
                  final filtered = _selectedFilter == null
                      ? items
                      : items.where((a) => a.type == _selectedFilter).toList();

                  if (filtered.isEmpty) {
                    return ListView(
                      children: [
                        const SizedBox(height: 100),
                        Center(
                          child: Container(
                            width: 72,
                            height: 72,
                            decoration: const BoxDecoration(
                              color: lightGreenBg,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.history_rounded,
                              color: primaryGreen,
                              size: 34,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Center(
                          child: Text(
                            'No recent activity found',
                            style: TextStyle(
                              color: textDark,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Center(
                          child: Text(
                            'Try another filter or pull down to refresh.',
                            style: TextStyle(color: textGray, fontSize: 13),
                          ),
                        ),
                      ],
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) => AdminActivityCard(
                      item: filtered[index],
                      accentColor: activityIconColors[index % activityIconColors.length],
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
