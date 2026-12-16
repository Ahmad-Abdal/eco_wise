import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/categories.dart';
import '../providers/home_providers.dart';
import '../providers/notifications_providers.dart';
import '../providers/scan_providers.dart';
import 'notifications_screen.dart';
import 'product_detail_screen.dart';

class UserHomeScreen extends ConsumerStatefulWidget {
  const UserHomeScreen({super.key});

  @override
  ConsumerState<UserHomeScreen> createState() => _UserHomeScreenState();
}

class _UserHomeScreenState extends ConsumerState<UserHomeScreen> {
  static const Color pureWhite = Colors.white;
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);
  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color lightGreenBg = Color(0xFFE7F4EC);
  static const Color borderGray = Color(0xFFE0E0E0);
  static const Color sectionFill = Color(0xFFF7F8F6);

  static const List<String> chipCategories = ['All', ...productCategories];

  String selectedCategory = 'All';

  void _selectCategory(String category) {
    setState(() {
      if (category != 'All' && selectedCategory == category) {
        selectedCategory = 'All';
      } else {
        selectedCategory = category;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ecoScoreAsync = ref.watch(userEcoScoreProvider);
    final isFiltered = selectedCategory != 'All';
    final productsAsync = isFiltered
        ? ref.watch(homeCategoryProductsProvider(selectedCategory))
        : ref.watch(recommendedProductsProvider);
    final displayName = ref.watch(userDisplayNameProvider);

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [primaryGreen, Color(0xFF2FA362)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Material(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => Scaffold.of(context).openDrawer(),
                      child: const SizedBox(
                        width: 44,
                        height: 44,
                        child: Icon(Icons.menu_rounded, color: Colors.white, size: 24),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Icon(Icons.eco_rounded, color: Colors.white, size: 22),
                  const SizedBox(width: 6),
                  const Text('EcoWise', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 20)),
                  const Spacer(),
                  Consumer(builder: (context, ref, _) {
                    final unreadAsync = ref.watch(unreadCountProvider);
                    final unreadCount = unreadAsync.asData?.value ?? 0;
                    return GestureDetector(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const NotificationsScreen()),
                      ),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                            child: const Icon(Icons.notifications_none_rounded, color: Colors.white, size: 22),
                          ),
                          if (unreadCount > 0)
                            Positioned(
                              top: -2,
                              right: -2,
                              child: Container(
                                width: 16,
                                height: 16,
                                decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.redAccent),
                                alignment: Alignment.center,
                                child: Text(
                                  unreadCount > 9 ? '9+' : '$unreadCount',
                                  style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
              const SizedBox(height: 24),
              Text(
                displayName != null ? 'Hello, $displayName!' : 'Hello!',
                style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold, height: 1.1),
              ),
              const SizedBox(height: 4),
              Text(
                "Every choice adds up — let's keep it green.",
                style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 20),
              ecoScoreAsync.when(
                loading: () => const SizedBox(height: 64),
                error: (e, s) => const SizedBox.shrink(),
                data: (score) => Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 16, offset: const Offset(0, 6)),
                    ],
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 52,
                        height: 52,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            CircularProgressIndicator(
                              value: score != null ? score / 100 : 0,
                              strokeWidth: 5,
                              backgroundColor: lightGreenBg,
                              valueColor: const AlwaysStoppedAnimation(primaryGreen),
                            ),
                            const Icon(Icons.eco_rounded, color: primaryGreen, size: 20),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              score != null ? 'Your Eco-Score' : 'Eco-Score',
                              style: const TextStyle(color: textGray, fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              score != null ? '$score/100' : 'Not calculated yet',
                              style: const TextStyle(color: textDark, fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 42,
                child: ListView.separated(
                  key: const ValueKey('home_category_chips_list'),
                  scrollDirection: Axis.horizontal,
                  itemCount: chipCategories.length,
                  separatorBuilder: (context, index) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final cat = chipCategories[index];
                    final isSelected = selectedCategory == cat;
                    return ChoiceChip(
                      label: Text(
                        cat,
                        style: TextStyle(
                          color: isSelected ? Colors.white : textGray,
                          fontSize: 13,
                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                        ),
                      ),
                      selected: isSelected,
                      showCheckmark: false,
                      selectedColor: primaryGreen,
                      backgroundColor: sectionFill,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                          color: isSelected ? primaryGreen : borderGray.withValues(alpha: 0.7),
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      onSelected: (_) => _selectCategory(cat),
                    );
                  },
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  const Icon(Icons.auto_awesome_rounded, color: primaryGreen, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isFiltered ? 'Best in $selectedCategory' : 'Top Recommendations for You',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: textDark, fontWeight: FontWeight.bold, fontSize: 18.5),
                    ),
                  ),
                  if (isFiltered)
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: primaryGreen,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => _selectCategory('All'),
                      child: const Text('Clear', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              productsAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: CircularProgressIndicator(color: primaryGreen)),
                ),
                error: (e, s) => const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Could not load recommendations.', style: TextStyle(color: textDark)),
                ),
                data: (products) {
                  if (products.isEmpty) {
                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20),
                      decoration: BoxDecoration(
                        color: sectionFill,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        children: [
                          Text(
                            isFiltered
                                ? 'No products found in $selectedCategory.'
                                : 'No products yet.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: textGray.withValues(alpha: 0.85), fontSize: 14.5),
                          ),
                          if (isFiltered) ...[
                            const SizedBox(height: 12),
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: primaryGreen,
                                side: const BorderSide(color: primaryGreen),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: () => _selectCategory('All'),
                              child: const Text('Show All Recommendations', style: TextStyle(fontWeight: FontWeight.w700)),
                            ),
                          ],
                        ],
                      ),
                    );
                  }
                  return Column(
                    children: products.map((p) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: pureWhite,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: borderGray),
                        ),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Image.network(
                                p.imageUrl,
                                width: 62,
                                height: 62,
                                fit: BoxFit.cover,
                                errorBuilder: (c, e, s) => Container(
                                  width: 62,
                                  height: 62,
                                  color: sectionFill,
                                  child: const Icon(Icons.inventory_2_outlined, color: textGray, size: 24),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: textDark, fontWeight: FontWeight.w700, fontSize: 15)),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        'Rs.${p.price.toStringAsFixed(2)}',
                                        style: const TextStyle(color: textGray, fontWeight: FontWeight.w700, fontSize: 13),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(color: lightGreenBg, borderRadius: BorderRadius.circular(10)),
                                        child: Text(
                                          '${p.ecoScore}/100 Eco',
                                          style: const TextStyle(color: primaryGreen, fontSize: 10, fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            TextButton(
                              onPressed: () async {
                                final detail = await fetchProductById(p.id);
                                if (!context.mounted) return;
                                if (detail == null) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Could not load this product.')),
                                  );
                                  return;
                                }
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (context) => ProductDetailScreen(product: detail)),
                                );
                              },
                              style: TextButton.styleFrom(
                                backgroundColor: primaryGreen,
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              child: const Text('View', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
