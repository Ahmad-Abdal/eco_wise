import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/providers/auth_providers.dart';
import '../../core/providers/support_providers.dart';
import '../../core/widgets/double_back_exit_scope.dart';
import '../../shared/screens/app_info_screens.dart';
import '../../shared/screens/settings_screen.dart';
import '../../shared/widgets/eco_drawer_shell.dart';
import '../../user/providers/profile_providers.dart';
import '../../user/screens/sign_in_screen.dart';
import '../providers/vendor_auth_provider.dart';
import '../providers/vendor_dashboard_providers.dart';
import '../screens/vendor_tickets_screen.dart';

/// Left navigation drawer for Vendors displaying owner name, store name, email,
/// navigation shortcuts (Home, Products, Reviews), Support Tickets, Settings,
/// Platform Info screens, and confirmed Log Out.
class VendorAppDrawer extends ConsumerWidget {
  final int activeTabIndex;
  final ValueChanged<int> onSelectTab;

  const VendorAppDrawer({
    super.key,
    required this.activeTabIndex,
    required this.onSelectTab,
  });

  Future<void> _handleSignOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await confirmSignOut(
      context,
      message: 'Are you sure you want to sign out of your vendor account?',
      confirmLabel: 'Log Out',
    );
    if (!confirmed || !context.mounted) return;

    final navigator = Navigator.of(context, rootNavigator: true);
    await Supabase.instance.client.auth.signOut();
    ref.read(authNotifierProvider.notifier).reset();
    ref.read(vendorAuthNotifierProvider.notifier).reset();
    ref.read(adminAuthNotifierProvider.notifier).reset();
    ref.invalidate(currentVendorStoreProvider);
    ref.invalidate(currentProfileProvider);
    ref.invalidate(vendorTicketsStreamProvider);

    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const SignInScreen()),
      (route) => false,
    );
  }

  void _openScreen(BuildContext context, Widget screen) {
    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.push(MaterialPageRoute(builder: (_) => screen));
  }

  void _switchTab(BuildContext context, int index) {
    Navigator.of(context).pop();
    onSelectTab(index);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(currentProfileProvider);
    final profile = profileAsync.asData?.value;
    final storeAsync = ref.watch(currentVendorStoreProvider);
    final store = storeAsync.asData?.value;
    final openTickets = ref.watch(vendorOpenTicketsCountProvider);

    final authUser = Supabase.instance.client.auth.currentUser;
    final vendorName = (profile?.name.trim().isNotEmpty == true)
        ? profile!.name.trim()
        : ((authUser?.userMetadata?['name'] as String? ?? '').trim().isNotEmpty
            ? (authUser!.userMetadata!['name'] as String).trim()
            : 'EcoWise Vendor');
    final email = (profile?.email?.trim().isNotEmpty == true)
        ? profile!.email!.trim()
        : (authUser?.email ?? '');
    final storeName = store?.name.trim().isNotEmpty == true ? store!.name.trim() : null;

    return EcoDrawerShell(
      displayName: vendorName,
      subtitle: email,
      badgeLabel: 'Approved Vendor',
      avatarUrl: store?.imageUrl.isNotEmpty == true ? store!.imageUrl : profile?.avatarUrl,
      fallbackIcon: Icons.storefront_rounded,
      headerExtra: storeName != null
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFE7F4EC),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.storefront_rounded, size: 15, color: Color(0xFF1B7A43)),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      storeName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF1B7A43),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            )
          : null,
      onLogOut: () => _handleSignOut(context, ref),
      menuItems: [
        EcoDrawerMenuItem(
          icon: Icons.home_rounded,
          label: 'Home',
          isActive: activeTabIndex == 0,
          onTap: () => _switchTab(context, 0),
        ),
        EcoDrawerMenuItem(
          icon: Icons.inventory_2_outlined,
          label: 'Products',
          isActive: activeTabIndex == 1,
          onTap: () => _switchTab(context, 1),
        ),
        EcoDrawerMenuItem(
          icon: Icons.reviews_outlined,
          label: 'Reviews',
          isActive: activeTabIndex == 2,
          onTap: () => _switchTab(context, 2),
        ),
        EcoDrawerMenuItem(
          icon: Icons.support_agent_rounded,
          label: 'Support Tickets',
          badgeCount: openTickets,
          onTap: () => _openScreen(context, const VendorTicketsScreen()),
        ),
        EcoDrawerMenuItem(
          icon: Icons.settings_outlined,
          label: 'Settings',
          onTap: () => _openScreen(
            context,
            const SettingsScreen(role: AppSettingsRole.vendor),
          ),
        ),
        EcoDrawerMenuItem(
          icon: Icons.info_outline_rounded,
          label: 'About EcoWise',
          isDividerBefore: true,
          onTap: () => _openScreen(context, const AboutEcoWiseScreen()),
        ),
        EcoDrawerMenuItem(
          icon: Icons.privacy_tip_outlined,
          label: 'Privacy Policy',
          onTap: () => _openScreen(context, const PrivacyPolicyScreen()),
        ),
        EcoDrawerMenuItem(
          icon: Icons.gavel_rounded,
          label: 'Terms & Guidelines',
          onTap: () => _openScreen(context, const TermsGuidelinesScreen()),
        ),
      ],
    );
  }
}
