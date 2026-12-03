import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class DashboardStats {
  final int storeCount;
  final int productCount;
  final int userCount;
  final int scanCount;

  const DashboardStats({
    required this.storeCount,
    required this.productCount,
    required this.userCount,
    required this.scanCount,
  });
}

class StoreOverview {
  final String name;
  final int productCount;

  const StoreOverview({required this.name, required this.productCount});
}

enum ActivityType {
  productAdded,
  productUpdated,
  productScanned,
  userJoined,
  vendorApplied,
  supportTicket,
}

class ActivityItem {
  final ActivityType type;
  final String title;
  final String? subtitle;
  final String timeAgo;
  final DateTime? timestamp;

  const ActivityItem({
    required this.type,
    required this.title,
    this.subtitle,
    required this.timeAgo,
    this.timestamp,
  });
}

typedef RawActivityRecord = ({
  ActivityType type,
  String title,
  String? subtitle,
  DateTime timestamp,
});

/// Formats a timestamp into a compact human-readable relative label.
String formatActivityTimeAgo(DateTime timestamp, {DateTime? now}) {
  final current = (now ?? DateTime.now()).toUtc();
  final target = timestamp.toUtc();
  final diff = current.difference(target);
  if (diff.isNegative || diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  final local = target.toLocal();
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${months[local.month - 1]} ${local.day}';
}

/// Merges heterogeneous timestamped records, sorts newest-first, and caps at [limit].
List<ActivityItem> mergeAndSortActivities(
  List<RawActivityRecord> records, {
  int limit = 15,
  DateTime? now,
}) {
  final sorted = List<RawActivityRecord>.from(records)
    ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

  return sorted
      .take(limit)
      .map(
        (r) => ActivityItem(
          type: r.type,
          title: r.title,
          subtitle: r.subtitle,
          timeAgo: formatActivityTimeAgo(r.timestamp, now: now),
          timestamp: r.timestamp,
        ),
      )
      .toList();
}

SupabaseClient get supabase => Supabase.instance.client;

Future<int> countRows(String table) async {
  try {
    final response = await supabase.from(table).select().count(CountOption.exact);
    return response.count;
  } catch (_) {
    return 0;
  }
}

final adminDisplayNameProvider = Provider.autoDispose<String?>((ref) {
  final user = supabase.auth.currentUser;
  final name = user?.userMetadata?['name'] as String?;
  return (name != null && name.trim().isNotEmpty) ? name.trim() : null;
});

final dashboardStatsProvider = FutureProvider.autoDispose<DashboardStats>((ref) async {
  final results = await Future.wait([
    countRows('stores'),
    countRows('products'),
    countRows('profiles'),
    countRows('scans'),
  ]);

  return DashboardStats(
    storeCount: results[0],
    productCount: results[1],
    userCount: results[2],
    scanCount: results[3],
  );
});

final storesOverviewProvider = FutureProvider.autoDispose<List<StoreOverview>>((ref) async {
  try {
    final response =
        await supabase.from('stores').select('name, products(count)');

    return (response as List<dynamic>).map((row) {
      final productsField = row['products'];
      var count = 0;
      if (productsField is List && productsField.isNotEmpty) {
        count = (productsField.first['count'] as int?) ?? 0;
      }
      return StoreOverview(
        name: row['name'] as String? ?? 'Unnamed store',
        productCount: count,
      );
    }).toList();
  } catch (_) {
    return [];
  }
});

/// Live recent platform activity aggregated from scans, user registrations,
/// new catalog products, vendor applications, and support tickets.
final recentActivityProvider = FutureProvider.autoDispose<List<ActivityItem>>((ref) async {
  final records = <RawActivityRecord>[];
  final Map<String, String> userNameMap = {};
  final Map<String, String> productNameMap = {};

  // 1. User signups (profiles)
  try {
    final profileRows = await supabase
        .from('profiles')
        .select('id, name, email, role, created_at')
        .order('created_at', ascending: false)
        .limit(40);

    for (final row in (profileRows as List<dynamic>)) {
      final m = row as Map<String, dynamic>;
      final id = m['id'] as String?;
      final name = (m['name'] as String? ?? '').trim();
      final email = (m['email'] as String? ?? '').trim();
      final role = (m['role'] as String? ?? 'user').trim();
      final display = name.isNotEmpty ? name : (email.isNotEmpty ? email.split('@').first : 'EcoWise User');
      if (id != null) userNameMap[id] = display;

      if (role == 'admin') continue;
      final createdAt = DateTime.tryParse(m['created_at'] as String? ?? '');
      if (createdAt != null && records.where((r) => r.type == ActivityType.userJoined).length < 18) {
        records.add((
          type: ActivityType.userJoined,
          title: '$display joined EcoWise',
          subtitle: role == 'vendor' ? 'Vendor account · $email' : 'New member · $email',
          timestamp: createdAt,
        ));
      }
    }
  } catch (_) {}

  // 2. Recent product additions + cache product names for scan labels
  try {
    final productRows = await supabase
        .from('products')
        .select('id, name, eco_score, created_at')
        .order('created_at', ascending: false)
        .limit(120);

    for (final row in (productRows as List<dynamic>)) {
      final m = row as Map<String, dynamic>;
      final id = m['id']?.toString();
      final name = (m['name'] as String? ?? 'Unnamed Product').trim();
      final ecoScore = (m['eco_score'] as num?)?.toInt();
      if (id != null) productNameMap[id] = name;

      final createdAt = DateTime.tryParse(m['created_at'] as String? ?? '');
      if (createdAt != null && records.where((r) => r.type == ActivityType.productAdded).length < 12) {
        records.add((
          type: ActivityType.productAdded,
          title: 'Product added: $name',
          subtitle: ecoScore != null ? 'Eco Score $ecoScore/100' : 'Added to marketplace',
          timestamp: createdAt,
        ));
      }
    }
  } catch (_) {}

  // 3. Recent user product scans
  try {
    final scanRows = await supabase
        .from('scans')
        .select('product_id, user_id, scanned_at')
        .order('scanned_at', ascending: false)
        .limit(20);

    for (final row in (scanRows as List<dynamic>)) {
      final m = row as Map<String, dynamic>;
      final pid = m['product_id']?.toString() ?? '';
      final uid = m['user_id']?.toString() ?? '';
      final scannedAt = DateTime.tryParse(m['scanned_at'] as String? ?? '');
      if (scannedAt == null) continue;

      final userName = userNameMap[uid] ?? 'A shopper';
      final productName = productNameMap[pid] ?? 'Eco product';
      records.add((
        type: ActivityType.productScanned,
        title: '$userName scanned $productName',
        subtitle: 'User product scan',
        timestamp: scannedAt,
      ));
    }
  } catch (_) {}

  // 4. Recent vendor applications
  try {
    final appRows = await supabase
        .from('vendor_applications')
        .select('owner_name, store_name, status, created_at')
        .order('created_at', ascending: false)
        .limit(10);

    for (final row in (appRows as List<dynamic>)) {
      final m = row as Map<String, dynamic>;
      final storeName = (m['store_name'] as String? ?? 'New Store').trim();
      final ownerName = (m['owner_name'] as String? ?? '').trim();
      final status = (m['status'] as String? ?? 'pending').trim();
      final createdAt = DateTime.tryParse(m['created_at'] as String? ?? '');
      if (createdAt == null) continue;

      records.add((
        type: ActivityType.vendorApplied,
        title: 'Store application: $storeName',
        subtitle: ownerName.isNotEmpty ? 'By $ownerName · Status: $status' : 'Status: $status',
        timestamp: createdAt,
      ));
    }
  } catch (_) {}

  // 5. Recent support tickets
  try {
    final ticketRows = await supabase
        .from('support_tickets')
        .select('subject, user_name, store_name, status, created_at')
        .order('created_at', ascending: false)
        .limit(12);

    for (final row in (ticketRows as List<dynamic>)) {
      final m = row as Map<String, dynamic>;
      final subject = (m['subject'] as String? ?? 'Support request').trim();
      final userName = (m['user_name'] as String? ?? 'User').trim();
      final storeName = (m['store_name'] as String? ?? '').trim();
      final createdAt = DateTime.tryParse(m['created_at'] as String? ?? '');
      if (createdAt == null) continue;

      records.add((
        type: ActivityType.supportTicket,
        title: 'Ticket: $subject',
        subtitle: storeName.isNotEmpty ? 'From $userName · Store: $storeName' : 'From $userName',
        timestamp: createdAt,
      ));
    }
  } catch (_) {}

  return mergeAndSortActivities(records, limit: 50);
});
