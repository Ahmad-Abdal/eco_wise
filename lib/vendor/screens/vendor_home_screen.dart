import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../admin/models/product.dart';
import '../../admin/models/store.dart';
import '../../core/providers/review_feedback_providers.dart';
import '../../core/widgets/double_back_exit_scope.dart';
import '../../shared/widgets/store_reviews_section.dart';
import '../../user/widgets/rounded_bottom_nav.dart';
import '../providers/vendor_dashboard_providers.dart';
import '../widgets/vendor_app_drawer.dart';
import 'vendor_add_product_screen.dart';
import 'vendor_add_store_screen.dart';
import 'vendor_edit_product_screen.dart';
import 'vendor_edit_store_screen.dart';

class VendorHomeScreen extends ConsumerStatefulWidget {
  const VendorHomeScreen({super.key});

  @override
  ConsumerState<VendorHomeScreen> createState() => VendorHomeScreenState();
}

class VendorHomeScreenState extends ConsumerState<VendorHomeScreen> {
  static const Color pureWhite = Colors.white;
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);
  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color lightGreenBg = Color(0xFFE7F4EC);
  static const Color borderGray = Color(0xFFE0E0E0);
  static const Color sectionFill = Color(0xFFF7F8F6);

  int selectedIndex = 0;

  static const navItems = [
    NavItemData(icon: Icons.home_rounded, label: 'Home'),
    NavItemData(icon: Icons.inventory_2_rounded, label: 'Products'),
    NavItemData(icon: Icons.reviews_rounded, label: 'Reviews'),
  ];

  void _selectTab(int index) {
    setState(() => selectedIndex = index);
    final store = ref
        .read(currentVendorStoreProvider)
        .maybeWhen(data: (s) => s, orElse: () => null);
    if (store == null) return;
    if (index == 0 || index == 1) {
      ref.invalidate(vendorStoreProductsProvider(store.id));
      ref.invalidate(vendorMetricsProvider(store.id));
    } else if (index == 2) {
      ref.invalidate(storeReviewsWithFeedbackProvider(store.id));
    }
  }

  Future<void> _refreshStoreData() async {
    final store = ref
        .read(currentVendorStoreProvider)
        .maybeWhen(data: (s) => s, orElse: () => null);
    ref.invalidate(currentVendorStoreProvider);
    if (store != null) {
      ref.invalidate(vendorStoreProductsProvider(store.id));
      ref.invalidate(vendorMetricsProvider(store.id));
      ref.invalidate(storeReviewsWithFeedbackProvider(store.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final storeAsync = ref.watch(currentVendorStoreProvider);

    return DoubleBackExitScope(
      isOnHomeTab: selectedIndex == 0,
      onNavigateHomeTab: () => _selectTab(0),
      child: Scaffold(
        backgroundColor: pureWhite,
        drawer: VendorAppDrawer(
          activeTabIndex: selectedIndex,
          onSelectTab: _selectTab,
        ),
        body: SafeArea(
          bottom: false,
          child: IndexedStack(
            index: selectedIndex,
            children: [
              _VendorDashboardTab(
                storeAsync: storeAsync,
                onRefresh: _refreshStoreData,
                onGoToProducts: () => _selectTab(1),
              ),
              _VendorProductsTab(
                storeAsync: storeAsync,
                onRefresh: _refreshStoreData,
              ),
              _VendorReviewsTab(
                storeAsync: storeAsync,
                onRefresh: _refreshStoreData,
              ),
            ],
          ),
        ),
        bottomNavigationBar: RoundedBottomNav(
          selectedIndex: selectedIndex,
          onTap: _selectTab,
          items: navItems,
        ),
      ),
    );
  }
}

class _VendorTopBar extends StatelessWidget {
  final String title;
  final List<Widget>? trailing;

  const _VendorTopBar({required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      color: Colors.white,
      child: Row(
        children: [
          Material(
            color: const Color(0xFFE7F4EC),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => Scaffold.of(context).openDrawer(),
              child: const SizedBox(
                width: 44,
                height: 44,
                child: Icon(Icons.menu_rounded, color: Color(0xFF1B7A43), size: 24),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: Color(0xFF1A1A1A),
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          ...?trailing,
        ],
      ),
    );
  }
}

class _VendorDashboardTab extends ConsumerWidget {
  final AsyncValue<Store?> storeAsync;
  final Future<void> Function() onRefresh;
  final VoidCallback onGoToProducts;

  const _VendorDashboardTab({
    required this.storeAsync,
    required this.onRefresh,
    required this.onGoToProducts,
  });

  static const Color pureWhite = Colors.white;
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);
  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color lightGreenBg = Color(0xFFE7F4EC);
  static const Color borderGray = Color(0xFFE0E0E0);
  static const Color sectionFill = Color(0xFFF7F8F6);

  Future<void> _handleCancelDeletionRequest(
    BuildContext context,
    WidgetRef ref,
    String storeId,
  ) async {
    try {
      await ref.read(vendorStoreControllerProvider).cancelStoreDeletion(storeId);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Store removal request cancelled.'),
          backgroundColor: primaryGreen,
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to cancel request: $e'), backgroundColor: Colors.redAccent),
      );
    }
  }

  Future<void> _showRequestDeletionDialog(
    BuildContext context,
    WidgetRef ref,
    String storeId,
  ) async {
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: pureWhite,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 26),
            SizedBox(width: 8),
            Text('Request Store Removal', style: TextStyle(color: textDark, fontWeight: FontWeight.bold, fontSize: 18)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Per platform guidelines, removing your store requires Admin Approval. When approved, your store and listed products will be permanently removed.',
              style: TextStyle(color: textGray, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: reasonController,
              maxLines: 3,
              style: const TextStyle(color: textDark, fontSize: 14),
              decoration: InputDecoration(
                labelText: 'Reason for removal *',
                labelStyle: const TextStyle(color: textGray),
                hintText: 'e.g. Business closing, re-evaluating inventory...',
                filled: true,
                fillColor: sectionFill,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: borderGray)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: borderGray)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.redAccent)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Cancel', style: TextStyle(color: textGray)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () {
              if (reasonController.text.trim().isEmpty) {
                ScaffoldMessenger.of(dialogCtx).showSnackBar(
                  const SnackBar(content: Text('Please enter a reason')),
                );
                return;
              }
              Navigator.pop(dialogCtx, true);
            },
            child: const Text('Submit Request', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      try {
        await ref.read(vendorStoreControllerProvider).requestStoreDeletion(
              storeId,
              reasonController.text.trim(),
            );
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Store removal request submitted to Admin for review.'),
            backgroundColor: primaryGreen,
          ),
        );
      } catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to submit removal request: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  Widget _buildStatCard({required String title, required String value, required IconData icon}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: sectionFill,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderGray),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: primaryGreen, size: 24),
            const SizedBox(height: 12),
            Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: textDark)),
            const SizedBox(height: 2),
            Text(title, style: const TextStyle(fontSize: 12, color: textGray, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      children: [
        _VendorTopBar(
          title: 'Vendor Portal',
          trailing: [
            storeAsync.maybeWhen(
              data: (store) => store == null
                  ? TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: primaryGreen),
                      icon: const Icon(Icons.add_business_rounded, size: 18),
                      label: const Text('Add Store', style: TextStyle(fontWeight: FontWeight.bold)),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const VendorAddStoreScreen()),
                        );
                      },
                    )
                  : const SizedBox.shrink(),
              orElse: () => const SizedBox.shrink(),
            ),
          ],
        ),
        Expanded(
          child: RefreshIndicator(
            color: primaryGreen,
            onRefresh: onRefresh,
            child: storeAsync.when(
              loading: () => const Center(child: CircularProgressIndicator(color: primaryGreen)),
              error: (e, _) => Center(child: Text('Could not load store data: $e')),
              data: (store) {
                if (store == null) {
                  return ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                    children: [
                      const SizedBox(height: 36),
                      Center(
                        child: Container(
                          width: 100,
                          height: 100,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: lightGreenBg,
                          ),
                          child: const Icon(Icons.storefront_rounded, size: 52, color: primaryGreen),
                        ),
                      ),
                      const SizedBox(height: 24),
                      const Text(
                        'Welcome to Vendor Portal!',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: textDark),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Your vendor account is approved. Set up your store with location, opening hours, and details to begin adding eco-friendly products to EcoWise.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14, color: textGray, height: 1.5),
                      ),
                      const SizedBox(height: 32),
                      SizedBox(
                        height: 54,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryGreen,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          icon: const Icon(Icons.add_business_rounded, color: Colors.white),
                          label: const Text(
                            'Create Your Store',
                            style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const VendorAddStoreScreen()),
                            );
                          },
                        ),
                      ),
                    ],
                  );
                }

                final metricsAsync = ref.watch(vendorMetricsProvider(store.id));

                return SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (store.deletionRequested) ...[
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF3CD),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFFFEEBA)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.warning_amber_rounded, color: Color(0xFF856404), size: 22),
                                  SizedBox(width: 8),
                                  Text(
                                    'Store Removal Under Review',
                                    style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF856404), fontSize: 15),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'You requested Admin to remove this store.\nReason: "${store.deletionReason ?? 'No reason specified'}"',
                                style: const TextStyle(color: Color(0xFF856404), fontSize: 13),
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF856404),
                                  side: const BorderSide(color: Color(0xFF856404)),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                                onPressed: () => _handleCancelDeletionRequest(context, ref, store.id),
                                child: const Text('Cancel Removal Request', style: TextStyle(fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                        ),
                      ],

                      // Store Card Header
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: pureWhite,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: borderGray),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: store.imageUrl.isNotEmpty
                                      ? Image.network(
                                          store.imageUrl,
                                          width: 60,
                                          height: 60,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => Container(
                                            width: 60,
                                            height: 60,
                                            color: sectionFill,
                                            child: const Icon(Icons.storefront, color: primaryGreen),
                                          ),
                                        )
                                      : Container(
                                          width: 60,
                                          height: 60,
                                          color: sectionFill,
                                          child: const Icon(Icons.storefront, color: primaryGreen),
                                        ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        store.name,
                                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: textDark),
                                      ),
                                      const SizedBox(height: 4),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                        decoration: BoxDecoration(color: lightGreenBg, borderRadius: BorderRadius.circular(8)),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.verified_rounded, color: primaryGreen, size: 12),
                                            SizedBox(width: 4),
                                            Text('Approved Vendor', style: TextStyle(color: primaryGreen, fontSize: 11, fontWeight: FontWeight.bold)),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.edit_outlined, color: primaryGreen),
                                  tooltip: 'Edit Store',
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(builder: (_) => VendorEditStoreScreen(store: store)),
                                    );
                                  },
                                ),
                              ],
                            ),
                            if (store.address != null && store.address!.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(Icons.location_on_outlined, size: 16, color: textGray),
                                  const SizedBox(width: 6),
                                  Expanded(child: Text(store.address!, style: const TextStyle(fontSize: 12, color: textGray, height: 1.3))),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Metrics row
                      metricsAsync.when(
                        loading: () => const SizedBox(height: 80, child: Center(child: CircularProgressIndicator(color: primaryGreen))),
                        error: (_, _) => const SizedBox(),
                        data: (metrics) => Row(
                          children: [
                            _buildStatCard(
                              title: 'Active Products',
                              value: '${metrics.productCount}',
                              icon: Icons.inventory_2_outlined,
                            ),
                            const SizedBox(width: 12),
                            _buildStatCard(
                              title: 'Avg. Eco Score',
                              value: metrics.averageEcoScore > 0 ? '${metrics.averageEcoScore}' : 'N/A',
                              icon: Icons.eco_outlined,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Quick Actions
                      const Text('Actions', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: textDark)),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryGreen,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                              ),
                              icon: const Icon(Icons.add, color: Colors.white, size: 20),
                              label: const Text('Add Product', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => VendorAddProductScreen(storeId: store.id, storeName: store.name),
                                  ),
                                ).then((_) {
                                  ref.invalidate(vendorStoreProductsProvider(store.id));
                                  ref.invalidate(vendorMetricsProvider(store.id));
                                });
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: textDark,
                                side: const BorderSide(color: borderGray, width: 1.2),
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                              ),
                              icon: const Icon(Icons.format_list_bulleted, color: primaryGreen, size: 20),
                              label: const Text('Manage Items', style: TextStyle(fontWeight: FontWeight.bold)),
                              onPressed: onGoToProducts,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 28),

                      // Store Preview
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Store Products', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: textDark)),
                          TextButton(
                            onPressed: onGoToProducts,
                            child: const Text('View All', style: TextStyle(color: primaryGreen, fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      Consumer(
                        builder: (context, ref, _) {
                          final productsAsync = ref.watch(vendorStoreProductsProvider(store.id));
                          return productsAsync.when(
                            loading: () => const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator(color: primaryGreen))),
                            error: (e, _) => Text('Could not load products: $e'),
                            data: (products) {
                              if (products.isEmpty) {
                                return Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                                  decoration: BoxDecoration(color: sectionFill, borderRadius: BorderRadius.circular(16)),
                                  child: const Center(
                                    child: Text('No products added yet. Tap "Add Product" to create one.', style: TextStyle(color: textGray, fontSize: 13)),
                                  ),
                                );
                              }

                              final previewList = products.take(4).toList();
                              return Column(
                                children: previewList.map((p) {
                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: sectionFill,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(color: borderGray),
                                    ),
                                    child: Row(
                                      children: [
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(10),
                                          child: Image.network(
                                            p.imageUrl,
                                            width: 44,
                                            height: 44,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, _, _) => const Icon(Icons.eco, color: primaryGreen),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: textDark)),
                                              Text('Rs. ${p.price.toStringAsFixed(0)}', style: const TextStyle(fontSize: 12, color: primaryGreen, fontWeight: FontWeight.w600)),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(color: lightGreenBg, borderRadius: BorderRadius.circular(8)),
                                          child: Text('Eco ${p.ecoScore}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: primaryGreen)),
                                        ),
                                      ],
                                    ),
                                  );
                                }).toList(),
                              );
                            },
                          );
                        },
                      ),

                      const SizedBox(height: 32),

                      // Danger Zone: Store Removal
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF5F5),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFFFD2D2)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.store_mall_directory_outlined, color: Colors.redAccent, size: 24),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Store Removal', style: TextStyle(fontWeight: FontWeight.bold, color: textDark, fontSize: 14)),
                                  const SizedBox(height: 2),
                                  Text(
                                    store.deletionRequested
                                        ? 'Removal request pending Admin approval'
                                        : 'Requires platform admin review & approval',
                                    style: const TextStyle(color: textGray, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                            if (!store.deletionRequested)
                              TextButton(
                                onPressed: () => _showRequestDeletionDialog(context, ref, store.id),
                                child: const Text('Request', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                              )
                            else
                              TextButton(
                                onPressed: () => _handleCancelDeletionRequest(context, ref, store.id),
                                child: const Text('Cancel', style: TextStyle(color: primaryGreen, fontWeight: FontWeight.bold)),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _VendorProductsTab extends ConsumerStatefulWidget {
  final AsyncValue<Store?> storeAsync;
  final Future<void> Function() onRefresh;

  const _VendorProductsTab({required this.storeAsync, required this.onRefresh});

  @override
  ConsumerState<_VendorProductsTab> createState() => _VendorProductsTabState();
}

class _VendorProductsTabState extends ConsumerState<_VendorProductsTab> {
  static const Color pureWhite = Colors.white;
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);
  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color lightGreenBg = Color(0xFFE7F4EC);
  static const Color borderGray = Color(0xFFE0E0E0);
  static const Color sectionFill = Color(0xFFF7F8F6);

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleDeleteProduct(Store store, Product product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: pureWhite,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Delete Product?', style: TextStyle(color: textDark, fontWeight: FontWeight.bold)),
        content: Text(
          'Are you sure you want to remove "${product.name}"? This product will no longer appear to users.',
          style: const TextStyle(color: textGray, fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Cancel', style: TextStyle(color: textGray)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    try {
      await ref.read(vendorStoreControllerProvider).deleteProduct(product.id!, store.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('"${product.name}" has been deleted')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete product: $e'), backgroundColor: Colors.redAccent),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.storeAsync.asData?.value;

    return Column(
      children: [
        _VendorTopBar(
          title: 'Products',
          trailing: [
            if (store != null)
              Container(
                decoration: BoxDecoration(
                  color: lightGreenBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: IconButton(
                  icon: const Icon(Icons.add_rounded, color: primaryGreen),
                  tooltip: 'Add Product',
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => VendorAddProductScreen(storeId: store.id, storeName: store.name),
                      ),
                    ).then((_) {
                      ref.invalidate(vendorStoreProductsProvider(store.id));
                      ref.invalidate(vendorMetricsProvider(store.id));
                    });
                  },
                ),
              ),
          ],
        ),
        if (store == null)
          const Expanded(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Create your store from the Home tab first to manage products.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: textGray, fontSize: 14),
                ),
              ),
            ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _searchQuery = v),
              decoration: InputDecoration(
                hintText: 'Search your products...',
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
                contentPadding: const EdgeInsets.symmetric(vertical: 11),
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
                  borderSide: const BorderSide(color: primaryGreen, width: 1.4),
                ),
              ),
            ),
          ),
          Expanded(
            child: Consumer(
              builder: (context, ref, _) {
                final productsAsync = ref.watch(vendorStoreProductsProvider(store.id));
                return RefreshIndicator(
                  color: primaryGreen,
                  onRefresh: widget.onRefresh,
                  child: productsAsync.when(
                    loading: () => const Center(child: CircularProgressIndicator(color: primaryGreen)),
                    error: (e, _) => Center(child: Text('Error loading products: $e')),
                    data: (products) {
                      final q = _searchQuery.trim().toLowerCase();
                      final filtered = q.isEmpty
                          ? products
                          : products.where((p) {
                              return p.name.toLowerCase().contains(q) ||
                                  (p.category ?? '').toLowerCase().contains(q) ||
                                  p.material.toLowerCase().contains(q);
                            }).toList();

                      if (filtered.isEmpty) {
                        return ListView(
                          children: [
                            const SizedBox(height: 90),
                            Center(
                              child: Container(
                                width: 80,
                                height: 80,
                                decoration: const BoxDecoration(shape: BoxShape.circle, color: lightGreenBg),
                                child: const Icon(Icons.inventory_2_outlined, size: 38, color: primaryGreen),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Center(
                              child: Text(
                                products.isEmpty ? 'No products in your store yet' : 'No matching products',
                                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: textDark),
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Center(
                              child: Text(
                                'Tap + above to add eco-friendly products.',
                                style: TextStyle(color: textGray, fontSize: 13),
                              ),
                            ),
                          ],
                        );
                      }

                      return ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final p = filtered[index];
                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: pureWhite,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: borderGray),
                            ),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image.network(
                                    p.imageUrl,
                                    width: 62,
                                    height: 62,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Container(
                                      width: 62,
                                      height: 62,
                                      color: sectionFill,
                                      child: const Icon(Icons.eco_rounded, color: primaryGreen),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        p.name,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: textDark),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'Rs. ${p.price.toStringAsFixed(0)}',
                                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: primaryGreen),
                                      ),
                                      const SizedBox(height: 4),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                            decoration: BoxDecoration(color: lightGreenBg, borderRadius: BorderRadius.circular(8)),
                                            child: Text(
                                              'Eco: ${p.ecoScore}',
                                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: primaryGreen),
                                            ),
                                          ),
                                          if (p.category != null)
                                            Text(
                                              p.category!,
                                              style: const TextStyle(fontSize: 11, color: textGray),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.edit_outlined, color: textDark, size: 20),
                                  tooltip: 'Edit',
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(builder: (_) => VendorEditProductScreen(productId: p.id!)),
                                    ).then((_) {
                                      ref.invalidate(vendorStoreProductsProvider(store.id));
                                      ref.invalidate(vendorMetricsProvider(store.id));
                                    });
                                  },
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                                  tooltip: 'Delete',
                                  onPressed: () => _handleDeleteProduct(store, p),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _VendorReviewsTab extends ConsumerWidget {
  final AsyncValue<Store?> storeAsync;
  final Future<void> Function() onRefresh;

  const _VendorReviewsTab({required this.storeAsync, required this.onRefresh});

  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color lightGreenBg = Color(0xFFE7F4EC);
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = storeAsync.asData?.value;

    return Column(
      children: [
        const _VendorTopBar(title: 'Store Reviews'),
        if (store == null)
          const Expanded(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Create your store first to receive and view customer reviews.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: textGray, fontSize: 14),
                ),
              ),
            ),
          )
        else
          Expanded(
            child: RefreshIndicator(
              color: primaryGreen,
              onRefresh: onRefresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: lightGreenBg,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: primaryGreen.withValues(alpha: 0.25)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.star_rounded, color: Color(0xFFF59E0B), size: 28),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                store.averageRating != null
                                    ? '${store.averageRating!.toStringAsFixed(1)} Average Rating'
                                    : 'Store Customer Reviews',
                                style: const TextStyle(
                                  color: textDark,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${store.ratingCount} total review${store.ratingCount == 1 ? '' : 's'} · User identities masked for privacy',
                                style: const TextStyle(color: primaryGreen, fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  StoreReviewsSection(
                    storeId: store.id,
                    maskReviewerNames: true,
                    allowLikes: true,
                    replyAsRole: 'vendor',
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
