import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/providers/auth_providers.dart';
import '../../core/providers/support_providers.dart';
import '../../core/widgets/double_back_exit_scope.dart';
import '../../shared/screens/app_info_screens.dart';
import '../../shared/screens/settings_screen.dart';
import '../../shared/widgets/eco_drawer_shell.dart';
import '../providers/home_providers.dart';
import '../providers/notifications_providers.dart';
import '../providers/profile_providers.dart';
import '../screens/sign_in_screen.dart';
import '../screens/user_tickets_screen.dart';

/// Redesigned left navigation drawer for Users with concentric mint-wave header,
/// prominent user identity, FAQs & Support tickets, Settings, Info links, and Log Out.
class UserAppDrawer extends ConsumerWidget {
  const UserAppDrawer({super.key});

  Future<void> _handleLogOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await confirmSignOut(
      context,
      message: 'Are you sure you want to log out of EcoWise?',
      confirmLabel: 'Log Out',
    );
    if (!confirmed || !context.mounted) return;

    final navigator = Navigator.of(context, rootNavigator: true);
    await Supabase.instance.client.auth.signOut();
    ref.read(authNotifierProvider.notifier).reset();
    ref.read(adminAuthNotifierProvider.notifier).reset();
    ref.read(sessionProfileCacheProvider.notifier).clear();
    ref.invalidate(userDisplayNameProvider);
    ref.invalidate(currentProfileProvider);
    ref.invalidate(userEcoScoreProvider);
    ref.invalidate(recommendedProductsProvider);
    ref.invalidate(unreadCountProvider);
    ref.invalidate(userTicketsStreamProvider);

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
    final profile = ref.watch(effectiveCurrentProfileProvider);
    final displayName = ref.watch(userDisplayNameProvider);
    final ecoScoreAsync = ref.watch(userEcoScoreProvider);
    final ticketsAsync = ref.watch(userTicketsStreamProvider);

    final openTickets = ticketsAsync.maybeWhen(
      data: (list) => list.where((t) => !t.isDone).length,
      orElse: () => 0,
    );

    final effectiveName = (displayName != null && displayName.trim().isNotEmpty)
        ? displayName.trim()
        : (profile?.name.trim().isNotEmpty == true ? profile!.name.trim() : 'EcoWise Explorer');

    final email = (profile?.email != null && profile!.email!.trim().isNotEmpty)
        ? profile.email!.trim()
        : (Supabase.instance.client.auth.currentUser?.email ?? '');

    final ecoScore = ecoScoreAsync.asData?.value;
    final badge = ecoScore != null ? 'Eco-Score $ecoScore' : 'Eco Member';

    return EcoDrawerShell(
      displayName: effectiveName,
      subtitle: email,
      badgeLabel: badge,
      avatarUrl: profile?.avatarUrl,
      fallbackIcon: Icons.person_rounded,
      headerExtra: (profile?.city != null && profile!.city!.trim().isNotEmpty)
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.location_on_outlined, color: Color(0xFF1B7A43), size: 14),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    profile.city!.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF1B7A43),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            )
          : null,
      onLogOut: () => _handleLogOut(context, ref),
      menuItems: [
        EcoDrawerMenuItem(
          icon: Icons.home_rounded,
          label: 'Home',
          isActive: true,
          onTap: () => Navigator.of(context).pop(),
        ),
        EcoDrawerMenuItem(
          icon: Icons.support_agent_rounded,
          label: 'FAQs & Support',
          badgeCount: openTickets,
          onTap: () => _openScreen(context, const UserFaqsAndSupportPage()),
        ),
        EcoDrawerMenuItem(
          icon: Icons.settings_outlined,
          label: 'Settings',
          onTap: () => _openScreen(
            context,
            const SettingsScreen(role: AppSettingsRole.user),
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
