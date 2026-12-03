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
import '../providers/admin_vendor_providers.dart';
import '../providers/dashboard_providers.dart';
import '../screens/admin_tickets_screen.dart';

/// Redesigned left navigation drawer for Super Admin using concentric mint-wave
/// aesthetics, live ticket & urgent counts, Settings, Policy links, and Log Out.
class AdminAppDrawer extends ConsumerWidget {
  const AdminAppDrawer({super.key});

  Future<void> _handleAdminLogout(BuildContext context, WidgetRef ref) async {
    final confirmed = await confirmSignOut(
      context,
      message: 'Are you sure you want to log out of the admin panel?',
      confirmLabel: 'Log Out',
    );
    if (!confirmed || !context.mounted) return;

    final navigator = Navigator.of(context, rootNavigator: true);
    await Supabase.instance.client.auth.signOut();
    ref.read(adminAuthNotifierProvider.notifier).reset();
    ref.read(authNotifierProvider.notifier).reset();
    ref.invalidate(dashboardStatsProvider);
    ref.invalidate(storesOverviewProvider);
    ref.invalidate(pendingVendorCountProvider);
    ref.invalidate(adminAllTicketsStreamProvider);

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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final adminName = ref.watch(adminDisplayNameProvider);
    final profileAsync = ref.watch(currentProfileProvider);
    final profileName = profileAsync.asData?.value?.name.trim();
    final statsAsync = ref.watch(dashboardStatsProvider);
    final openTicketsCount = ref.watch(adminOpenTicketsCountProvider);
    final urgentTicketsCount = ref.watch(adminUrgentTicketsCountProvider);

    final currentEmail = Supabase.instance.client.auth.currentUser?.email?.trim();
    final email = (currentEmail != null && currentEmail.isNotEmpty)
        ? currentEmail
        : AdminIdentity.email;

    final effectiveName = (profileName != null && profileName.isNotEmpty)
        ? profileName
        : ((adminName != null && adminName.trim().isNotEmpty)
            ? adminName.trim()
            : 'Super Admin');

    return EcoDrawerShell(
      displayName: effectiveName,
      subtitle: email,
      badgeLabel: 'Super Admin',
      avatarUrl: profileAsync.asData?.value?.avatarUrl,
      fallbackIcon: Icons.admin_panel_settings_rounded,
      headerExtra: statsAsync.when(
        loading: () => null,
        error: (_, _) => null,
        data: (stats) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFE7F4EC),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _MiniStat(label: 'Stores', value: '${stats.storeCount}'),
              _MiniStat(label: 'Products', value: '${stats.productCount}'),
              _MiniStat(label: 'Users', value: '${stats.userCount}'),
            ],
          ),
        ),
      ),
      onLogOut: () => _handleAdminLogout(context, ref),
      menuItems: [
        EcoDrawerMenuItem(
          icon: Icons.home_rounded,
          label: 'Dashboard',
          isActive: true,
          onTap: () => Navigator.of(context).pop(),
        ),
        EcoDrawerMenuItem(
          icon: Icons.support_agent_rounded,
          label: urgentTicketsCount > 0 ? 'Support Tickets (Urgent)' : 'Support Tickets',
          badgeCount: urgentTicketsCount > 0 ? urgentTicketsCount : openTicketsCount,
          badgeColor: urgentTicketsCount > 0 ? const Color(0xFFC9442B) : null,
          onTap: () => _openScreen(context, const AdminTicketsScreen()),
        ),
        EcoDrawerMenuItem(
          icon: Icons.settings_outlined,
          label: 'Settings',
          onTap: () => _openScreen(
            context,
            const SettingsScreen(role: AppSettingsRole.admin),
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

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;

  const _MiniStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: const TextStyle(
            color: Color(0xFF1B7A43),
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFF536B5B),
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
