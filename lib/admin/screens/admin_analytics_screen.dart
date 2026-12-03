import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/analytics_providers.dart';

class AdminAnalyticsScreen extends ConsumerStatefulWidget {
  const AdminAnalyticsScreen({super.key});

  @override
  ConsumerState<AdminAnalyticsScreen> createState() => AdminAnalyticsScreenState();
}

class AdminAnalyticsScreenState extends ConsumerState<AdminAnalyticsScreen> {
  static const Color pureWhite = Colors.white;
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);
  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color darkGreen = Color(0xFF0F5C30);
  static const Color accentGreen = Color(0xFF2FA362);
  static const Color lightGreenBg = Color(0xFFE7F4EC);
  static const Color borderGray = Color(0xFFE0E0E0);
  static const Color sectionFill = Color(0xFFF7F8F6);

  static const categoryBarColors = [primaryGreen, darkGreen, Color(0xFF3E9B5E), Color(0xFF7FBF9A)];

  AnalyticsPeriod selectedPeriod = AnalyticsPeriod.allTime;

  @override
  Widget build(BuildContext context) {
    final analyticsAsync = ref.watch(analyticsSnapshotProvider);

    return Scaffold(
      backgroundColor: pureWhite,
      body: RefreshIndicator(
        color: primaryGreen,
        onRefresh: () async => ref.invalidate(analyticsSnapshotProvider),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Analytics', style: TextStyle(color: textDark, fontSize: 24, fontWeight: FontWeight.bold)),
                      SizedBox(height: 2),
                      Text(
                        'Live user signups, scan events & catalog insights',
                        style: TextStyle(color: textGray, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                buildPeriodDropdown(),
              ],
            ),
            const SizedBox(height: 20),

            analyticsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(child: CircularProgressIndicator(color: primaryGreen)),
              ),
              error: (e, _) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Text('Could not load analytics.\n$e', textAlign: TextAlign.center, style: const TextStyle(color: textDark)),
              ),
              data: (snapshot) {
                final userBuckets = buildDateBuckets(snapshot.userJoinDates, selectedPeriod);
                final scanBuckets = buildDateBuckets(snapshot.scanDates, selectedPeriod);
                final usersInPeriod = countEventsInPeriod(snapshot.userJoinDates, selectedPeriod);
                final scansInPeriod = countEventsInPeriod(snapshot.scanDates, selectedPeriod);

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Top KPI row ──
                    Row(
                      children: [
                        Expanded(
                          child: buildStatCard(
                            label: 'Users',
                            value: '${snapshot.userCount}',
                            subLabel: selectedPeriod == AnalyticsPeriod.allTime
                                ? '${snapshot.storeCount} stores'
                                : '+$usersInPeriod ${selectedPeriod.label.toLowerCase()}',
                            icon: Icons.people_alt_rounded,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: buildStatCard(
                            label: 'Scans',
                            value: '${snapshot.totalScanCount}',
                            subLabel: selectedPeriod == AnalyticsPeriod.allTime
                                ? '${snapshot.uniqueScannerCount} scanners'
                                : '$scansInPeriod ${selectedPeriod.label.toLowerCase()}',
                            icon: Icons.qr_code_scanner_rounded,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: buildStatCard(
                            label: 'Products',
                            value: '${snapshot.productCount}',
                            subLabel: '${snapshot.categoryBreakdown.length} categories',
                            icon: Icons.inventory_2_outlined,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 26),

                    // ── Graph 1: New Users by Joining Date ──
                    sectionTitle('User Joining Growth'),
                    const SizedBox(height: 4),
                    Text(
                      'New accounts created over time (${selectedPeriod.label})',
                      style: const TextStyle(color: textGray, fontSize: 12),
                    ),
                    const SizedBox(height: 10),
                    buildUserJoinGraphCard(
                      buckets: userBuckets,
                      periodTotal: usersInPeriod,
                    ),
                    const SizedBox(height: 26),

                    // ── Graph 2: Scan Activity & Daily Chart ──
                    sectionTitle('Scan Activity'),
                    const SizedBox(height: 4),
                    Text(
                      'Product barcode/QR scans tracked (${selectedPeriod.label})',
                      style: const TextStyle(color: textGray, fontSize: 12),
                    ),
                    const SizedBox(height: 10),
                    buildScanActivityCard(
                      snapshot: snapshot,
                      buckets: scanBuckets,
                      periodScans: scansInPeriod,
                    ),
                    const SizedBox(height: 26),

                    // ── Most Scanned Products (real) ──
                    if (snapshot.mostScannedProducts.isNotEmpty) ...[
                      sectionTitle('Most Scanned Products'),
                      const SizedBox(height: 10),
                      buildMostScannedProducts(snapshot.mostScannedProducts),
                      const SizedBox(height: 26),
                    ],

                    // ── Most Popular Categories (real) ──
                    sectionTitle('Most Popular Categories'),
                    const SizedBox(height: 10),
                    buildCategoryBreakdown(snapshot.categoryBreakdown),
                    const SizedBox(height: 26),

                    // ── Top Products by Eco Score (real) ──
                    sectionTitle('Top Eco-Score Products'),
                    const SizedBox(height: 10),
                    buildTopProducts(snapshot.topRatedProducts),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget buildPeriodDropdown() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: sectionFill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderGray),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<AnalyticsPeriod>(
          value: selectedPeriod,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: primaryGreen, size: 18),
          style: const TextStyle(color: textDark, fontSize: 13, fontWeight: FontWeight.w600),
          dropdownColor: pureWhite,
          items: AnalyticsPeriod.values
              .map((p) => DropdownMenuItem(value: p, child: Text(p.label)))
              .toList(),
          onChanged: (value) {
            if (value != null) setState(() => selectedPeriod = value);
          },
        ),
      ),
    );
  }

  Widget sectionTitle(String title) {
    return Text(title, style: const TextStyle(color: textDark, fontSize: 16.5, fontWeight: FontWeight.bold));
  }

  Widget buildStatCard({
    required String label,
    required String value,
    required String subLabel,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: BoxDecoration(
        color: pureWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderGray),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(color: lightGreenBg, borderRadius: BorderRadius.circular(9)),
            child: Icon(icon, color: primaryGreen, size: 16),
          ),
          const SizedBox(height: 10),
          Text(value, style: const TextStyle(color: textDark, fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(color: textDark, fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(
            subLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: primaryGreen, fontSize: 10.5, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget buildUserJoinGraphCard({
    required List<DateBucketPoint> buckets,
    required int periodTotal,
  }) {
    final peakBucket = buckets.isEmpty
        ? null
        : buckets.reduce((a, b) => a.count >= b.count ? a : b);
    final maxCount = buckets.fold<int>(0, (m, b) => math.max(m, b.count));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: pureWhite,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderGray),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _badgePill(
                icon: Icons.person_add_alt_1_rounded,
                text: '+$periodTotal joined',
                bg: lightGreenBg,
                fg: primaryGreen,
              ),
              if (peakBucket != null && peakBucket.count > 0)
                _badgePill(
                  icon: Icons.trending_up_rounded,
                  text: 'Peak: ${peakBucket.count} (${peakBucket.label})',
                  bg: sectionFill,
                  fg: textDark,
                ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 155,
            width: double.infinity,
            child: maxCount == 0
                ? Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(color: sectionFill, borderRadius: BorderRadius.circular(12)),
                      child: Text(
                        '0 new signups in ${selectedPeriod.label}',
                        style: const TextStyle(color: textGray, fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                  )
                : CustomPaint(
                    painter: _LineChartPainter(
                      buckets: buckets,
                      lineColor: primaryGreen,
                      fillTopColor: accentGreen,
                      gridColor: borderGray,
                    ),
                  ),
          ),
          const SizedBox(height: 8),
          Row(
            children: buckets
                .map(
                  (b) => Expanded(
                    child: Column(
                      children: [
                        Text(
                          '${b.count}',
                          style: TextStyle(
                            color: b.count > 0 ? primaryGreen : textGray.withValues(alpha: 0.6),
                            fontSize: 11,
                            fontWeight: b.count > 0 ? FontWeight.bold : FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          b.label,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: textGray, fontSize: 10.5),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget buildScanActivityCard({
    required AnalyticsSnapshot snapshot,
    required List<DateBucketPoint> buckets,
    required int periodScans,
  }) {
    final maxCount = buckets.fold<int>(0, (m, b) => math.max(m, b.count));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: pureWhite,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderGray),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            decoration: BoxDecoration(
              color: sectionFill,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                _metricMiniCell('Total Scans', '${snapshot.totalScanCount}'),
                Container(width: 1, height: 28, color: borderGray),
                _metricMiniCell('In ${selectedPeriod.label}', '$periodScans'),
                Container(width: 1, height: 28, color: borderGray),
                _metricMiniCell('Matched', '${snapshot.successfulScanCount}'),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (maxCount == 0)
            SizedBox(
              height: 110,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(color: sectionFill, borderRadius: BorderRadius.circular(12)),
                  child: Text(
                    '0 scans recorded in ${selectedPeriod.label}',
                    style: const TextStyle(color: textGray, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            )
          else
            SizedBox(
              height: 140,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: buckets.map((b) {
                  final factor = maxCount == 0 ? 0.0 : b.count / maxCount;
                  final barHeight = b.count == 0 ? 4.0 : math.max(12.0, 96.0 * factor);
                  return Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (b.count > 0)
                          Text(
                            '${b.count}',
                            style: const TextStyle(
                              color: primaryGreen,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        const SizedBox(height: 4),
                        Container(
                          width: 22,
                          height: barHeight,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            gradient: LinearGradient(
                              colors: b.count > 0
                                  ? const [accentGreen, primaryGreen]
                                  : [borderGray.withValues(alpha: 0.6), borderGray.withValues(alpha: 0.6)],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          b.label,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: textGray, fontSize: 10.5),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }

  Widget _badgePill({
    required IconData icon,
    required String text,
    required Color bg,
    required Color fg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 5),
          Text(text, style: TextStyle(color: fg, fontSize: 11.5, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _metricMiniCell(String label, String value) {
    return Expanded(
      child: Column(
        children: [
          Text(value, style: const TextStyle(color: textDark, fontSize: 17, fontWeight: FontWeight.bold)),
          const SizedBox(height: 2),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: textGray, fontSize: 11, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget buildMostScannedProducts(List<MostScannedProduct> scannedProducts) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: pureWhite,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderGray),
      ),
      child: Column(
        children: scannedProducts.asMap().entries.map((entry) {
          final index = entry.key;
          final item = entry.value;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(color: lightGreenBg, borderRadius: BorderRadius.circular(8)),
                  alignment: Alignment.center,
                  child: Text('${index + 1}', style: const TextStyle(color: primaryGreen, fontWeight: FontWeight.bold, fontSize: 13)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: textDark, fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(color: lightGreenBg, borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    '${item.scanCount} scan${item.scanCount == 1 ? '' : 's'}',
                    style: const TextStyle(color: primaryGreen, fontWeight: FontWeight.bold, fontSize: 11.5),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget buildCategoryBreakdown(List<CategoryShare> breakdown) {
    if (breakdown.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: sectionFill, borderRadius: BorderRadius.circular(18)),
        child: const Text('No products yet.', style: TextStyle(color: textGray)),
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: pureWhite,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderGray),
      ),
      child: Column(
        children: breakdown.take(6).toList().asMap().entries.map((entry) {
          final index = entry.key;
          final share = entry.value;
          final color = categoryBarColors[index % categoryBarColors.length];
          return Padding(
            padding: EdgeInsets.only(bottom: index == breakdown.length - 1 ? 0 : 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(share.category, style: const TextStyle(color: textDark, fontSize: 13, fontWeight: FontWeight.w600)),
                    Text('${share.percent.toStringAsFixed(0)}%', style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: share.percent / 100,
                    minHeight: 8,
                    backgroundColor: sectionFill,
                    valueColor: AlwaysStoppedAnimation(color),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget buildTopProducts(List topProducts) {
    if (topProducts.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: sectionFill, borderRadius: BorderRadius.circular(18)),
        child: const Text('No products yet.', style: TextStyle(color: textGray)),
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: pureWhite,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderGray),
      ),
      child: Column(
        children: topProducts.asMap().entries.map((entry) {
          final index = entry.key;
          final product = entry.value;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(color: lightGreenBg, borderRadius: BorderRadius.circular(8)),
                  alignment: Alignment.center,
                  child: Text('${index + 1}', style: const TextStyle(color: primaryGreen, fontWeight: FontWeight.bold, fontSize: 13)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(product.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: textDark, fontWeight: FontWeight.w600, fontSize: 14)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: lightGreenBg, borderRadius: BorderRadius.circular(10)),
                  child: Text('Eco ${product.ecoScore}', style: const TextStyle(color: primaryGreen, fontWeight: FontWeight.bold, fontSize: 12)),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _LineChartPainter extends CustomPainter {
  final List<DateBucketPoint> buckets;
  final Color lineColor;
  final Color fillTopColor;
  final Color gridColor;

  const _LineChartPainter({
    required this.buckets,
    required this.lineColor,
    required this.fillTopColor,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (buckets.isEmpty) return;

    final maxCount = buckets.fold<int>(1, (m, b) => math.max(m, b.count));
    const topPad = 14.0;
    const bottomPad = 10.0;
    final usableHeight = size.height - topPad - bottomPad;

    // Horizontal reference grid lines (top, middle, bottom)
    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.7)
      ..strokeWidth = 1;
    for (final frac in [0.0, 0.5, 1.0]) {
      final y = topPad + usableHeight * frac;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final n = buckets.length;
    final stepX = n == 1 ? 0.0 : size.width / (n - 1);
    final offsets = <Offset>[];

    for (var i = 0; i < n; i++) {
      final x = n == 1 ? size.width / 2 : (i * stepX);
      final ratio = buckets[i].count / maxCount;
      final y = topPad + usableHeight * (1 - ratio);
      offsets.add(Offset(x, y));
    }

    final path = Path();
    for (var i = 0; i < offsets.length; i++) {
      if (i == 0) {
        path.moveTo(offsets[i].dx, offsets[i].dy);
      } else {
        final prev = offsets[i - 1];
        final curr = offsets[i];
        final midX = (prev.dx + curr.dx) / 2;
        path.cubicTo(midX, prev.dy, midX, curr.dy, curr.dx, curr.dy);
      }
    }

    final baselineY = topPad + usableHeight;
    final fillPath = Path.from(path)
      ..lineTo(offsets.last.dx, baselineY)
      ..lineTo(offsets.first.dx, baselineY)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          fillTopColor.withValues(alpha: 0.28),
          fillTopColor.withValues(alpha: 0.02),
        ],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Rect.fromLTWH(0, topPad, size.width, usableHeight));
    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, strokePaint);

    final dotFill = Paint()..color = Colors.white;
    final dotBorder = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;

    for (final pt in offsets) {
      canvas.drawCircle(pt, 4.5, dotFill);
      canvas.drawCircle(pt, 4.5, dotBorder);
    }
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter oldDelegate) =>
      oldDelegate.buckets != buckets;
}
