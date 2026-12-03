import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Intercepts the Android/system back button on root screens so pressing Back
/// never closes the app abruptly:
///  - If on a secondary tab ([isOnHomeTab] == false), first navigates back to Home/Dashboard.
///  - Otherwise, first press warns "Press back again to exit EcoWise".
///  - Second press within 2.5s opens a confirmation dialog ("Close EcoWise?")
///    before calling [SystemNavigator.pop].
class DoubleBackExitScope extends StatefulWidget {
  final Widget child;
  final bool isOnHomeTab;
  final VoidCallback? onNavigateHomeTab;

  const DoubleBackExitScope({
    super.key,
    required this.child,
    this.isOnHomeTab = true,
    this.onNavigateHomeTab,
  });

  @override
  State<DoubleBackExitScope> createState() => _DoubleBackExitScopeState();
}

class _DoubleBackExitScopeState extends State<DoubleBackExitScope> {
  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);

  DateTime? _lastBackPressAt;
  bool _isDialogOpen = false;

  Future<void> _handleBackPressed() async {
    if (_isDialogOpen) return;

    // 1. If user is on a sub-tab (Wishlist, Analytics, Stores, etc.), switch
    //    back to the primary tab first and record this press cleanly.
    if (!widget.isOnHomeTab && widget.onNavigateHomeTab != null) {
      widget.onNavigateHomeTab!();
      _lastBackPressAt = DateTime.now();
      _showPressAgainBanner();
      return;
    }

    final now = DateTime.now();
    final withinWindow =
        _lastBackPressAt != null && now.difference(_lastBackPressAt!) <= const Duration(milliseconds: 2500);

    if (!withinWindow) {
      _lastBackPressAt = now;
      _showPressAgainBanner();
      return;
    }

    // 2. Second press within window -> ask in confirmation dialog before exiting.
    _isDialogOpen = true;
    _lastBackPressAt = null;
    ScaffoldMessenger.of(context).clearSnackBars();

    final shouldClose = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Row(
          children: [
            Icon(Icons.eco_rounded, color: primaryGreen, size: 24),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Close EcoWise?',
                style: TextStyle(color: textDark, fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ),
          ],
        ),
        content: const Text(
          'Do you want to close the app?',
          style: TextStyle(color: textGray, fontSize: 14, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancel', style: TextStyle(color: textGray, fontWeight: FontWeight.w600)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryGreen,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Close App', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    _isDialogOpen = false;
    if (shouldClose == true && mounted) {
      await SystemNavigator.pop();
    }
  }

  void _showPressAgainBanner() {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Press back again to close EcoWise'),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleBackPressed();
      },
      child: widget.child,
    );
  }
}

/// Shared confirmation dialog used by EVERY Sign Out / Log Out button so users
/// are never signed out accidentally on a single tap.
Future<bool> confirmSignOut(
  BuildContext context, {
  String title = 'Sign Out?',
  String message = 'Are you sure you want to sign out of EcoWise?',
  String confirmLabel = 'Sign Out',
}) async {
  const Color primaryGreen = Color(0xFF1B7A43);
  const Color textDark = Color(0xFF1A1A1A);
  const Color textGray = Color(0xFF6B6B6B);

  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (dialogCtx) => AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(
        title,
        style: const TextStyle(color: textDark, fontWeight: FontWeight.bold),
      ),
      content: Text(
        message,
        style: const TextStyle(color: textGray, fontSize: 14, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogCtx).pop(false),
          child: const Text('Cancel', style: TextStyle(color: textGray, fontWeight: FontWeight.w600)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: primaryGreen,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: () => Navigator.of(dialogCtx).pop(true),
          child: Text(confirmLabel, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        ),
      ],
    ),
  );
  return confirmed == true;
}
