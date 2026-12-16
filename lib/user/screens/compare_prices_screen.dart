import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../providers/compare_prices_providers.dart';
import '../providers/scan_providers.dart';
import 'product_detail_screen.dart';
import 'user_store_detail_screen.dart';

class ComparePricesScreen extends StatefulWidget {
  final ProductDetail originalProduct;
  final CompareResult? initialResult;

  const ComparePricesScreen({
    super.key,
    required this.originalProduct,
    this.initialResult,
  });

  @override
  State<ComparePricesScreen> createState() => ComparePricesScreenState();
}

class ComparePricesScreenState extends State<ComparePricesScreen> {
  static const Color pureWhite = Colors.white;
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);
  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color lightGreenBg = Color(0xFFE7F4EC);
  static const Color borderGray = Color(0xFFE0E0E0);
  static const Color sectionFill = Color(0xFFF7F8F6);

  bool isLoading = true;
  CompareResult? result;
  ComparisonSort sort = ComparisonSort.byEcoScore;
  ComparisonFilter filter = const ComparisonFilter();
  bool showFiltersPanel = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialResult != null) {
      result = widget.initialResult;
      isLoading = false;
    } else {
      load();
    }
  }

  Future<void> load() async {
    final comparison = await fetchPriceComparison(widget.originalProduct);
    if (!mounted) return;
    setState(() {
      result = comparison;
      isLoading = false;
    });
  }

  Future<void> openStoreAction(StoreOffer offer) async {
    final store = offer.product.store;

    if (store.latitude != null && store.longitude != null) {
      final url = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination='
        '${store.latitude},${store.longitude}',
      );
      await launchUrl(url, mode: LaunchMode.externalApplication);
      return;
    }

    final rawWebsite = store.website?.trim() ?? '';
    if (rawWebsite.isNotEmpty) {
      final normalized = rawWebsite.startsWith('http://') || rawWebsite.startsWith('https://')
          ? rawWebsite
          : 'https://$rawWebsite';
      final websiteUrl = Uri.tryParse(normalized);
      if (websiteUrl != null) {
        await launchUrl(websiteUrl, mode: LaunchMode.externalApplication);
        return;
      }
    }

    if (store.id.trim().isNotEmpty && mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => UserStoreDetailScreen(storeId: store.id.trim())),
      );
    }
  }

  void openProductOffer(StoreOffer offer, int totalStores) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProductDetailScreen(
          product: offer.product,
          initialStoreCount: totalStores,
        ),
      ),
    );
  }

  List<StoreOffer> get filteredAndSortedOffers {
    return filterAndSortOffers(
      result?.offers ?? const [],
      sort: sort,
      filter: filter,
    );
  }

  Color _ecoColor(int score) {
    if (score >= 80) return primaryGreen;
    if (score >= 50) return const Color(0xFFD68A12);
    return const Color(0xFFC9442B);
  }

  String _sortDescription(ComparisonSort s) {
    switch (s) {
      case ComparisonSort.byEcoScore:
        return 'Highest Eco Score first';
      case ComparisonSort.byPrice:
        return 'Lowest price first';
      case ComparisonSort.byDistance:
        return 'Nearest store first';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: pureWhite,
      appBar: AppBar(
        backgroundColor: pureWhite,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: textDark),
        title: const Text(
          'Compare Stores',
          style: TextStyle(color: textDark, fontWeight: FontWeight.bold, fontSize: 18),
        ),
      ),
      body: SafeArea(
        child: isLoading
            ? const Center(child: CircularProgressIndicator(color: primaryGreen))
            : buildBody(),
      ),
    );
  }

  Widget buildBody() {
    final comparison = result;
    if (comparison == null || !comparison.hasAlternatives) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.storefront_outlined, color: textGray.withValues(alpha: 0.6), size: 42),
              const SizedBox(height: 14),
              const Text(
                'This product is not available at any other store.',
                textAlign: TextAlign.center,
                style: TextStyle(color: textGray, fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      );
    }

    final offers = filteredAndSortedOffers;
    final bestPrice = comparison.bestPriceOffer;
    final bestEco = comparison.bestEcoOffer;
    final nearest = comparison.nearestOffer;
    final savingsAmount = comparison.savingsAmount;
    final savingsPercent = comparison.savingsPercent;
    final otherCount = comparison.otherStoreCountFor(widget.originalProduct.storeId);

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
      children: [
        _buildProductHeader(comparison, otherCount),
        const SizedBox(height: 16),
        _buildHighlightsStrip(bestEco: bestEco, bestPrice: bestPrice, nearest: nearest),
        const SizedBox(height: 16),
        _buildSortBar(),
        const SizedBox(height: 12),
        _buildQuickFilterRow(comparison),
        if (showFiltersPanel) ...[
          const SizedBox(height: 10),
          _buildExpandedFilterPanel(comparison),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                'Showing ${offers.length} of ${comparison.offers.length} stores',
                style: const TextStyle(color: textDark, fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
            Text(
              _sortDescription(sort),
              style: const TextStyle(color: textGray, fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (offers.isEmpty)
          _buildEmptyFilteredState()
        else
          for (final offer in offers)
            buildOfferCard(
              offer,
              totalStores: comparison.offers.length,
              isBestEco: offer.product.storeId == bestEco?.product.storeId,
              isBestPrice: offer.product.storeId == bestPrice?.product.storeId,
              isNearest: nearest != null && offer.product.storeId == nearest.product.storeId,
            ),
        if (bestPrice != null && savingsAmount != null && savingsPercent != null) ...[
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: lightGreenBg,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                const Icon(Icons.emoji_events_rounded, color: primaryGreen, size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Best deal at ${bestPrice.product.store.name}: save Rs. ${savingsAmount.toStringAsFixed(0)} (${savingsPercent.toStringAsFixed(0)}%)',
                    style: const TextStyle(color: textDark, fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildProductHeader(CompareResult comparison, int otherCount) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: sectionFill,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderGray),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              widget.originalProduct.imageUrl,
              width: 58,
              height: 58,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stack) => Container(
                width: 58,
                height: 58,
                color: pureWhite,
                child: const Icon(Icons.inventory_2_outlined, color: textGray),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.originalProduct.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: textDark, fontWeight: FontWeight.bold, fontSize: 15.5),
                ),
                if (widget.originalProduct.brand != null && widget.originalProduct.brand!.trim().isNotEmpty)
                  Text(
                    widget.originalProduct.brand!.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: textGray, fontSize: 12),
                  ),
                const SizedBox(height: 5),
                Text(
                  'Available at ${otherCount > 0 ? "$otherCount other ${otherCount == 1 ? "store" : "stores"}" : "${comparison.offers.length} stores"} (${comparison.offers.length} total)',
                  style: const TextStyle(color: primaryGreen, fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHighlightsStrip({
    required StoreOffer? bestEco,
    required StoreOffer? bestPrice,
    required StoreOffer? nearest,
  }) {
    return Row(
      children: [
        if (bestEco != null)
          Expanded(
            child: _buildHighlightTile(
              title: 'Best Eco',
              value: '${bestEco.product.ecoScore}/100',
              subtitle: bestEco.product.store.name,
              icon: Icons.eco_rounded,
              active: sort == ComparisonSort.byEcoScore,
              onTap: () => setState(() => sort = ComparisonSort.byEcoScore),
            ),
          ),
        if (bestEco != null && bestPrice != null) const SizedBox(width: 8),
        if (bestPrice != null)
          Expanded(
            child: _buildHighlightTile(
              title: 'Best Price',
              value: 'Rs. ${bestPrice.product.price.toStringAsFixed(0)}',
              subtitle: bestPrice.product.store.name,
              icon: Icons.sell_outlined,
              active: sort == ComparisonSort.byPrice,
              onTap: () => setState(() => sort = ComparisonSort.byPrice),
            ),
          ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildHighlightTile(
            title: 'Nearest',
            value: nearest != null ? '${nearest.distanceKm!.toStringAsFixed(1)} km' : 'N/A',
            subtitle: nearest?.product.store.name ?? 'No GPS / Online',
            icon: Icons.near_me_outlined,
            active: sort == ComparisonSort.byDistance,
            onTap: () => setState(() => sort = ComparisonSort.byDistance),
          ),
        ),
      ],
    );
  }

  Widget _buildHighlightTile({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: active ? lightGreenBg : pureWhite,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: active ? primaryGreen : borderGray),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 13, color: primaryGreen),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: textGray, fontSize: 10.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: textDark, fontSize: 13.5, fontWeight: FontWeight.w800),
            ),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: textGray, fontSize: 10.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSortBar() {
    return Container(
      decoration: BoxDecoration(color: sectionFill, borderRadius: BorderRadius.circular(24)),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          Expanded(child: buildSortTab('Eco Score', ComparisonSort.byEcoScore)),
          Expanded(child: buildSortTab('Price', ComparisonSort.byPrice)),
          Expanded(child: buildSortTab('Distance', ComparisonSort.byDistance)),
        ],
      ),
    );
  }

  Widget _buildQuickFilterRow(CompareResult comparison) {
    final activeCount = filter.activeCount;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          ChoiceChip(
            avatar: Icon(
              Icons.tune_rounded,
              size: 16,
              color: showFiltersPanel || activeCount > 0 ? Colors.white : textDark,
            ),
            label: Text(activeCount > 0 ? 'Filters ($activeCount)' : 'Filters'),
            selected: showFiltersPanel || activeCount > 0,
            showCheckmark: false,
            selectedColor: primaryGreen,
            backgroundColor: sectionFill,
            labelStyle: TextStyle(
              color: showFiltersPanel || activeCount > 0 ? Colors.white : textDark,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
            onSelected: (_) => setState(() => showFiltersPanel = !showFiltersPanel),
          ),
          const SizedBox(width: 8),
          _buildQuickChip(
            label: 'Eco 80+',
            selected: filter.minEcoScore == 80,
            onTap: () => setState(() {
              filter = filter.copyWith(minEcoScore: filter.minEcoScore == 80 ? 0 : 80);
            }),
          ),
          const SizedBox(width: 8),
          _buildQuickChip(
            label: 'Eco 60+',
            selected: filter.minEcoScore == 60,
            onTap: () => setState(() {
              filter = filter.copyWith(minEcoScore: filter.minEcoScore == 60 ? 0 : 60);
            }),
          ),
          if (comparison.hasAnyDistances) ...[
            const SizedBox(width: 8),
            _buildQuickChip(
              label: 'Within 5 km',
              selected: filter.maxDistanceKm == 5,
              onTap: () => setState(() {
                filter = filter.maxDistanceKm == 5
                    ? filter.copyWith(clearMaxDistanceKm: true)
                    : filter.copyWith(maxDistanceKm: 5);
              }),
            ),
            const SizedBox(width: 8),
            _buildQuickChip(
              label: 'Within 15 km',
              selected: filter.maxDistanceKm == 15,
              onTap: () => setState(() {
                filter = filter.maxDistanceKm == 15
                    ? filter.copyWith(clearMaxDistanceKm: true)
                    : filter.copyWith(maxDistanceKm: 15);
              }),
            ),
          ],
          const SizedBox(width: 8),
          _buildQuickChip(
            label: 'Physical',
            selected: filter.storeType == 'physical',
            onTap: () => setState(() {
              filter = filter.copyWith(
                storeType: filter.storeType == 'physical' ? 'all' : 'physical',
              );
            }),
          ),
          const SizedBox(width: 8),
          _buildQuickChip(
            label: 'Online',
            selected: filter.storeType == 'online',
            onTap: () => setState(() {
              filter = filter.copyWith(
                storeType: filter.storeType == 'online' ? 'all' : 'online',
              );
            }),
          ),
          if (filter.isActive) ...[
            const SizedBox(width: 4),
            TextButton(
              onPressed: () => setState(() => filter = const ComparisonFilter()),
              child: const Text(
                'Reset',
                style: TextStyle(color: primaryGreen, fontWeight: FontWeight.w700, fontSize: 12),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQuickChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      selectedColor: primaryGreen,
      backgroundColor: pureWhite,
      side: BorderSide(color: selected ? primaryGreen : borderGray),
      labelStyle: TextStyle(
        color: selected ? Colors.white : textDark,
        fontWeight: FontWeight.w600,
        fontSize: 12,
      ),
      onSelected: (_) => onTap(),
    );
  }

  Widget _buildExpandedFilterPanel(CompareResult comparison) {
    final minP = comparison.minPrice;
    final maxP = comparison.maxPrice;
    final hasPriceRange = maxP > minP;
    final effectiveSliderPrice = (filter.maxPrice ?? maxP).clamp(minP, maxP);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: sectionFill,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderGray),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Filter by Your Preferences',
                  style: TextStyle(color: textDark, fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
              ),
              if (filter.isActive)
                TextButton(
                  onPressed: () => setState(() => filter = const ComparisonFilter()),
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Clear all', style: TextStyle(color: primaryGreen, fontSize: 12, fontWeight: FontWeight.w700)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          const Text('Minimum Eco Score', style: TextStyle(color: textGray, fontSize: 11.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final score in const [0, 50, 65, 80])
                _buildQuickChip(
                  label: score == 0 ? 'Any' : '$score+',
                  selected: filter.minEcoScore == score,
                  onTap: () => setState(() => filter = filter.copyWith(minEcoScore: score)),
                ),
            ],
          ),
          if (hasPriceRange) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 2,
                children: [
                  const Text(
                    'Max Price Budget',
                    style: TextStyle(color: textGray, fontSize: 11.5, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    filter.maxPrice == null
                        ? 'Any (up to Rs. ${maxP.toStringAsFixed(0)})'
                        : 'Up to Rs. ${effectiveSliderPrice.toStringAsFixed(0)}',
                    style: const TextStyle(color: primaryGreen, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            Slider(
              value: effectiveSliderPrice,
              min: minP,
              max: maxP,
              activeColor: primaryGreen,
              inactiveColor: borderGray,
              onChanged: (value) {
                setState(() {
                  if (value >= maxP - 0.5) {
                    filter = filter.copyWith(clearMaxPrice: true);
                  } else {
                    filter = filter.copyWith(maxPrice: value);
                  }
                });
              },
            ),
          ],
          const SizedBox(height: 6),
          const Text('Maximum Distance', style: TextStyle(color: textGray, fontSize: 11.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          if (!comparison.hasAnyDistances)
            const Text(
              'Distance unavailable for these stores (enable location services or stores may be online).',
              style: TextStyle(color: textGray, fontSize: 11.5),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _buildQuickChip(
                  label: 'Any',
                  selected: filter.maxDistanceKm == null,
                  onTap: () => setState(() => filter = filter.copyWith(clearMaxDistanceKm: true)),
                ),
                for (final km in const [5.0, 10.0, 25.0])
                  _buildQuickChip(
                    label: '<= ${km.toInt()} km',
                    selected: filter.maxDistanceKm == km,
                    onTap: () => setState(() => filter = filter.copyWith(maxDistanceKm: km)),
                  ),
              ],
            ),
          const SizedBox(height: 12),
          const Text('Store Type', style: TextStyle(color: textGray, fontSize: 11.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final entry in const [('all', 'All'), ('physical', 'Physical'), ('online', 'Online')])
                _buildQuickChip(
                  label: entry.$2,
                  selected: filter.storeType == entry.$1,
                  onTap: () => setState(() => filter = filter.copyWith(storeType: entry.$1)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyFilteredState() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: sectionFill,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderGray),
      ),
      child: Column(
        children: [
          const Icon(Icons.filter_alt_off_rounded, color: textGray, size: 34),
          const SizedBox(height: 10),
          const Text(
            'No stores match your selected filters.',
            textAlign: TextAlign.center,
            style: TextStyle(color: textDark, fontWeight: FontWeight.w700, fontSize: 14),
          ),
          const SizedBox(height: 4),
          const Text(
            'Try widening your Eco Score, budget, or distance filter.',
            textAlign: TextAlign.center,
            style: TextStyle(color: textGray, fontSize: 12.5),
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: () => setState(() => filter = const ComparisonFilter()),
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryGreen,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Reset Filters', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Widget buildSortTab(String label, ComparisonSort value) {
    final selected = sort == value;
    return GestureDetector(
      key: ValueKey('compare_sort_${value.name}'),
      onTap: () => setState(() => sort = value),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: selected ? primaryGreen : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: selected ? Colors.white : textGray,
            fontWeight: FontWeight.w700,
            fontSize: 12.5,
          ),
        ),
      ),
    );
  }

  Widget buildOfferCard(
    StoreOffer offer, {
    required int totalStores,
    required bool isBestEco,
    required bool isBestPrice,
    required bool isNearest,
  }) {
    final store = offer.product.store;
    final isOnline = store.storeType.trim().toLowerCase() == 'online';
    final isCurrent = offer.product.id == widget.originalProduct.id;
    final hasCoords = store.latitude != null && store.longitude != null;
    final hasWebsite = (store.website?.trim().isNotEmpty ?? false);
    final ecoColor = _ecoColor(offer.product.ecoScore);
    final isTopForActiveSort = (sort == ComparisonSort.byEcoScore && isBestEco) ||
        (sort == ComparisonSort.byPrice && isBestPrice) ||
        (sort == ComparisonSort.byDistance && isNearest);

    final actionLabel = hasCoords
        ? 'Get Directions'
        : hasWebsite
            ? 'Visit Website'
            : 'View Store';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: pureWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isTopForActiveSort ? primaryGreen : borderGray,
          width: isTopForActiveSort ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isBestEco || isBestPrice || isNearest || isCurrent) ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (isBestEco) _badge('Best Eco', primaryGreen, lightGreenBg),
                if (isBestPrice) _badge('Best Price', const Color(0xFF0E6F5C), const Color(0xFFE3F5F1)),
                if (isNearest) _badge('Nearest', const Color(0xFF1D5D9B), const Color(0xFFE7F0FA)),
                if (isCurrent) _badge('Selected Store', textGray, sectionFill),
              ],
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: sectionFill, borderRadius: BorderRadius.circular(12)),
                child: Icon(
                  isOnline ? Icons.language_rounded : Icons.storefront_rounded,
                  color: primaryGreen,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      store.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: textDark, fontWeight: FontWeight.bold, fontSize: 14.5),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isOnline
                          ? 'Online Store${hasWebsite ? " · ${store.website!.trim()}" : ""}'
                          : (store.address?.trim().isNotEmpty ?? false)
                              ? store.address!.trim()
                              : 'Physical Store',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: textGray, fontSize: 11.8),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: sectionFill,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _metricCell(
                    label: 'Eco Score',
                    value: '${offer.product.ecoScore}/100',
                    valueColor: ecoColor,
                  ),
                ),
                Container(width: 1, height: 26, color: borderGray),
                Expanded(
                  child: _metricCell(
                    label: 'Price',
                    value: 'Rs. ${offer.product.price.toStringAsFixed(0)}',
                    valueColor: textDark,
                  ),
                ),
                Container(width: 1, height: 26, color: borderGray),
                Expanded(
                  child: _metricCell(
                    label: 'Distance',
                    value: offer.distanceKm != null
                        ? '${offer.distanceKm!.toStringAsFixed(1)} km'
                        : isOnline
                            ? 'Online'
                            : 'N/A',
                    valueColor: textDark,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Material: ${offer.product.material} · Packaging: ${offer.product.packaging}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: textGray, fontSize: 11.5),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: borderGray),
                      foregroundColor: textDark,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () => openProductOffer(offer, totalStores),
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('View Product', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryGreen,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () => openStoreAction(offer),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(actionLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _badge(String text, Color fg, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(text, style: TextStyle(color: fg, fontSize: 10.5, fontWeight: FontWeight.w700)),
    );
  }

  Widget _metricCell({
    required String label,
    required String value,
    required Color valueColor,
  }) {
    return Column(
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: textGray, fontSize: 10.5, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: valueColor, fontSize: 13, fontWeight: FontWeight.w800),
        ),
      ],
    );
  }
}
