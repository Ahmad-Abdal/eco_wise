import 'package:flutter/material.dart';

/// Shared modern left drawer shell featuring layered mint-green concentric
/// arcs on top, an identity block, crisp icon+label menu items, and a pinned
/// Log Out footer — used across User, Vendor, and Admin dashboards.
class EcoDrawerShell extends StatelessWidget {
  final String displayName;
  final String? subtitle;
  final String? badgeLabel;
  final String? avatarUrl;
  final IconData fallbackIcon;
  final Widget? headerExtra;
  final List<EcoDrawerMenuItem> menuItems;
  final VoidCallback onLogOut;

  const EcoDrawerShell({
    super.key,
    required this.displayName,
    this.subtitle,
    this.badgeLabel,
    this.avatarUrl,
    this.fallbackIcon = Icons.person_rounded,
    this.headerExtra,
    required this.menuItems,
    required this.onLogOut,
  });

  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color vibrantGreen = Color(0xFF24AC5D);
  static const Color lightGreenBg = Color(0xFFE7F4EC);
  static const Color textDark = Color(0xFF1F2421);
  static const Color textGray = Color(0xFF6B726D);
  static const Color borderGray = Color(0xFFE8ECE9);

  @override
  Widget build(BuildContext context) {
    final cleanAvatar = avatarUrl?.trim() ?? '';
    final hasAvatar = cleanAvatar.isNotEmpty;
    final topPad = MediaQuery.of(context).padding.top;

    return Drawer(
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: Column(
        children: [
          // ---------- Concentric Mint Arc Header (Inspired Design) ----------
          SizedBox(
            width: double.infinity,
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned(
                  right: -46,
                  top: -42,
                  child: Container(
                    width: 220,
                    height: 220,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: vibrantGreen.withValues(alpha: 0.11),
                    ),
                  ),
                ),
                Positioned(
                  right: -16,
                  top: -78,
                  child: Container(
                    width: 240,
                    height: 240,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: vibrantGreen.withValues(alpha: 0.16),
                    ),
                  ),
                ),
                Positioned(
                  right: 30,
                  top: -115,
                  child: Container(
                    width: 210,
                    height: 210,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: vibrantGreen.withValues(alpha: 0.22),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(22, topPad + 22, 20, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(2.5),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white,
                              border: Border.all(
                                color: vibrantGreen.withValues(alpha: 0.3),
                                width: 1.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: primaryGreen.withValues(alpha: 0.12),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: CircleAvatar(
                              radius: 30,
                              backgroundColor: lightGreenBg,
                              backgroundImage: hasAvatar ? NetworkImage(cleanAvatar) : null,
                              child: !hasAvatar
                                  ? Icon(fallbackIcon, color: primaryGreen, size: 30)
                                  : null,
                            ),
                          ),
                          const Spacer(),
                          if (badgeLabel != null && badgeLabel!.trim().isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.92),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: vibrantGreen.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                badgeLabel!,
                                style: const TextStyle(
                                  color: primaryGreen,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        displayName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: textDark,
                          fontSize: 21,
                          fontWeight: FontWeight.bold,
                          height: 1.15,
                        ),
                      ),
                      if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: textGray,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                      if (headerExtra != null) ...[
                        const SizedBox(height: 12),
                        headerExtra!,
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ---------- Clean Minimalist Navigation Rows ----------
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              children: menuItems.map((item) {
                if (item.isDividerBefore) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        child: Divider(color: borderGray, height: 1),
                      ),
                      _EcoDrawerRow(item: item),
                    ],
                  );
                }
                return _EcoDrawerRow(item: item);
              }).toList(),
            ),
          ),

          // ---------- Pinned Bottom Log Out ----------
          const Divider(color: borderGray, height: 1),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: onLogOut,
                child: Container(
                  width: double.infinity,
                  height: 46,
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.logout_rounded, color: Colors.redAccent, size: 19),
                      SizedBox(width: 8),
                      Text(
                        'Log Out',
                        style: TextStyle(
                          color: Colors.redAccent,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class EcoDrawerMenuItem {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isActive;
  final int badgeCount;
  final Color? badgeColor;
  final bool isDividerBefore;

  const EcoDrawerMenuItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isActive = false,
    this.badgeCount = 0,
    this.badgeColor,
    this.isDividerBefore = false,
  });
}

class _EcoDrawerRow extends StatelessWidget {
  final EcoDrawerMenuItem item;

  const _EcoDrawerRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final activeColor = EcoDrawerShell.vibrantGreen;
    final fgColor = item.isActive ? activeColor : const Color(0xFF424844);
    final iconColor = item.isActive ? activeColor : const Color(0xFF717873);

    return Material(
      color: item.isActive ? activeColor.withValues(alpha: 0.08) : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: item.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Icon(item.icon, color: iconColor, size: 22),
              const SizedBox(width: 18),
              Expanded(
                child: Text(
                  item.label,
                  style: TextStyle(
                    color: fgColor,
                    fontSize: 15,
                    fontWeight: item.isActive ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
              if (item.badgeCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: item.badgeColor ?? EcoDrawerShell.primaryGreen,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    item.badgeCount > 99 ? '99+' : '${item.badgeCount}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
