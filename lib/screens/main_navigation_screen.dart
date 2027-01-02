import 'dart:io';
import 'dart:ui' show AppExitResponse;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../utils/app_colors.dart';
import '../utils/app_typography.dart';
import 'home_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';
import '../services/backup_freshness_service.dart';
import '../widgets/read_only_banner.dart';
import '../services/auto_backup_manager.dart';
import '../widgets/progress_dialog.dart';
import '../widgets/legacy_migration_dialog.dart';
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
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            systemStatusBarContrastEnforced: false,
            statusBarIconBrightness:
                isDark ? Brightness.light : Brightness.dark,
            statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
          ),
          child: PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) async {
              if (didPop) return;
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
              body: Column(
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
              bottomNavigationBar: _buildFloatingGlassNavBar(),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFloatingGlassNavBar() {
    final media = MediaQuery.of(context);
    final horizontalMargin = media.size.width < 360 ? 14.0 : 16.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalMargin,
        0,
        horizontalMargin,
        media.padding.bottom > 0 ? media.padding.bottom + 6 : 14,
      ),
      child: SlidingGlassPillBar(
        height: 60,
        borderRadius: 30,
        blur: 24,
        trackPadding: const EdgeInsets.all(4),
        labelFontSize: 13.5,
        expandActivePill: true,
        showInactiveLabels: false,
        selectedIndex: _currentIndex,
        onChanged: (index) {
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
}
