import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../shared/widgets/store_reviews_section.dart';
import '../providers/scan_providers.dart';
import '../providers/store_detail_providers.dart';
import '../widgets/store_rating_dialog.dart';
import '../../admin/models/product.dart';
import '../../admin/providers/store_list_providers.dart';
import '../../core/providers/review_feedback_providers.dart';
import 'product_detail_screen.dart';
import 'store_products_screen.dart';
import 'web_view_screen.dart';

class UserStoreDetailScreen extends ConsumerStatefulWidget {
  final String storeId;

  const UserStoreDetailScreen({Key? key, required this.storeId}) : super(key: key);

  @override
  ConsumerState<UserStoreDetailScreen> createState() => UserStoreDetailScreenState();
}

class UserStoreDetailScreenState extends ConsumerState<UserStoreDetailScreen> {
  static const Color pureWhite = Colors.white;
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);
  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color lightGreenBg = Color(0xFFE7F4EC);
  static const Color borderGray = Color(0xFFE0E0E0);
  static const Color sectionFill = Color(0xFFF7F8F6);
  static const Color star = Color(0xFFF2B705);

  bool isLeaving = false;

  Future<void> openDirections(double lat, double lng) async {
    final uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> openWebsite(String website, String storeName) async {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => WebViewScreen(url: website, title: storeName)),
    );
  }

  Future<void> handleLeave(String storeName) async {
    if (isLeaving) return;
    isLeaving = true;

    final alreadyRated = await ref.read(hasUserRatedStoreProvider(widget.storeId).future);
    if (!mounted) return;

    if (!alreadyRated) {
      final rated = await showStoreRatingDialog(context, storeId: widget.storeId, storeName: storeName);
      if (rated) {
        ref.invalidate(storeByIdProvider(widget.storeId));
        ref.invalidate(hasUserRatedStoreProvider(widget.storeId));
        ref.invalidate(recentReviewsProvider(widget.storeId));
        ref.invalidate(storeReviewsWithFeedbackProvider(widget.storeId));
      }
    }

    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final storeAsync = ref.watch(storeByIdProvider(widget.storeId));
    final productsAsync = ref.watch(storeProductsProvider(widget.storeId));

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        final storeName = storeAsync.asData?.value.name ?? 'this store';
        handleLeave(storeName);
      },
      child: Scaffold(
        backgroundColor: pureWhite,
        body: storeAsync.when(
          loading: () => const Center(child: CircularProgressIndicator(color: primaryGreen)),
          error: (e, s) => Center(child: Text('Could not load store.\n$e', textAlign: TextAlign.center)),
          data: (store) {
            final isPhysical = store.storeType == 'physical';
            final hasCoordinates = store.latitude != null && store.longitude != null;
            final hasWebsite = store.website != null && store.website!.trim().isNotEmpty;

            return SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => handleLeave(store.name),
                        icon: const Icon(Icons.arrow_back_rounded, color: textDark),
                      ),
                      Expanded(
                        child: Text(
                          store.name,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: textDark, fontSize: 17, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.network(
                      store.imageUrl,
                      width: double.infinity,
                      height: 200,
                      fit: BoxFit.cover,
                      errorBuilder: (c, e, s) => Container(
                        height: 200,
                        color: sectionFill,
                        child: const Icon(Icons.storefront_rounded, color: textGray, size: 40),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Icon(
                        isPhysical ? Icons.location_on_rounded : Icons.language_rounded,
                        size: 18,
                        color: primaryGreen,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          isPhysical
                              ? (store.address ?? 'Address not available')
                              : (hasWebsite ? store.website! : 'Online store'),
                          style: const TextStyle(color: textDark, fontSize: 13.5),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (store.averageRating != null) ...[
                        const Icon(Icons.star_rounded, color: star, size: 20),
                        const SizedBox(width: 4),
                        Text(store.averageRating!.toStringAsFixed(1),
                            style: const TextStyle(color: textDark, fontWeight: FontWeight.bold, fontSize: 15)),
                        const SizedBox(width: 4),
                        Text('(${store.ratingCount} review${store.ratingCount == 1 ? '' : 's'})',
                            style: TextStyle(color: textGray.withOpacity(0.8), fontSize: 13)),
                      ] else
                        Text('No reviews yet', style: TextStyle(color: textGray.withOpacity(0.7), fontSize: 13)),
                    ],
                  ),
                  if (store.openingHours != null) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(Icons.schedule_rounded, size: 16, color: textGray.withOpacity(0.8)),
                        const SizedBox(width: 6),
                        Text(store.openingHours!, style: TextStyle(color: textGray.withOpacity(0.85), fontSize: 12.5)),
                      ],
                    ),
                  ],
                  if (store.description != null) ...[
                    const SizedBox(height: 14),
                    Text(store.description!, style: const TextStyle(color: textDark, fontSize: 13, height: 1.4)),
                  ],
                  const SizedBox(height: 24),
                  const Text('Products Available at This Store',
                      style: TextStyle(color: textDark, fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 12),
                  productsAsync.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.symmetric(vertical: 30),
                      child: Center(child: CircularProgressIndicator(color: primaryGreen)),
                    ),
                    error: (e, s) => const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Could not load products.', style: TextStyle(color: textDark)),
                    ),
                    data: (products) {
                      if (products.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: Center(child: Text('No products listed yet.', style: TextStyle(color: textGray.withOpacity(0.7)))),
                        );
                      }
                      final sortedPreview = List<Product>.from(products)
                        ..sort((a, b) => b.ecoScore.compareTo(a.ecoScore));

                      return SizedBox(
                        height: 158,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: sortedPreview.length,
                          separatorBuilder: (context, index) => const SizedBox(width: 12),
                          itemBuilder: (context, index) {
                            final product = sortedPreview[index];
                            final ecoColor = product.ecoScore >= 80
                                ? primaryGreen
                                : (product.ecoScore >= 50 ? const Color(0xFFD68A12) : const Color(0xFFC9442B));
                            return GestureDetector(
                              onTap: () async {
                                final pid = product.id;
                                if (pid == null) return;
                                final detail = await fetchProductById(pid);
                                if (!context.mounted || detail == null) return;
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (context) => ProductDetailScreen(product: detail)),
                                );
                              },
                              child: Container(
                                width: 122,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: pureWhite,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: borderGray),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: Image.network(
                                        product.imageUrl,
                                        width: double.infinity,
                                        height: 62,
                                        fit: BoxFit.cover,
                                        errorBuilder: (c, e, s) => Container(
                                          height: 62,
                                          color: sectionFill,
                                          child: const Icon(Icons.inventory_2_outlined, color: textGray, size: 20),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(product.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(color: textDark, fontWeight: FontWeight.w600, fontSize: 11.5)),
                                    const SizedBox(height: 3),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text('Rs. ${product.price.toStringAsFixed(0)}',
                                            style: const TextStyle(color: textDark, fontWeight: FontWeight.bold, fontSize: 11.5)),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: ecoColor.withOpacity(0.12),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            '${product.ecoScore}',
                                            style: TextStyle(color: ecoColor, fontSize: 10, fontWeight: FontWeight.w800),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: primaryGreen, width: 1.4),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => StoreProductsScreen(
                              storeId: store.id,
                              storeName: store.name,
                            ),
                          ),
                        );
                      },
                      child: const Text('View All Products', style: TextStyle(color: primaryGreen, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  if (isPhysical && hasCoordinates) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryGreen,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        onPressed: () => openDirections(store.latitude!, store.longitude!),
                        icon: const Icon(Icons.map_rounded, color: Colors.white, size: 18),
                        label: const Text('Get Directions', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ] else if (!isPhysical && hasWebsite) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryGreen,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        onPressed: () => openWebsite(store.website!, store.name),
                        icon: const Icon(Icons.language_rounded, color: Colors.white, size: 18),
                        label: const Text('Visit Website', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                  Consumer(builder: (context, ref, _) {
                    final reviewsAsync = ref.watch(storeReviewsWithFeedbackProvider(widget.storeId));
                    return reviewsAsync.when(
                      loading: () => const Padding(
                        padding: EdgeInsets.only(top: 24),
                        child: Center(child: CircularProgressIndicator(color: primaryGreen)),
                      ),
                      error: (e, s) => const SizedBox.shrink(),
                      data: (reviews) {
                        if (reviews.isEmpty) return const SizedBox.shrink();

                        return Padding(
                          padding: const EdgeInsets.only(top: 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Text('What people say about this store', style: TextStyle(color: textDark, fontWeight: FontWeight.bold, fontSize: 16)),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(color: lightGreenBg, borderRadius: BorderRadius.circular(10)),
                                    child: Text('${reviews.length}',
                                        style: const TextStyle(color: primaryGreen, fontSize: 11.5, fontWeight: FontWeight.w700)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              StoreReviewsSection(
                                storeId: store.id,
                                maskReviewerNames: false,
                                allowLikes: true,
                                replyAsRole: null,
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  }),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}