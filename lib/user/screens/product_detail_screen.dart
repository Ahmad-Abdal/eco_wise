import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/utils/eco_score.dart';
import '../providers/scan_providers.dart';
import '../providers/wishlist_providers.dart';
import '../providers/compare_prices_providers.dart';
import 'compare_prices_screen.dart';
import 'user_store_detail_screen.dart';

class SustainabilityMetric {
  final String title;
  final String value;
  final String detail;
  final int score;
  final IconData icon;

  const SustainabilityMetric({
    required this.title,
    required this.value,
    required this.detail,
    required this.score,
    required this.icon,
  });
}

class ProductDetailScreen extends ConsumerStatefulWidget {
  final ProductDetail product;
  final int? initialStoreCount;

  const ProductDetailScreen({
    super.key,
    required this.product,
    this.initialStoreCount,
  });

  @override
  ConsumerState<ProductDetailScreen> createState() => ProductDetailScreenState();
}

class ProductDetailScreenState extends ConsumerState<ProductDetailScreen> {
  static const Color pureWhite = Colors.white;
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);
  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color lightGreenBg = Color(0xFFE7F4EC);
  static const Color borderGray = Color(0xFFE0E0E0);
  static const Color sectionFill = Color(0xFFF7F8F6);

  int? storeCount;
  bool isTogglingWishlist = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialStoreCount != null) {
      storeCount = widget.initialStoreCount;
    } else {
      loadStoreCount();
    }
  }

  @override
  void didUpdateWidget(covariant ProductDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialStoreCount != oldWidget.initialStoreCount ||
        widget.product.id != oldWidget.product.id) {
      if (widget.initialStoreCount != null) {
        storeCount = widget.initialStoreCount;
      } else {
        storeCount = null;
        loadStoreCount();
      }
    }
  }

  Future<void> loadStoreCount() async {
    final comparison = await fetchPriceComparison(
      widget.product,
      includeDistances: false,
    );
    if (!mounted) return;
    setState(() => storeCount = comparison.offers.length);
  }

  Widget _buildStoreAvailabilityCard(ProductDetail product) {
    final isChecking = storeCount == null;
    final totalStores = storeCount ?? 1;
    final otherStores = totalStores > 1 ? totalStores - 1 : 0;
    final hasOtherStores = !isChecking && otherStores > 0;

    return GestureDetector(
      onTap: hasOtherStores ? openComparePrices : null,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: hasOtherStores ? lightGreenBg.withValues(alpha: 0.45) : sectionFill,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: hasOtherStores ? primaryGreen.withValues(alpha: 0.45) : borderGray,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: hasOtherStores ? lightGreenBg : pureWhite,
                borderRadius: BorderRadius.circular(12),
                border: hasOtherStores ? null : Border.all(color: borderGray),
              ),
              child: isChecking
                  ? const Padding(
                      padding: EdgeInsets.all(11),
                      child: CircularProgressIndicator(strokeWidth: 2, color: primaryGreen),
                    )
                  : Icon(
                      hasOtherStores ? Icons.storefront_rounded : Icons.store_outlined,
                      color: hasOtherStores ? primaryGreen : textGray,
                      size: 20,
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isChecking
                        ? 'Checking other stores...'
                        : hasOtherStores
                            ? 'Available at $otherStores other ${otherStores == 1 ? 'store' : 'stores'}'
                            : 'This product is not available at any other store',
                    style: const TextStyle(
                      color: textDark,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    isChecking
                        ? 'Checking if other stores offer this product'
                        : hasOtherStores
                            ? 'Compare Eco Score, distance & price across $totalStores stores'
                            : product.store.name.trim().isNotEmpty
                                ? 'Only available at ${product.store.name.trim()} right now'
                                : 'No other store currently lists this product',
                    style: const TextStyle(color: textGray, fontSize: 11.8, height: 1.3),
                  ),
                ],
              ),
            ),
            if (hasOtherStores) ...[
              const SizedBox(width: 10),
              ElevatedButton(
                onPressed: openComparePrices,
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryGreen,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text(
                  'Compare',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> toggleWishlist() async {
    setState(() => isTogglingWishlist = true);
    await ref.read(wishlistNotifierProvider.notifier).toggle(widget.product.id);
    if (!mounted) return;
    setState(() => isTogglingWishlist = false);
  }

  void openComparePrices() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => ComparePricesScreen(originalProduct: widget.product)),
    );
  }

  void openStoreDetail() {
    final id = widget.product.store.id.trim();
    if (id.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => UserStoreDetailScreen(storeId: id)),
    );
  }

  Color ecoScoreColor(int score) {
    if (score >= 80) return primaryGreen;
    if (score >= 50) return const Color(0xFFD68A12);
    return const Color(0xFFC9442B);
  }

  String _ecoTierLabel(int score) {
    if (score >= 80) return 'Eco Choice';
    if (score >= 65) return 'Good';
    if (score >= 50) return 'Moderate';
    return 'Low Eco Impact';
  }

  String _ecoVerdict(int score) {
    if (score >= 80) {
      return 'Strong sustainability across material, reuse, and minimal packaging.';
    }
    if (score >= 50) {
      return 'Balanced sustainability profile with some room for greener swaps.';
    }
    return 'Higher environmental footprint — check Compare or Scan for greener alternatives.';
  }

  String _materialDetail(String material) {
    switch (material.trim().toLowerCase()) {
      case 'bamboo / wood':
        return 'Fast-renewing plant-based natural resource';
      case 'organic natural material':
        return 'Biodegradable natural fibers or clay';
      case 'recycled material':
        return 'Made from recovered post-consumer content';
      case 'glass':
        return 'Inert, endlessly recyclable non-plastic material';
      case 'stainless steel':
        return 'Long-lasting, corrosion-resistant metal';
      case 'recycled plastic':
        return 'Reclaimed plastic reducing virgin polymer waste';
      case 'mixed materials':
        return 'Blended components with mixed end-of-life';
      case 'conventional plastic':
        return 'Virgin petroleum-derived plastic';
      default:
        return material.trim().isEmpty || material.toLowerCase() == 'unknown'
            ? 'Material composition not specified'
            : 'Primary product material';
    }
  }

  String _reusableDetail(String reusable) {
    switch (reusable.trim().toLowerCase()) {
      case 'yes':
        return 'Built for repeated long-term use';
      case 'no':
        return 'Single-use or disposable lifecycle';
      default:
        return 'Reusability not specified';
    }
  }

  String _recyclableDetail(String recyclable) {
    switch (recyclable.trim().toLowerCase()) {
      case 'yes':
        return 'Accepted in standard recycling streams';
      case 'depends':
        return 'Depends on local sorting & facility rules';
      case 'no':
        return 'Not recyclable after disposal';
      default:
        return 'Recyclability not specified';
    }
  }

  String _packagingDetail(String packaging) {
    switch (packaging.trim().toLowerCase()) {
      case 'low':
        return 'Minimal, plastic-free, or compostable wrap';
      case 'medium':
        return 'Moderate protective packaging';
      case 'high':
        return 'Heavy or multi-layer plastic packaging';
      default:
        return 'Packaging footprint not specified';
    }
  }

  String _certificationDetail(String certification) {
    switch (certification.trim().toLowerCase()) {
      case 'certified organic/sustainable':
        return 'Verified organic or eco-standard certified';
      case 'not certified':
        return 'No third-party eco certification listed';
      case 'explicitly conventional/non-organic':
        return 'Standard conventional non-organic production';
      default:
        return 'Certification status not specified';
    }
  }

  /// Builds all 5 sustainability metrics unconditionally (no hidden attributes).
  List<SustainabilityMetric> buildSustainabilityMetrics() {
    final p = widget.product;
    final matVal = p.material.trim().isEmpty ? 'Unknown' : p.material.trim();
    final reuVal = p.reusable.trim().isEmpty ? 'Unknown' : p.reusable.trim();
    final recVal = p.recyclable.trim().isEmpty ? 'Unknown' : p.recyclable.trim();
    final pkgVal = p.packaging.trim().isEmpty ? 'Unknown' : p.packaging.trim();
    final certVal = p.certification.trim().isEmpty ? 'Unknown' : p.certification.trim();

    return [
      SustainabilityMetric(
        title: 'Material',
        value: matVal,
        detail: _materialDetail(matVal),
        score: EcoScoreCalculator.materialScores[matVal] ?? 50,
        icon: Icons.eco_outlined,
      ),
      SustainabilityMetric(
        title: 'Reusable',
        value: reuVal,
        detail: _reusableDetail(reuVal),
        score: EcoScoreCalculator.reusableScores[reuVal] ?? 50,
        icon: Icons.autorenew_rounded,
      ),
      SustainabilityMetric(
        title: 'Recyclable',
        value: recVal,
        detail: _recyclableDetail(recVal),
        score: EcoScoreCalculator.recyclableScores[recVal] ?? 50,
        icon: Icons.recycling_outlined,
      ),
      SustainabilityMetric(
        title: 'Packaging',
        value: pkgVal,
        detail: _packagingDetail(pkgVal),
        score: EcoScoreCalculator.packagingScores[pkgVal] ?? 50,
        icon: Icons.inventory_2_outlined,
      ),
      SustainabilityMetric(
        title: 'Certification',
        value: certVal,
        detail: _certificationDetail(certVal),
        score: EcoScoreCalculator.certificationScores[certVal] ?? 50,
        icon: Icons.verified_outlined,
      ),
    ];
  }

  Widget _buildMetaChip(String label, {required Color fill, required Color fg, IconData? icon}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: fg.withValues(alpha: 0.16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSustainabilityPassport(List<SustainabilityMetric> metrics) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Sustainability Details',
                style: TextStyle(color: textDark, fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: lightGreenBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${metrics.length}/5 Factors',
                style: const TextStyle(
                  color: primaryGreen,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: pureWhite,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: borderGray),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            children: [
              for (var i = 0; i < metrics.length; i++) ...[
                _buildMetricRow(metrics[i]),
                if (i < metrics.length - 1)
                  Divider(
                    height: 1,
                    thickness: 1,
                    indent: 68,
                    endIndent: 16,
                    color: borderGray.withValues(alpha: 0.7),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMetricRow(SustainabilityMetric metric) {
    final color = ecoScoreColor(metric.score);
    final bgTint = color.withValues(alpha: 0.11);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: bgTint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(metric.icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      metric.title.toUpperCase(),
                      style: TextStyle(
                        color: textGray.withValues(alpha: 0.9),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: bgTint,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${metric.score}/100',
                        style: TextStyle(
                          color: color,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                // Full untruncated value wraps cleanly across lines if long
                Text(
                  metric.value,
                  softWrap: true,
                  style: const TextStyle(
                    color: textDark,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  metric.detail,
                  softWrap: true,
                  style: const TextStyle(
                    color: textGray,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final isWishlistedAsync = ref.watch(isWishlistedProvider(product.id));
    final isWishlisted = isWishlistedAsync.asData?.value ?? false;
    final metrics = buildSustainabilityMetrics();
    final scoreColor = ecoScoreColor(product.ecoScore);
    final hasBrand = product.brand != null && product.brand!.trim().isNotEmpty;
    final hasCategory = product.category != null && product.category!.trim().isNotEmpty;
    final hasType = product.productType != null && product.productType!.trim().isNotEmpty;
    final hasStoreName = product.store.name.trim().isNotEmpty && product.store.name != 'Unknown store';

    return Scaffold(
      backgroundColor: pureWhite,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  // Hero image
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
                        child: Image.network(
                          product.imageUrl,
                          width: double.infinity,
                          height: 270,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stack) => Container(
                            height: 270,
                            color: sectionFill,
                            child: const Icon(Icons.inventory_2_outlined, color: textGray, size: 48),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: Container(
                          height: 90,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Colors.black.withValues(alpha: 0.28), Colors.transparent],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 16,
                        left: 16,
                        child: GestureDetector(
                          onTap: () => Navigator.pop(context),
                          child: Container(
                            width: 42,
                            height: 42,
                            decoration: const BoxDecoration(shape: BoxShape.circle, color: pureWhite),
                            child: const Icon(Icons.arrow_back_rounded, color: textDark, size: 20),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 16,
                        right: 16,
                        child: GestureDetector(
                          onTap: isTogglingWishlist ? null : toggleWishlist,
                          child: Container(
                            width: 42,
                            height: 42,
                            decoration: const BoxDecoration(shape: BoxShape.circle, color: pureWhite),
                            child: isTogglingWishlist
                                ? const Padding(
                                    padding: EdgeInsets.all(11),
                                    child: CircularProgressIndicator(strokeWidth: 2, color: primaryGreen),
                                  )
                                : Icon(
                                    isWishlisted ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                    color: isWishlisted ? primaryGreen : textGray,
                                    size: 20,
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Product Title
                        Text(
                          product.name,
                          style: const TextStyle(color: textDark, fontSize: 23, fontWeight: FontWeight.bold),
                        ),
                        if (hasBrand || hasCategory || hasType) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (hasBrand)
                                _buildMetaChip(
                                  product.brand!.trim(),
                                  fill: lightGreenBg,
                                  fg: primaryGreen,
                                  icon: Icons.label_outline_rounded,
                                ),
                              if (hasCategory)
                                _buildMetaChip(
                                  product.category!.trim(),
                                  fill: sectionFill,
                                  fg: textDark,
                                  icon: Icons.category_outlined,
                                ),
                              if (hasType)
                                _buildMetaChip(
                                  product.productType!.trim(),
                                  fill: sectionFill,
                                  fg: textGray,
                                  icon: Icons.style_outlined,
                                ),
                            ],
                          ),
                        ],

                        const SizedBox(height: 18),

                        // Price + Store badge
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  const Text('Rs. ', style: TextStyle(color: textGray, fontSize: 16, fontWeight: FontWeight.w600)),
                                  Text(
                                    product.price.toStringAsFixed(0),
                                    style: const TextStyle(color: textDark, fontSize: 30, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ),
                            if (hasStoreName)
                              Flexible(
                                child: InkWell(
                                  onTap: openStoreDetail,
                                  borderRadius: BorderRadius.circular(12),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: sectionFill,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: borderGray),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.storefront_rounded, size: 14, color: primaryGreen),
                                        const SizedBox(width: 5),
                                        Flexible(
                                          child: Text(
                                            product.store.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(color: textDark, fontSize: 12, fontWeight: FontWeight.w600),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),

                        const SizedBox(height: 18),

                        // Eco Score Scorecard Card
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: scoreColor.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: scoreColor.withValues(alpha: 0.25)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    child: Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.eco_rounded, color: scoreColor, size: 19),
                                            const SizedBox(width: 6),
                                            const Text(
                                              'Eco Score',
                                              style: TextStyle(color: textDark, fontWeight: FontWeight.w700, fontSize: 13.5),
                                            ),
                                          ],
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: scoreColor.withValues(alpha: 0.14),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            _ecoTierLabel(product.ecoScore),
                                            style: TextStyle(color: scoreColor, fontSize: 11, fontWeight: FontWeight.w700),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${product.ecoScore}/100',
                                    style: TextStyle(color: scoreColor, fontWeight: FontWeight.w900, fontSize: 17),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: LinearProgressIndicator(
                                  value: product.ecoScore / 100,
                                  minHeight: 8,
                                  backgroundColor: scoreColor.withValues(alpha: 0.16),
                                  valueColor: AlwaysStoppedAnimation(scoreColor),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                _ecoVerdict(product.ecoScore),
                                style: const TextStyle(color: textGray, fontSize: 12.2, height: 1.35, fontWeight: FontWeight.w500),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 24),

                        // Complete 5/5 Sustainability Breakdown Passport
                        _buildSustainabilityPassport(metrics),

                        if (product.description != null && product.description!.trim().isNotEmpty) ...[
                          const SizedBox(height: 24),
                          const Text('About Product', style: TextStyle(color: textDark, fontWeight: FontWeight.bold, fontSize: 16)),
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: sectionFill,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: borderGray),
                            ),
                            child: Text(
                              product.description!.trim(),
                              style: const TextStyle(color: textDark, fontSize: 13.5, height: 1.55),
                            ),
                          ),
                        ],

                        const SizedBox(height: 22),
                        const Text(
                          'Store Availability & Comparison',
                          style: TextStyle(color: textDark, fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        const SizedBox(height: 10),
                        _buildStoreAvailabilityCard(product),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Persistent bottom action bar
            Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
              decoration: BoxDecoration(
                color: pureWhite,
                border: const Border(top: BorderSide(color: borderGray)),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 12, offset: const Offset(0, -4))],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 54,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: isWishlisted ? lightGreenBg : pureWhite,
                          side: const BorderSide(color: primaryGreen, width: 1.4),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        onPressed: isTogglingWishlist ? null : toggleWishlist,
                        icon: Icon(
                          isWishlisted ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          color: primaryGreen,
                          size: 18,
                        ),
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            isWishlisted ? 'Saved' : 'Add to Wishlist',
                            maxLines: 1,
                            style: const TextStyle(color: primaryGreen, fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if ((storeCount ?? 0) > 1 || product.store.id.trim().isNotEmpty) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 54,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryGreen,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          onPressed: (storeCount ?? 0) > 1 ? openComparePrices : openStoreDetail,
                          icon: Icon(
                            (storeCount ?? 0) > 1 ? Icons.compare_arrows_rounded : Icons.storefront_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              (storeCount ?? 0) > 1 ? 'Compare Stores' : 'View Store',
                              maxLines: 1,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
