import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../services/backup_freshness_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_typography.dart';

class ReadOnlyBanner extends StatefulWidget {
  const ReadOnlyBanner({super.key});

  @override
  State<ReadOnlyBanner> createState() => _ReadOnlyBannerState();
}

class _ReadOnlyBannerState extends State<ReadOnlyBanner> {
  bool _isLoading = false;

  Future<void> _handleRetry() async {
    setState(() => _isLoading = true);
    try {
      await BackupFreshnessService().checkFreshness();
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accentColor = AppColors.warningFor(isDark);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF2B2114) : const Color(0xFFFFF6EB),
        border: Border(
          bottom: BorderSide(
            color: accentColor.withValues(alpha: isDark ? 0.35 : 0.28),
            width: 1,
          ),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            Icon(
              LucideIcons.wifiOff,
              color: accentColor,
              size: 17,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Read-only mode · Internet required',
                style: AppTypography.label(
                  color: accentColor,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            _isLoading
                ? Padding(
                    padding: const EdgeInsets.all(10),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: accentColor,
                      ),
                    ),
                  )
                : TextButton(
                    onPressed: _handleRetry,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      minimumSize: const Size(48, 40),
                      foregroundColor: accentColor,
                    ),
                    child: const Text('Retry'),
                  ),
          ],
        ),
      ),
    );
  }
}
