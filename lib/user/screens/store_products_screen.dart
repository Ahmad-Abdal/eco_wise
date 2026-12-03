import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../admin/models/product.dart';
import '../../admin/providers/store_list_providers.dart';
import '../providers/scan_providers.dart';
import 'product_detail_screen.dart';

enum StoreProductSort { topEcoScore, priceLowToHigh, priceHighToLow }

enum StoreEcoFilter { all, ecoChoice, moderate, lowImpact }

enum StorePriceFilter { all, under1000, mid1000to2500, above2500 }

/// Filters and sorts a store's product list; default order puts highest Eco-Score first.
List<Product> filterAndSortStoreProducts(
  List<Product> products, {
  String query = '',
  StoreProductSort sort = StoreProductSort.topEcoScore,
  StoreEcoFilter ecoFilter = StoreEcoFilter.all,
  StorePriceFilter priceFilter = StorePriceFilter.all,
}) {
  final q = query.trim().toLowerCase();

  final filtered = products.where((p) {
    if (q.isNotEmpty) {
      final matchesText = p.name.toLowerCase().contains(q) ||
          (p.brand ?? '').toLowerCase().contains(q) ||
          (p.category ?? '').toLowerCase().contains(q) ||
          (p.productType ?? '').toLowerCase().contains(q) ||
          p.material.toLowerCase().contains(q);
      if (!matchesText) return false;
    }

    switch (ecoFilter) {
      case StoreEcoFilter.ecoChoice:
        if (p.ecoScore < 80) return false;
        break;
      case StoreEcoFilter.moderate:
        if (p.ecoScore < 50 || p.ecoScore >= 80) return false;
        break;
      case StoreEcoFilter.lowImpact:
        if (p.ecoScore >= 50) return false;
        break;
      case StoreEcoFilter.all:
        break;
    }

    switch (priceFilter) {
      case StorePriceFilter.under1000:
        if (p.price >= 1000) return false;
        break;
      case StorePriceFilter.mid1000to2500:
        if (p.price < 1000 || p.price > 2500) return false;
        break;
      case StorePriceFilter.above2500:
        if (p.price <= 2500) return false;
        break;
      case StorePriceFilter.all:
        break;
    }

    return true;
  }).toList();

  filtered.sort((a, b) {
    switch (sort) {
      case StoreProductSort.topEcoScore:
        final byEco = b.ecoScore.compareTo(a.ecoScore);
        return byEco != 0 ? byEco : a.price.compareTo(b.price);
      case StoreProductSort.priceLowToHigh:
        final byPrice = a.price.compareTo(b.price);
        return byPrice != 0 ? byPrice : b.ecoScore.compareTo(a.ecoScore);
      case StoreProductSort.priceHighToLow:
        final byPrice = b.price.compareTo(a.price);
        return byPrice != 0 ? byPrice : b.ecoScore.compareTo(a.ecoScore);
    }
  });

  return filtered;
}

class StoreProductsScreen extends ConsumerStatefulWidget {
  final String storeId;
  final String storeName;

  const StoreProductsScreen({
    super.key,
    required this.storeId,
    required this.storeName,
  });

  @override
  ConsumerState<StoreProductsScreen> createState() => StoreProductsScreenState();
}

class StoreProductsScreenState extends ConsumerState<StoreProductsScreen> {
  static const Color pureWhite = Colors.white;
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);
  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color lightGreenBg = Color(0xFFE7F4EC);
  static const Color borderGray = Color(0xFFE0E0E0);
  static const Color sectionFill = Color(0xFFF7F8F6);

  final searchController = TextEditingController();
  StoreProductSort sort = StoreProductSort.topEcoScore;
  StoreEcoFilter ecoFilter = StoreEcoFilter.all;
  StorePriceFilter priceFilter = StorePriceFilter.all;
  bool isOpening = false;

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  Color _ecoColor(int score) {
    if (score >= 80) return primaryGreen;
    if (score >= 50) return const Color(0xFFD68A12);
    return const Color(0xFFC9442B);
  }

  String _ecoLabel(int score) {
    if (score >= 80) return 'Eco Choice';
    if (score >= 50) return 'Moderate';
    return 'Low Eco';
  }

  Future<void> _openProduct(Product product) async {
    final id = product.id;
    if (id == null || isOpening) return;
    setState(() => isOpening = true);
    final detail = await fetchProductById(id);
    if (!mounted) return;
    setState(() => isOpening = false);

    if (detail == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open product details.')),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => ProductDetailScreen(product: detail)),
    );
  }

  bool get _hasActiveFilters =>
      searchController.text.trim().isNotEmpty ||
      sort != StoreProductSort.topEcoScore ||
      ecoFilter != StoreEcoFilter.all ||
      priceFilter != StorePriceFilter.all;

  void _resetFilters() {
    searchController.clear();
    setState(() {
      sort = StoreProductSort.topEcoScore;
      ecoFilter = StoreEcoFilter.all;
      priceFilter = StorePriceFilter.all;
    });
  }

  Widget _buildFilterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    IconData? icon,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? primaryGreen : pureWhite,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? primaryGreen : borderGray),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: selected ? pureWhite : primaryGreen),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                color: selected ? pureWhite : textDark,
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductCard(Product product, {bool isTopPick = false}) {
    final color = _ecoColor(product.ecoScore);
    final bgTint = color.withValues(alpha: 0.11);

    return GestureDetector(
      onTap: () => _openProduct(product),
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: pureWhite,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isTopPick ? primaryGreen.withValues(alpha: 0.45) : borderGray,
            width: isTopPick ? 1.4 : 1,
          ),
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
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.network(
                    product.imageUrl,
                    width: 84,
                    height: 84,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      width: 84,
                      height: 84,
                      color: sectionFill,
                      child: const Icon(Icons.inventory_2_outlined, color: textGray, size: 28),
                    ),
                  ),
                ),
                if (isTopPick)
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: primaryGreen,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'TOP ECO',
                        style: TextStyle(color: pureWhite, fontSize: 9, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          product.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: textDark,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: bgTint,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.eco_rounded, color: color, size: 12),
                            const SizedBox(width: 3),
                            Text(
                              '${product.ecoScore}',
                              style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if ((product.brand ?? '').trim().isNotEmpty || (product.category ?? '').trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      [
                        if ((product.brand ?? '').trim().isNotEmpty) product.brand!.trim(),
                        if ((product.category ?? '').trim().isNotEmpty) product.category!.trim(),
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: textGray, fontSize: 11.5, fontWeight: FontWeight.w500),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    children: [
                      if (product.material.trim().isNotEmpty)
                        _miniTag(product.material.trim(), lightGreenBg, primaryGreen),
                      _miniTag(
                        product.reusable.toLowerCase() == 'yes' ? 'Reusable' : 'Single-use',
                        sectionFill,
                        textDark,
                      ),
                      _miniTag(_ecoLabel(product.ecoScore), bgTint, color),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Rs. ${product.price.toStringAsFixed(0)}',
                        style: const TextStyle(
                          color: textDark,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Details',
                            style: TextStyle(color: primaryGreen, fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                          Icon(Icons.chevron_right_rounded, color: primaryGreen, size: 16),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniTag(String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(color: fg, fontSize: 10.5, fontWeight: FontWeight.w600),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(storeProductsProvider(widget.storeId));

    return Scaffold(
      backgroundColor: pureWhite,
      appBar: AppBar(
        backgroundColor: pureWhite,
        elevation: 0,
        iconTheme: const IconThemeData(color: textDark),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.storeName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: textDark, fontWeight: FontWeight.bold, fontSize: 17),
            ),
            const Text(
              'All Store Products',
              style: TextStyle(color: textGray, fontSize: 11.5, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: productsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator(color: primaryGreen)),
          error: (_, _) => const Center(
            child: Text('Could not load store products.', style: TextStyle(color: textDark)),
          ),
          data: (allProducts) {
            final filtered = filterAndSortStoreProducts(
              allProducts,
              query: searchController.text,
              sort: sort,
              ecoFilter: ecoFilter,
              priceFilter: priceFilter,
            );

            return Column(
              children: [
                // Search & Top Filters
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: searchController,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(color: textDark, fontSize: 14),
                        decoration: InputDecoration(
                          hintText: 'Search products in ${widget.storeName}...',
                          hintStyle: const TextStyle(color: textGray, fontSize: 13),
                          prefixIcon: const Icon(Icons.search_rounded, color: primaryGreen, size: 20),
                          suffixIcon: searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.close_rounded, color: textGray, size: 18),
                                  onPressed: () {
                                    searchController.clear();
                                    setState(() {});
                                  },
                                )
                              : null,
                          filled: true,
                          fillColor: sectionFill,
                          contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(color: borderGray),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(color: borderGray),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(color: primaryGreen, width: 1.4),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Sort row (Top Eco Score first by default)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _buildFilterChip(
                              label: 'Top Eco Score',
                              icon: Icons.eco_rounded,
                              selected: sort == StoreProductSort.topEcoScore,
                              onTap: () => setState(() => sort = StoreProductSort.topEcoScore),
                            ),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                              label: 'Price: Low to High',
                              icon: Icons.arrow_upward_rounded,
                              selected: sort == StoreProductSort.priceLowToHigh,
                              onTap: () => setState(() => sort = StoreProductSort.priceLowToHigh),
                            ),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                              label: 'Price: High to Low',
                              icon: Icons.arrow_downward_rounded,
                              selected: sort == StoreProductSort.priceHighToLow,
                              onTap: () => setState(() => sort = StoreProductSort.priceHighToLow),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      // Filter by Eco Score + Price tiers
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _buildFilterChip(
                              label: 'All Eco',
                              selected: ecoFilter == StoreEcoFilter.all,
                              onTap: () => setState(() => ecoFilter = StoreEcoFilter.all),
                            ),
                            const SizedBox(width: 6),
                            _buildFilterChip(
                              label: 'Eco 80+',
                              selected: ecoFilter == StoreEcoFilter.ecoChoice,
                              onTap: () => setState(() => ecoFilter = StoreEcoFilter.ecoChoice),
                            ),
                            const SizedBox(width: 6),
                            _buildFilterChip(
                              label: '50-79',
                              selected: ecoFilter == StoreEcoFilter.moderate,
                              onTap: () => setState(() => ecoFilter = StoreEcoFilter.moderate),
                            ),
                            const SizedBox(width: 6),
                            _buildFilterChip(
                              label: '<50',
                              selected: ecoFilter == StoreEcoFilter.lowImpact,
                              onTap: () => setState(() => ecoFilter = StoreEcoFilter.lowImpact),
                            ),
                            const SizedBox(width: 10),
                            Container(width: 1, height: 22, color: borderGray),
                            const SizedBox(width: 10),
                            _buildFilterChip(
                              label: 'All Prices',
                              selected: priceFilter == StorePriceFilter.all,
                              onTap: () => setState(() => priceFilter = StorePriceFilter.all),
                            ),
                            const SizedBox(width: 6),
                            _buildFilterChip(
                              label: '< Rs. 1,000',
                              selected: priceFilter == StorePriceFilter.under1000,
                              onTap: () => setState(() => priceFilter = StorePriceFilter.under1000),
                            ),
                            const SizedBox(width: 6),
                            _buildFilterChip(
                              label: 'Rs. 1k-2.5k',
                              selected: priceFilter == StorePriceFilter.mid1000to2500,
                              onTap: () => setState(() => priceFilter = StorePriceFilter.mid1000to2500),
                            ),
                            const SizedBox(width: 6),
                            _buildFilterChip(
                              label: 'Rs. 2.5k+',
                              selected: priceFilter == StorePriceFilter.above2500,
                              onTap: () => setState(() => priceFilter = StorePriceFilter.above2500),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Showing ${filtered.length} of ${allProducts.length} products',
                            style: const TextStyle(color: textGray, fontSize: 12.5, fontWeight: FontWeight.w500),
                          ),
                          if (_hasActiveFilters)
                            GestureDetector(
                              onTap: _resetFilters,
                              child: const Text(
                                'Reset filters',
                                style: TextStyle(color: primaryGreen, fontSize: 12.5, fontWeight: FontWeight.w700),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),

                const Divider(height: 1, color: borderGray),

                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.inventory_2_outlined, size: 46, color: textGray),
                                const SizedBox(height: 12),
                                const Text(
                                  'No matching products found',
                                  style: TextStyle(color: textDark, fontWeight: FontWeight.bold, fontSize: 16),
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'Try adjusting the Eco Score or Price filters.',
                                  style: TextStyle(color: textGray, fontSize: 13),
                                ),
                                if (_hasActiveFilters) ...[
                                  const SizedBox(height: 14),
                                  TextButton(
                                    onPressed: _resetFilters,
                                    child: const Text('Clear all filters', style: TextStyle(color: primaryGreen, fontWeight: FontWeight.bold)),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                          itemCount: filtered.length,
                          itemBuilder: (context, index) => _buildProductCard(
                            filtered[index],
                            isTopPick: index == 0 && sort == StoreProductSort.topEcoScore,
                          ),
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
