import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/product.dart';

enum AnalyticsPeriod {
  today('Today'),
  thisWeek('This Week'),
  thisMonth('This Month'),
  allTime('All Time');

  final String label;
  const AnalyticsPeriod(this.label);
}

class CategoryShare {
  final String category;
  final int count;
  final double percent;

  const CategoryShare({required this.category, required this.count, required this.percent});
}

class DateBucketPoint {
  final String label;
  final int count;
  final DateTime start;

  const DateBucketPoint({
    required this.label,
    required this.count,
    required this.start,
  });
}

class MostScannedProduct {
  final String id;
  final String name;
  final int scanCount;
  final int ecoScore;

  const MostScannedProduct({
    required this.id,
    required this.name,
    required this.scanCount,
    required this.ecoScore,
  });
}

class AnalyticsSnapshot {
  final int userCount;
  final int productCount;
  final int storeCount;
  final int totalScanCount;
  final int successfulScanCount;
  final int uniqueScannerCount;
  final List<DateTime> userJoinDates;
  final List<DateTime> scanDates;
  final List<CategoryShare> categoryBreakdown;
  final List<Product> topRatedProducts;
  final List<MostScannedProduct> mostScannedProducts;

  const AnalyticsSnapshot({
    required this.userCount,
    required this.productCount,
    required this.storeCount,
    required this.totalScanCount,
    required this.successfulScanCount,
    required this.uniqueScannerCount,
    required this.userJoinDates,
    required this.scanDates,
    required this.categoryBreakdown,
    required this.topRatedProducts,
    required this.mostScannedProducts,
  });
}

const _shortMonths = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _formatShortDay(DateTime d) => '${_shortMonths[d.month - 1]} ${d.day}';
String _formatMonthYear(DateTime d) => "${_shortMonths[d.month - 1]} '${d.year % 100}";

/// Counts how many local timestamps fall inside [period] relative to [now].
int countEventsInPeriod(
  List<DateTime> timestamps,
  AnalyticsPeriod period, {
  DateTime? now,
}) {
  if (period == AnalyticsPeriod.allTime) return timestamps.length;

  final current = (now ?? DateTime.now()).toLocal();
  final todayStart = DateTime(current.year, current.month, current.day);
  final DateTime rangeStart;
  switch (period) {
    case AnalyticsPeriod.today:
      rangeStart = todayStart;
      break;
    case AnalyticsPeriod.thisWeek:
      rangeStart = todayStart.subtract(const Duration(days: 6));
      break;
    case AnalyticsPeriod.thisMonth:
      rangeStart = todayStart.subtract(const Duration(days: 29));
      break;
    case AnalyticsPeriod.allTime:
      return timestamps.length;
  }

  final rangeEnd = todayStart.add(const Duration(days: 1));
  return timestamps.where((ts) {
    final local = ts.toLocal();
    return !local.isBefore(rangeStart) && local.isBefore(rangeEnd);
  }).length;
}

/// Groups [timestamps] into ordered date/time buckets matching [period].
/// Sum of returned bucket counts equals `countEventsInPeriod(timestamps, period)`.
List<DateBucketPoint> buildDateBuckets(
  List<DateTime> timestamps,
  AnalyticsPeriod period, {
  DateTime? now,
}) {
  final current = (now ?? DateTime.now()).toLocal();
  final todayStart = DateTime(current.year, current.month, current.day);

  if (period == AnalyticsPeriod.today) {
    final labels = const ['00h', '04h', '08h', '12h', '16h', '20h'];
    final counts = List<int>.filled(6, 0);
    final tomorrowStart = todayStart.add(const Duration(days: 1));
    for (final ts in timestamps) {
      final local = ts.toLocal();
      if (!local.isBefore(todayStart) && local.isBefore(tomorrowStart)) {
        final idx = (local.hour ~/ 4).clamp(0, 5);
        counts[idx]++;
      }
    }
    return List.generate(
      6,
      (i) => DateBucketPoint(
        label: labels[i],
        count: counts[i],
        start: todayStart.add(Duration(hours: i * 4)),
      ),
    );
  }

  if (period == AnalyticsPeriod.thisWeek) {
    final counts = List<int>.filled(7, 0);
    final weekStart = todayStart.subtract(const Duration(days: 6));
    final tomorrowStart = todayStart.add(const Duration(days: 1));
    for (final ts in timestamps) {
      final local = ts.toLocal();
      if (!local.isBefore(weekStart) && local.isBefore(tomorrowStart)) {
        final dayDiff = DateTime(local.year, local.month, local.day)
            .difference(weekStart)
            .inDays;
        if (dayDiff >= 0 && dayDiff < 7) {
          counts[dayDiff]++;
        }
      }
    }
    return List.generate(7, (i) {
      final day = weekStart.add(Duration(days: i));
      return DateBucketPoint(
        label: i == 6 ? 'Today' : _formatShortDay(day),
        count: counts[i],
        start: day,
      );
    });
  }

  if (period == AnalyticsPeriod.thisMonth) {
    // 6 buckets x 5 days = 30 days ending at todayStart
    final counts = List<int>.filled(6, 0);
    final monthStart = todayStart.subtract(const Duration(days: 29));
    final tomorrowStart = todayStart.add(const Duration(days: 1));
    for (final ts in timestamps) {
      final local = ts.toLocal();
      if (!local.isBefore(monthStart) && local.isBefore(tomorrowStart)) {
        final dayDiff = DateTime(local.year, local.month, local.day)
            .difference(monthStart)
            .inDays;
        final bucketIdx = (dayDiff ~/ 5).clamp(0, 5);
        counts[bucketIdx]++;
      }
    }
    return List.generate(6, (i) {
      final bucketStart = monthStart.add(Duration(days: i * 5));
      return DateBucketPoint(
        label: i == 5 ? 'Today' : _formatShortDay(bucketStart),
        count: counts[i],
        start: bucketStart,
      );
    });
  }

  // AnalyticsPeriod.allTime: span cleanly from earliest timestamp up to today
  if (timestamps.isEmpty) {
    return buildDateBuckets(timestamps, AnalyticsPeriod.thisWeek, now: current);
  }

  DateTime minDay = todayStart;
  for (final ts in timestamps) {
    final local = ts.toLocal();
    final day = DateTime(local.year, local.month, local.day);
    if (day.isBefore(minDay)) minDay = day;
  }

  final totalDays = todayStart.difference(minDay).inDays + 1;
  if (totalDays <= 7) {
    // Include everything earlier as well if span <= 7 days, ending at Today
    return buildDateBuckets(timestamps, AnalyticsPeriod.thisWeek, now: current);
  }

  const bucketCount = 6;
  final spanDays = totalDays / bucketCount;
  final counts = List<int>.filled(bucketCount, 0);
  final useMonthLabels = totalDays > 150;

  for (final ts in timestamps) {
    final local = ts.toLocal();
    final dayDiff = DateTime(local.year, local.month, local.day)
        .difference(minDay)
        .inDays;
    final idx = (dayDiff / spanDays).floor().clamp(0, bucketCount - 1);
    counts[idx]++;
  }

  return List.generate(bucketCount, (i) {
    final offset = (i * spanDays).round();
    final start = minDay.add(Duration(days: offset));
    final label = i == bucketCount - 1
        ? 'Today'
        : (useMonthLabels ? _formatMonthYear(start) : _formatShortDay(start));
    return DateBucketPoint(label: label, count: counts[i], start: start);
  });
}

/// Aggregates most-scanned products sorted descending by scan count.
List<MostScannedProduct> computeMostScannedProducts(
  List<Map<String, dynamic>> scans,
  Map<String, Product> productsById, {
  int limit = 5,
}) {
  final counts = <String, int>{};
  for (final row in scans) {
    final pid = row['product_id']?.toString();
    if (pid == null || pid.isEmpty) continue;
    counts[pid] = (counts[pid] ?? 0) + 1;
  }

  final entries = counts.entries
      .where((e) => productsById.containsKey(e.key))
      .map((e) {
        final p = productsById[e.key]!;
        return MostScannedProduct(
          id: e.key,
          name: p.name,
          scanCount: e.value,
          ecoScore: p.ecoScore,
        );
      })
      .toList()
    ..sort((a, b) {
      final byScans = b.scanCount.compareTo(a.scanCount);
      return byScans != 0 ? byScans : b.ecoScore.compareTo(a.ecoScore);
    });

  return entries.take(limit).toList();
}

final analyticsSnapshotProvider = FutureProvider.autoDispose<AnalyticsSnapshot>((ref) async {
  final supabase = Supabase.instance.client;

  final results = await Future.wait<dynamic>([
    supabase.from('profiles').select('id, role, created_at'),
    supabase.from('products').select(),
    supabase.from('stores').select().count(CountOption.exact),
    supabase.from('scans').select('id, product_id, user_id, scanned_at').then<List<dynamic>>(
      (v) => v as List<dynamic>,
      onError: (_) => <dynamic>[],
    ),
  ]);

  final profileRows = (results[0] as List<dynamic>).cast<Map<String, dynamic>>();
  final productRows = (results[1] as List<dynamic>).cast<Map<String, dynamic>>();
  final storeCount = (results[2] as PostgrestResponse).count;
  final scanRows = (results[3] as List<dynamic>).cast<Map<String, dynamic>>();

  // Parse user join dates (all non-admin accounts preferred; total matches dashboard count)
  final userJoinDates = <DateTime>[];
  for (final row in profileRows) {
    final dt = DateTime.tryParse(row['created_at'] as String? ?? '');
    if (dt != null) userJoinDates.add(dt);
  }

  // Parse products & category breakdown
  final products = productRows.map(Product.fromMap).toList();
  final productsById = <String, Product>{
    for (final p in products)
      if (p.id != null) p.id!: p,
  };

  final counts = <String, int>{};
  for (final p in products) {
    final category = p.category?.trim();
    final key = (category == null || category.isEmpty) ? 'Uncategorized' : category;
    counts[key] = (counts[key] ?? 0) + 1;
  }
  final totalProducts = products.length;
  final breakdown = counts.entries
      .map((e) => CategoryShare(
            category: e.key,
            count: e.value,
            percent: totalProducts == 0 ? 0 : (e.value / totalProducts) * 100,
          ))
      .toList()
    ..sort((a, b) => b.count.compareTo(a.count));

  final topRated = List<Product>.from(products)
    ..sort((a, b) => b.ecoScore.compareTo(a.ecoScore));

  // Parse scan dates, successful scans (linked to an existing catalog product), unique scanners
  final scanDates = <DateTime>[];
  final uniqueScanners = <String>{};
  var successfulScans = 0;

  for (final row in scanRows) {
    final dt = DateTime.tryParse(row['scanned_at'] as String? ?? '');
    if (dt != null) scanDates.add(dt);

    final uid = row['user_id']?.toString();
    if (uid != null && uid.isNotEmpty) uniqueScanners.add(uid);

    final pid = row['product_id']?.toString();
    if (pid != null && productsById.containsKey(pid)) {
      successfulScans++;
    }
  }

  final mostScanned = computeMostScannedProducts(scanRows, productsById);

  return AnalyticsSnapshot(
    userCount: profileRows.length,
    productCount: products.length,
    storeCount: storeCount,
    totalScanCount: scanRows.length,
    successfulScanCount: successfulScans > 0 ? successfulScans : scanRows.length,
    uniqueScannerCount: uniqueScanners.length,
    userJoinDates: userJoinDates,
    scanDates: scanDates,
    categoryBreakdown: breakdown,
    topRatedProducts: topRated.take(3).toList(),
    mostScannedProducts: mostScanned,
  );
});
