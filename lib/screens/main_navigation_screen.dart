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
  final GlobalKey<HomeScreenState> _homeKey = GlobalKey<HomeScreenState>();
  late final List<Widget> _pages;

  @override
  void initState() {
    super.initState();
    _pages = [
      HomeScreen(key: _homeKey, handleBackInternally: false),
      const ReportsScreen(),
      const SettingsScreen(),
    ];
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

  void _handleQuickPayTap() {
    setState(() => _isFabOpen = false);
    if (BackupFreshnessService.isReadOnlyMode.value) {
      _showReadOnlyBlockedSnackBar();
      return;
    }
    showDialog(
      context: context,
      builder: (_) => const QuickAddDialog(),
    );
  }

  void _handleAddBorrowerTap() {
    setState(() => _isFabOpen = false);
    if (BackupFreshnessService.isReadOnlyMode.value) {
      _showReadOnlyBlockedSnackBar();
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AddBorrowerScreen()),
    );
  }

  void _showReadOnlyBlockedSnackBar() {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Cannot modify records in Read Only Mode'),
        backgroundColor: AppColors.error,
      ),
    );
  }

  Future<bool> _showExitDialog(BuildContext context) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final shouldBackup = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Text(
          'Backup Before Exit',
          style: AppTypography.sectionHeading(
            color: AppColors.primaryText(isDark),
            fontSize: 18,
          ),
        ),
        content: Text(
          'Do you want to back up your latest data before closing the application?\n\nBacking up now helps keep your Google Drive backup up to date.',
          style: AppTypography.body(color: AppColors.secondaryText(isDark)),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        actionsOverflowButtonSpacing: 8,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            style: TextButton.styleFrom(minimumSize: const Size(64, 44)),
            child: Text(
              'Cancel',
              style: TextStyle(color: AppColors.secondaryText(isDark)),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            style: TextButton.styleFrom(minimumSize: const Size(64, 44)),
            child: Text(
              'Exit Without Backup',
              style: TextStyle(color: AppColors.errorFor(isDark)),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
              minimumSize: const Size(110, 44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Backup & Exit'),
          ),
        ],
      ),
    );

    if (shouldBackup == null) {
      return false;
    }

    if (shouldBackup == false) {
      return true;
    }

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

    return backupSuccess == true;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ValueListenableBuilder<bool>(
      valueListenable: BackupFreshnessService.isReadOnlyMode,
      builder: (context, isReadOnly, _) {
        final effectiveMenuOpen = _isFabOpen && !isReadOnly;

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
              if (_currentIndex == 0 &&
                  (_homeKey.currentState?.closeSearchIfOpen() ?? false)) {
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
                  if (effectiveMenuOpen)
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _isFabOpen = false),
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 180),
                          opacity: effectiveMenuOpen ? 1.0 : 0.0,
                          child: Container(
                            color: Colors.black.withValues(
                              alpha: isDark ? 0.34 : 0.18,
                            ),
                          ),
                        ),
                      ),
                    ),
                  _buildQuickActionMenu(effectiveMenuOpen),
                ],
              ),
              bottomNavigationBar: _buildFloatingGlassNavBar(
                isReadOnly: isReadOnly,
                isMenuOpen: effectiveMenuOpen,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFloatingGlassNavBar({
    required bool isReadOnly,
    required bool isMenuOpen,
  }) {
    final media = MediaQuery.of(context);
    final bottomPadding = media.padding.bottom;
    final width = media.size.width;
    final textScale = media.textScaler.scale(1.0);
    final horizontalMargin = width < 360 ? 14.0 : 18.0;
    final barHeight = 60.0 + ((textScale - 1.0).clamp(0.0, 0.8) * 16.0);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalMargin,
        0,
        horizontalMargin,
        bottomPadding > 0 ? bottomPadding + 6 : 14,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: SlidingGlassPillBar(
              height: 60,
              borderRadius: 30,
              blur: 24,
              trackPadding: const EdgeInsets.all(4),
              labelFontSize: 13.5,
              isEmeraldTrack: false,
              expandActivePill: true,
              showInactiveLabels: false,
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
          ),
          SizedBox(width: width < 360 ? 8 : 10),
          _buildCircularPlusButton(
            size: barHeight,
            isReadOnly: isReadOnly,
            isMenuOpen: isMenuOpen,
          ),
        ],
      ),
    );
  }

  Widget _buildCircularPlusButton({
    required double size,
    required bool isReadOnly,
    required bool isMenuOpen,
  }) {
    final label = isReadOnly
        ? 'Quick actions unavailable in read-only mode'
        : (isMenuOpen ? 'Close quick actions' : 'Open quick actions');

    return Semantics(
      button: true,
      enabled: !isReadOnly,
      label: label,
      child: Tooltip(
        message: isReadOnly
            ? 'Read-only mode'
            : (isMenuOpen ? 'Close quick actions' : 'Quick actions'),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: isReadOnly
                ? LinearGradient(
                    colors: [
                      AppColors.accent.withValues(alpha: 0.42),
                      const Color(0xFF164336).withValues(alpha: 0.46),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : AppColors.heroCardGradient,
            border: Border.all(
              color: Colors.white.withValues(alpha: isReadOnly ? 0.16 : 0.28),
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.accent.withValues(
                  alpha: isReadOnly ? 0.08 : 0.24,
                ),
                blurRadius: 14,
                blurStyle: BlurStyle.outer,
                offset: Offset.zero,
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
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
                  child: isMenuOpen
                      ? const Icon(
                          LucideIcons.x,
                          key: ValueKey('nav_plus_close'),
                          color: Colors.white,
                          size: 22,
                        )
                      : Icon(
                          LucideIcons.plus,
                          key: const ValueKey('nav_plus_open'),
                          color: isReadOnly
                              ? Colors.white.withValues(alpha: 0.55)
                              : Colors.white,
                          size: 24,
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuickActionMenu(bool visible) {
    final media = MediaQuery.of(context);
    final bottomPadding = media.padding.bottom;
    final textScale = media.textScaler.scale(1.0);
    final navHeight = 60.0 + ((textScale - 1.0).clamp(0.0, 0.8) * 16.0);
    final double menuBottomOffset =
        (bottomPadding > 0 ? bottomPadding + 6.0 : 14.0) + navHeight + 12.0;
    final rightOffset = media.size.width < 360 ? 14.0 : 18.0;

    return Positioned(
      right: rightOffset,
      bottom: menuBottomOffset,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          _buildSpeedDialPill(
            visible: visible,
            delayMs: 35,
            icon: LucideIcons.zap,
            label: 'Quick Pay',
            onTap: _handleQuickPayTap,
          ),
          const SizedBox(height: 10),
          _buildSpeedDialPill(
            visible: visible,
            delayMs: 0,
            icon: LucideIcons.userPlus,
            label: 'Add Borrower',
            onTap: _handleAddBorrowerTap,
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
    final maxPillWidth = MediaQuery.sizeOf(context).width - 40.0;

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
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: 48,
                maxWidth: maxPillWidth,
              ),
              child: visible
                  ? Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: isDark
                                ? Colors.black.withValues(alpha: 0.28)
                                : const Color(0xFF0F241D).withValues(alpha: 0.10),
                            blurRadius: 14,
                            blurStyle: BlurStyle.outer,
                            offset: Offset.zero,
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(
                            sigmaX: 18,
                            sigmaY: 18,
                            tileMode: TileMode.decal,
                          ),
                          child: Material(
                            color: isDark
                                ? AppColors.sheetSurface(true)
                                : Colors.white.withValues(alpha: 0.76),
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
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 12,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      icon,
                                      size: 18,
                                      color: AppColors.accentFor(isDark),
                                    ),
                                    const SizedBox(width: 10),
                                    Flexible(
                                      child: Text(
                                        label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.label(
                                          color: AppColors.primaryText(isDark),
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    )
                  : Material(
                      color: Colors.transparent,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        child: Text(label),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
