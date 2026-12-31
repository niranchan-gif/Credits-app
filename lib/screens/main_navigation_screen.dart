import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../utils/app_colors.dart';
import '../utils/app_typography.dart';
import 'home_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';
import 'add_borrower_screen.dart';
import '../services/backup_freshness_service.dart';
import '../widgets/read_only_banner.dart';
import '../services/auto_backup_manager.dart';
import '../widgets/progress_dialog.dart';
import '../widgets/legacy_migration_dialog.dart';
import '../widgets/quick_add_dialog.dart';
import '../widgets/sliding_glass_pill_bar.dart';
import '../widgets/app_keyboard/app_keyboard.dart';
import '../widgets/smooth_animated_indexed_stack.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _currentIndex = 0;
  bool _isFabOpen = false;
  AppLifecycleListener? _lifecycleListener;

  final List<Widget> _pages = [
    const HomeScreen(),
    const ReportsScreen(),
    const SettingsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      _lifecycleListener = AppLifecycleListener(
        onExitRequested: () async {
          final shouldExit = await _showExitDialog(context);
          return shouldExit ? AppExitResponse.exit : AppExitResponse.cancel;
        },
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        showLegacyMigrationPromptIfNeeded(context);
      }
    });
  }

  @override
  void dispose() {
    _lifecycleListener?.dispose();
    super.dispose();
  }

  Future<bool> _showExitDialog(BuildContext context) async {
    final shouldBackup = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: const Text('Backup Before Exit', style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text('Do you want to back up your latest data before closing the application?\n\nBacking up now helps keep your Google Drive backup up to date.'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null), // Cancel
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, false), // Exit Without Backup
            child: const Text('Exit Without Backup', style: TextStyle(color: AppColors.error)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true), // Backup & Exit
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Backup & Exit', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (shouldBackup == null) {
      return false; // Cancel, keep app open
    }

    if (shouldBackup == false) {
      return true; // Exit immediately
    }

    // Backup & Exit flow
    if (!context.mounted) return false;
    final backupSuccess = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => ProgressDialog(
        title: 'Backup',
        successMessage: 'Backup',
        errorMessage: 'Backup Failed',
        action: (updateProgress) async {
          await AutoBackupManager().checkAndPerformBackup(
            forceManual: true,
            onProgress: (p) => updateProgress(p, ''),
          );
        },
      ),
    );

    // If backup succeeded, allow exit. Otherwise keep app open (so user sees error).
    return backupSuccess == true;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ValueListenableBuilder<bool>(
      valueListenable: BackupFreshnessService.isReadOnlyMode,
      builder: (context, isReadOnly, _) {
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
            statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
          ),
          child: PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) async {
              if (didPop) return;
              if (_isFabOpen) {
                setState(() => _isFabOpen = false);
                return;
              }
              if (AppKeyboardController.instance.isVisible) {
                AppKeyboardController.instance.hide();
                return;
              }
              if (_currentIndex != 0) {
                setState(() => _currentIndex = 0);
                return;
              }
              final shouldExit = await _showExitDialog(context);
              if (shouldExit) {
                SystemNavigator.pop();
              }
            },
            child: Scaffold(
              backgroundColor: Colors.transparent,
              extendBody: true,
              body: Stack(
                children: [
                  Column(
                    children: [
                      if (isReadOnly) const ReadOnlyBanner(),
                      Expanded(
                        child: SmoothAnimatedIndexedStack(
                          index: _currentIndex,
                          children: _pages,
                        ),
                      ),
                    ],
                  ),
                  // Tap-outside scrim when speed-dial pills are open
                  if (_isFabOpen)
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _isFabOpen = false),
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 180),
                          opacity: _isFabOpen ? 1.0 : 0.0,
                          child: Container(
                            color: Colors.black.withValues(alpha: 0.18),
                          ),
                        ),
                      ),
                    ),
                  // Side '+' speed-dial + 2 spawned pills
                  _buildSideFabSpeedDial(isReadOnly),
                ],
              ),
              bottomNavigationBar: _buildFloatingGlassNavBar(),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFloatingGlassNavBar() {
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, bottomPadding > 0 ? bottomPadding + 6 : 14),
      child: SlidingGlassPillBar(
        height: 62,
        borderRadius: 28,
        blur: 24,
        trackPadding: const EdgeInsets.all(5),
        labelFontSize: 13.0,
        isEmeraldTrack: true,
        selectedIndex: _currentIndex,
        onChanged: (index) {
          if (_isFabOpen) setState(() => _isFabOpen = false);
          if (AppKeyboardController.instance.isVisible) {
            AppKeyboardController.instance.hide();
          }
          setState(() => _currentIndex = index);
        },
        items: const [
          SlidingGlassPillItem(icon: LucideIcons.home, label: 'Home'),
          SlidingGlassPillItem(icon: LucideIcons.barChart3, label: 'Reports'),
          SlidingGlassPillItem(icon: LucideIcons.settings, label: 'Settings'),
        ],
      ),
    );
  }

  Widget _buildSideFabSpeedDial(bool isReadOnly) {
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final double navBottomOffset =
        (bottomPadding > 0 ? bottomPadding + 6.0 : 14.0) + 62.0 + 12.0;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Positioned(
      right: 20,
      bottom: navBottomOffset,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // First Pill: Quick Pay
          _buildSpeedDialPill(
            visible: _isFabOpen,
            delayMs: 35,
            icon: LucideIcons.zap,
            label: 'Quick Pay',
            onTap: () {
              setState(() => _isFabOpen = false);
              showDialog(
                context: context,
                builder: (_) => const QuickAddDialog(),
              );
            },
          ),
          const SizedBox(height: 10),
          // Second Pill: Add Borrower
          _buildSpeedDialPill(
            visible: _isFabOpen,
            delayMs: 0,
            icon: LucideIcons.userPlus,
            label: 'Add Borrower',
            onTap: () {
              setState(() => _isFabOpen = false);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AddBorrowerScreen()),
              );
            },
          ),
          const SizedBox(height: 12),
          // Side Circular Glass '+' button that animates & transforms into 'X'
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.accent.withValues(alpha: isDark ? 0.40 : 0.28),
                  blurRadius: 16,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: ClipOval(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18, tileMode: TileMode.decal),
                child: Material(
                  color: isReadOnly
                      ? (isDark ? Colors.white12 : Colors.grey.shade400)
                      : (_isFabOpen
                          ? (isDark
                              ? AppColors.surfaceDark.withValues(alpha: 0.92)
                              : Colors.white.withValues(alpha: 0.92))
                          : AppColors.accent.withValues(alpha: 0.92)),
                  shape: CircleBorder(
                    side: BorderSide(
                      color: _isFabOpen
                          ? AppColors.accent.withValues(alpha: 0.45)
                          : Colors.white.withValues(alpha: isDark ? 0.26 : 0.55),
                      width: 1.0,
                    ),
                  ),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: isReadOnly
                        ? null
                        : () {
                            HapticFeedback.lightImpact();
                            setState(() => _isFabOpen = !_isFabOpen);
                          },
                    child: Center(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, anim) => RotationTransition(
                          turns: Tween<double>(begin: 0.75, end: 1.0).animate(anim),
                          child: ScaleTransition(scale: anim, child: child),
                        ),
                        child: _isFabOpen
                            ? const Icon(
                                LucideIcons.x,
                                key: ValueKey('fab_close'),
                                color: AppColors.accent,
                                size: 24,
                              )
                            : const Icon(
                                LucideIcons.plus,
                                key: ValueKey('fab_plus'),
                                color: Colors.white,
                                size: 24,
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpeedDialPill({
    required bool visible,
    required int delayMs,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedSlide(
        duration: Duration(milliseconds: 200 + delayMs),
        curve: Curves.easeOutCubic,
        offset: visible ? Offset.zero : const Offset(0, 0.35),
        child: AnimatedOpacity(
          duration: Duration(milliseconds: 170 + delayMs),
          curve: Curves.easeOut,
          opacity: visible ? 1.0 : 0.0,
          child: AnimatedScale(
            duration: Duration(milliseconds: 200 + delayMs),
            curve: Curves.easeOutBack,
            scale: visible ? 1.0 : 0.86,
            alignment: Alignment.centerRight,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: isDark
                        ? Colors.black.withValues(alpha: 0.32)
                        : const Color(0xFF0F172A).withValues(alpha: 0.10),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18, tileMode: TileMode.decal),
                  child: Material(
                    color: isDark
                        ? AppColors.surfaceDark.withValues(alpha: 0.86)
                        : Colors.white.withValues(alpha: 0.88),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                      side: BorderSide(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.16)
                            : Colors.white.withValues(alpha: 0.90),
                        width: 1.0,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: () {
                        HapticFeedback.lightImpact();
                        onTap();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(icon, size: 17, color: AppColors.accent),
                            const SizedBox(width: 9),
                            Text(
                              label,
                              style: AppTypography.label(
                                color: theme.colorScheme.onSurface,
                                fontWeight: FontWeight.w600,
                                fontSize: 13.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}


