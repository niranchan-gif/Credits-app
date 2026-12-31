import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../models/borrower.dart';
import '../models/loan.dart';
import '../providers/loan_provider.dart';
import '../utils/actions.dart';
import '../utils/fmt.dart';
import '../utils/app_colors.dart';
import '../utils/app_typography.dart';
import '../widgets/app_ui.dart';
import '../widgets/glass_card.dart';
import 'add_borrower_screen.dart';
import 'add_loan_screen.dart';
import 'loan_detail_screen.dart';
import '../services/excel_export_service.dart';
import '../services/backup_freshness_service.dart';
import '../services/borrower_pdf_service.dart';

class BorrowerLoansScreen extends StatefulWidget {
  final Borrower borrower;
  const BorrowerLoansScreen({super.key, required this.borrower});

  @override
  State<BorrowerLoansScreen> createState() => _BorrowerLoansScreenState();
}

class _BorrowerLoansScreenState extends State<BorrowerLoansScreen> {
  List<Loan> _loans = [];
  Set<int> _paidTodayLoanIds = {};
  bool _loading = true;

  // Native channel for direct WhatsApp sharing (bypasses the share sheet)
  static const _whatsappChannel =
      MethodChannel('com.example.credit/whatsapp_share');

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final provider = context.read<LoanProvider>();
    final loans = await provider.getLoans(widget.borrower.id ?? 0);
    final paidToday = await provider.getLoanIdsPaidToday(widget.borrower.id ?? 0);

    if (mounted) {
      setState(() {
        _loans = loans;
        _paidTodayLoanIds = paidToday;
        _loading = false;
      });
    }
  }

  Future<void> _onRefresh() async {
    await BackupFreshnessService().checkFreshness();
    await _loadData();
  }

  Future<void> _exportExcel() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final provider = context.read<LoanProvider>();
      final loans = await provider.getLoans(widget.borrower.id ?? 0);

      final Map<int, List<dynamic>> paymentsPerLoan = {};
      for (final loan in loans) {
        paymentsPerLoan[loan.id ?? 0] = await provider.getPayments(loan.id ?? 0);
      }

      final path = await ExcelExportService.exportBorrowerReport(
        borrower: widget.borrower,
        loans: loans,
        paymentsPerLoan: Map.from(paymentsPerLoan),
      );

      showOpenFileSnackBar(
        messenger: messenger,
        path: path,
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Export failed: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  static const int _overdueLimitDays = 140;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LoanProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final horizontalPad = media.size.width < 360 ? 14.0 : 16.0;
    final bottomClearance = media.padding.bottom + 94.0;
    final b = provider.borrowers.firstWhere(
      (x) => x.id == widget.borrower.id,
      orElse: () => widget.borrower,
    );

    debugPrint('UI Build: Borrower id=${b.id}, isDummy=${b.isDummy}, code=${b.borrowerCode}');

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      extendBody: true,
      appBar: AppBar(
        centerTitle: false,
        title: const Text('Borrower profile'),
        actions: [
          _buildPopupMenu(b),
          const SizedBox(width: 4),
        ],
      ),
      body: _loading
          ? const AppLoadingState(message: 'Loading borrower profile...')
          : RefreshIndicator(
              onRefresh: _onRefresh,
              color: AppColors.accentFor(isDark),
              backgroundColor: Theme.of(context).colorScheme.surface,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildBorrowerInfoCard(b, horizontalPad: horizontalPad),
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            horizontalPad + 2,
                            14,
                            horizontalPad + 2,
                            12,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Loan history',
                                  style: AppTypography.screenTitle(
                                    color: AppColors.primaryText(isDark),
                                  ).copyWith(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                '${_loans.length} ${_loans.length == 1 ? 'loan' : 'loans'}',
                                style: AppTypography.secondary(
                                  color: AppColors.secondaryText(isDark),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                ).copyWith(
                                  fontFeatures: AppTypography.tabularFeatures,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_loans.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Padding(
                        padding: EdgeInsets.only(bottom: bottomClearance),
                        child: AppEmptyState(
                          icon: LucideIcons.coins,
                          title: 'No loans yet',
                          subtitle: b.isDummy
                              ? 'Restore this borrower to active to create a new loan.'
                              : 'Tap Start new loan below to record a loan.',
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPad,
                        0,
                        horizontalPad,
                        bottomClearance,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (ctx, i) => _buildLoanTimelineCard(_loans[i], i),
                          childCount: _loans.length,
                        ),
                      ),
                    ),
                ],
              ),
            ),
      bottomNavigationBar: ValueListenableBuilder<bool>(
        valueListenable: BackupFreshnessService.isReadOnlyMode,
        builder: (context, isReadOnly, _) {
          if (isReadOnly || b.isDummy) return const SizedBox.shrink();
          return Padding(
            padding: EdgeInsets.fromLTRB(
              horizontalPad + 2,
              0,
              horizontalPad + 2,
              media.padding.bottom > 0 ? media.padding.bottom + 10 : 16,
            ),
            child: Container(
              constraints: const BoxConstraints(minHeight: 54),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: AppColors.heroCardGradient,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.accent.withValues(alpha: 0.24),
                    blurRadius: 14,
                    blurStyle: BlurStyle.outer,
                    offset: Offset.zero,
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => AddLoanScreen(borrower: b),
                      ),
                    );
                    _loadData();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          LucideIcons.plus,
                          size: 20,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Start new loan',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.label(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPopupMenu(Borrower b) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ValueListenableBuilder<bool>(
      valueListenable: BackupFreshnessService.isReadOnlyMode,
      builder: (context, isReadOnly, _) {
        return PopupMenuButton<String>(
          tooltip: 'Borrower options',
          icon: const Icon(LucideIcons.moreVertical),
          onSelected: (value) async {
            debugPrint('UI: Menu selected = $value, isDummy = ${b.isDummy}');
            if (value == 'download') {
              _exportExcel();
            } else if (value == 'edit') {
              if (isReadOnly) return;
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => AddBorrowerScreen(borrower: b),
                ),
              );
              _loadData();
            } else if (value == 'delete') {
              if (isReadOnly) return;
              _confirmMoveToInactive(context);
            } else if (value == 'restore') {
              if (isReadOnly) return;
              _confirmRestore(context);
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(
              value: 'download',
              child: Row(
                children: [
                  Icon(LucideIcons.download, size: 18),
                  SizedBox(width: 12),
                  Text('Download Report'),
                ],
              ),
            ),
            if (!isReadOnly) ...[
              const PopupMenuItem(
                value: 'edit',
                child: Row(
                  children: [
                    Icon(LucideIcons.edit, size: 18),
                    SizedBox(width: 12),
                    Text('Edit Borrower'),
                  ],
                ),
              ),
              const PopupMenuDivider(),
            ],
            if (!isReadOnly && !b.isDummy) ...[
              PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.archive,
                      size: 18,
                      color: AppColors.errorFor(isDark),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Move to Inactive',
                      style: TextStyle(color: AppColors.errorFor(isDark)),
                    ),
                  ],
                ),
              ),
            ],
            if (!isReadOnly && b.isDummy) ...[
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'restore',
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.refreshCcw,
                      size: 18,
                      color: AppColors.successFor(isDark),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Move to Active',
                      style: TextStyle(color: AppColors.successFor(isDark)),
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Future<void> _shareStatement(Borrower b) async {
    final messenger = ScaffoldMessenger.of(context);
    if (b.phone.trim().isEmpty) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Phone number not available'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final provider = context.read<LoanProvider>();
    final allBorrowerLoans = await provider.getLoans(b.id ?? 0);

    if (!mounted) return;
    if (allBorrowerLoans.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('No loans available to share.')),
      );
      return;
    }

    List<Loan>? targetLoans = allBorrowerLoans;

    if (allBorrowerLoans.length > 1) {
      targetLoans = await showDialog<List<Loan>>(
        context: context,
        builder: (BuildContext context) {
          return AlertDialog(
            title: const Text(
              'Select Loan to Share',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            backgroundColor: Theme.of(context).colorScheme.surface,
            content: SizedBox(
              width: double.maxFinite,
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: allBorrowerLoans.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return ListTile(
                      leading: const Icon(LucideIcons.copy, color: AppColors.accent),
                      title: const Text(
                        'All Loans (Combined)',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      onTap: () => Navigator.of(context).pop(allBorrowerLoans),
                    );
                  }
                  final loan = allBorrowerLoans[index - 1];
                  final dateStr = DateFormat('dd MMM yyyy').format(loan.loanDate);
                  return ListTile(
                    leading: const Icon(LucideIcons.fileText, color: AppColors.accent),
                    title: Text('Loan - $dateStr'),
                    subtitle: Text('Amount: ${fmtINR(loan.loanAmount)}'),
                    onTap: () => Navigator.of(context).pop([loan]),
                  );
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(null),
                child: const Text('Cancel'),
              ),
            ],
          );
        },
      );

      if (targetLoans == null) return;
    }

    double loanAmount = 0.0;
    double totalPaid = 0.0;
    final List<Map<String, dynamic>> allPayments = [];

    for (final loan in targetLoans) {
      loanAmount += loan.totalDue();
      final payments = await provider.getPayments(loan.id ?? 0);
      for (final p in payments) {
        totalPaid += p.amount;
        allPayments.add({
          'date': p.paymentDate,
          'amount': p.amount,
        });
      }
    }

    allPayments.sort(
      (a, b) => (a['date'] as DateTime).compareTo(b['date'] as DateTime),
    );

    double balanceToPay = 0.0;
    if (targetLoans.length == 1) {
      balanceToPay = (loanAmount - totalPaid);
    } else {
      balanceToPay =
          (b.totalBalance as num?)?.toDouble() ?? (loanAmount - totalPaid);
    }

    if (balanceToPay < 0) balanceToPay = 0.0;

    try {
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Generating PDF report...')),
      );

      final pdfBytes = await BorrowerPdfService.generate(
        context: context,
        borrower: b,
        totalPaid: totalPaid,
        balanceToPay: balanceToPay,
        allPayments: allPayments,
      );

      messenger.hideCurrentSnackBar();

      final tempDir = await getTemporaryDirectory();
      final filePath = '${tempDir.path}${Platform.pathSeparator}Report.pdf';
      final file = File(filePath);
      await file.writeAsBytes(pdfBytes);

      String digits = b.phone.replaceAll(RegExp(r'\D'), '');
      if (digits.length == 10) {
        digits = '91$digits';
      }

      if (Platform.isAndroid) {
        bool nativeSuccess = false;
        try {
          await _whatsappChannel.invokeMethod('shareToWhatsApp', {
            'filePath': filePath,
            'phone': digits,
            'text': '',
          });
          nativeSuccess = true;
        } on PlatformException catch (_) {
          nativeSuccess = false;
        }

        if (!nativeSuccess) {
          await SharePlus.instance.share(
            ShareParams(
              files: [XFile(filePath, mimeType: 'application/pdf')],
              text: '',
              subject: 'கடன் அறிக்கை - ${b.name}',
            ),
          );
        }
      } else if (Platform.isIOS) {
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(filePath, mimeType: 'application/pdf')],
            text: '',
            subject: 'கடன் அறிக்கை - ${b.name}',
          ),
        );
      } else {
        final webUrl = 'https://web.whatsapp.com/send?phone=$digits';
        final uri = Uri.parse(webUrl);
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        } else {
          final fallbackUri = Uri.parse('https://wa.me/$digits');
          await launchUrl(fallbackUri, mode: LaunchMode.externalApplication);
        }
        if (Platform.isWindows) {
          try {
            await Process.run('powershell.exe', [
              '-NoProfile',
              '-Command',
              "Set-Clipboard -Path '$filePath'",
            ]);
          } catch (_) {}
          messenger.showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppColors.accent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              content: const Text(
                'WhatsApp Web opened! Press Ctrl + V in the chat to attach & send the PDF.',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              duration: const Duration(seconds: 5),
            ),
          );
        }
      }
    } catch (e) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text('Failed to generate PDF: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Widget _buildBorrowerInfoCard(
    Borrower b, {
    required double horizontalPad,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentCol = AppColors.accentFor(isDark);
    final secondaryCol = AppColors.secondaryText(isDark);
    final errCol = isDark ? AppColors.errorDark : const Color(0xFFD1433A);
    final isOverdue = b.overdueStatus == 'OVERDUE';
    final int days = b.loanAgeDays < 0 ? 0 : b.loanAgeDays;
    final int daysPast = days > _overdueLimitDays ? days - _overdueLimitDays : 0;
    final rawCode = b.displayBorrowerCode.trim();
    final formattedCode = rawCode.startsWith('#') ? rawCode : '#$rawCode';
    final addrText = (b.address ?? '').trim();
    final phoneText = b.phone.trim();
    final hasPhone = phoneText.isNotEmpty;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    final statusLabel =
        b.isDummy ? 'Inactive' : (isOverdue ? 'Overdue' : 'Active');
    final statusColor = b.isDummy
        ? secondaryCol
        : (isOverdue ? errCol : AppColors.successFor(isDark));
    final statusBg = b.isDummy
        ? secondaryCol.withValues(alpha: 0.12)
        : (isOverdue
            ? const Color(0xFFFDECE9)
            : const Color(0xFFE5F4EC));

    Widget buildLeftInfoColumn() {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Hero(
            tag: 'borrower_name_${b.id}',
            child: Material(
              color: Colors.transparent,
              child: Text(
                b.name,
                style: AppTypography.screenTitle(
                  color: AppColors.primaryText(isDark),
                ).copyWith(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          if (addrText.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    LucideIcons.mapPin,
                    color: AppColors.primaryText(isDark),
                    size: 13.5,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    addrText,
                    style: AppTypography.body(
                      color: secondaryCol,
                      fontSize: 13.5,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 4),
          Text(
            hasPhone ? phoneText : 'No phone number',
            style: AppTypography.body(
              color: secondaryCol,
              fontSize: 13.5,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 14),
          Text(
            'Loan age',
            style: AppTypography.secondary(
              color: secondaryCol,
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 5),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: isDark ? statusColor.withValues(alpha: 0.18) : statusBg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: statusColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    statusLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.status(
                      color: statusColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (daysPast > 0) ...[
            const SizedBox(height: 6),
            Text(
              '$daysPast ${daysPast == 1 ? 'day' : 'days'} past $_overdueLimitDays-day limit',
              style: AppTypography.secondary(
                color: secondaryCol,
                fontSize: 12,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ] else if (isOverdue) ...[
            const SizedBox(height: 6),
            Text(
              'Exceeded $_overdueLimitDays-day limit',
              style: AppTypography.secondary(
                color: secondaryCol,
                fontSize: 12,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      );
    }

    return Container(
      margin: EdgeInsets.fromLTRB(horizontalPad, 8, horizontalPad, 8),
      child: GlassCard(
        borderRadius: 24,
        blur: 16,
        color: isDark
            ? AppColors.cardSurface(true)
            : Colors.white.withValues(alpha: 0.72),
        border: Border.all(
          color: isDark
              ? AppColors.subtleBorder(true)
              : Colors.white.withValues(alpha: 0.88),
          width: 1.0,
        ),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top bar: #code pill + share/call circle actions
            Row(
              children: [
                Hero(
                  tag: 'borrower_code_${b.id}',
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? accentCol.withValues(alpha: 0.18)
                          : const Color(0xFFE3F1EA),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: Text(
                        formattedCode,
                        style: AppTypography.amountList(
                          color: accentCol,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                _QuickCircleAction(
                  tooltip: 'Send Full Statement',
                  icon: LucideIcons.share2,
                  color: accentCol,
                  fillColor: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : const Color(0xFFEDF3F0),
                  onPressed: () => _shareStatement(b),
                ),
                const SizedBox(width: 6),
                _QuickCircleAction(
                  tooltip: 'Call Borrower',
                  icon: LucideIcons.phone,
                  color: hasPhone
                      ? accentCol
                      : secondaryCol.withValues(alpha: 0.65),
                  fillColor: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : const Color(0xFFEDF3F0),
                  onPressed: () => openPhoneDialer(
                    b.phone,
                    messenger: ScaffoldMessenger.of(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Split profile details + circular dynamic loan-age indicator
            LayoutBuilder(
              builder: (context, constraints) {
                final stackVertically =
                    textScale >= 1.45 || constraints.maxWidth < 245;
                final ringSize = constraints.maxWidth < 310 ? 96.0 : 108.0;

                if (stackVertically) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      buildLeftInfoColumn(),
                      const SizedBox(height: 14),
                      Center(
                        child: _LoanAgeRing(
                          days: days,
                          limitDays: _overdueLimitDays,
                          size: ringSize,
                        ),
                      ),
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: buildLeftInfoColumn()),
                    Container(
                      width: 1,
                      height: 98,
                      margin: const EdgeInsets.symmetric(horizontal: 12),
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.12)
                          : const Color(0xFFDCE5DF),
                    ),
                    _LoanAgeRing(
                      days: days,
                      limitDays: _overdueLimitDays,
                      size: ringSize,
                    ),
                  ],
                );
              },
            ),

            if (b.notes != null && b.notes!.trim().isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: AppColors.insetSurface(isDark),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        LucideIcons.stickyNote,
                        size: 13.5,
                        color: secondaryCol,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        b.notes!.trim(),
                        style: AppTypography.secondary(
                          color: secondaryCol,
                          fontSize: 12.5,
                        ).copyWith(fontStyle: FontStyle.italic),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLoanTimelineCard(Loan loan, int index) {
    final isActive = loan.status == 'active';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryCol = AppColors.secondaryText(isDark);
    final nodeColor =
        isActive ? const Color(0xFF2878B5) : const Color(0xFF2B8A56);
    final statusBg =
        isActive ? const Color(0xFFE7F2FA) : const Color(0xFFE6F4EC);
    final isFirst = index == 0;
    final isLast = index == _loans.length - 1;
    final lineColor = isDark
        ? Colors.white.withValues(alpha: 0.18)
        : const Color(0xFFCBD7D0);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    final durationText = isActive
        ? '${loan.durationDays} ${loan.durationDays == 1 ? 'day' : 'days'} active'
        : 'Closed in ${loan.durationDays} ${loan.durationDays == 1 ? 'day' : 'days'}';
    final targetText = (isActive &&
            loan.installmentDays != null &&
            loan.installmentDays! > 0)
        ? '  •  Target ${loan.installmentDays} ${loan.installmentDays == 1 ? 'day' : 'days'}'
        : '';
    final endLine = loan.endDate != null
        ? (isActive
            ? 'Ends ${DateFormat('dd MMM').format(loan.endDate!)}'
            : 'Ended ${DateFormat('dd MMM').format(loan.endDate!)}')
        : null;

    return Stack(
      children: [
        if (!isFirst)
          Positioned(
            left: 8.3,
            top: 0,
            height: 21,
            width: 1.4,
            child: ColoredBox(color: lineColor),
          ),
        if (!isLast)
          Positioned(
            left: 8.3,
            top: 30,
            bottom: 0,
            width: 1.4,
            child: ColoredBox(color: lineColor),
          ),
        Positioned(
          left: 4.5,
          top: 21,
          child: Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: nodeColor,
              shape: BoxShape.circle,
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(left: 22, bottom: isLast ? 0 : 12),
          child: GlassCard(
            blur: 12,
            borderRadius: 20,
            color: isDark
                ? AppColors.cardSurface(true)
                : Colors.white.withValues(alpha: 0.74),
            border: Border.all(
              color: isDark
                  ? AppColors.subtleBorder(true)
                  : Colors.white.withValues(alpha: 0.88),
              width: 1.0,
            ),
            padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      LoanDetailScreen(borrower: widget.borrower, loan: loan),
                ),
              );
              _loadData();
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top: Date + Status Pill + Paid indicator + Chevron
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Text(
                            DateFormat('dd MMM yyyy').format(loan.loanDate),
                            style: AppTypography.borrowerName(
                              color: AppColors.primaryText(isDark),
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? nodeColor.withValues(alpha: 0.18)
                                  : statusBg,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 5.5,
                                  height: 5.5,
                                  decoration: BoxDecoration(
                                    color: nodeColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  isActive ? 'ACTIVE' : 'CLEARED',
                                  style: AppTypography.status(
                                    color: nodeColor,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_paidTodayLoanIds.contains(loan.id))
                            Tooltip(
                              message: 'Paid today',
                              child: Icon(
                                LucideIcons.checkCircle2,
                                color: AppColors.successFor(isDark),
                                size: 16,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      LucideIcons.chevronRight,
                      size: 18,
                      color: AppColors.accentFor(isDark),
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                // Duration & target/end metadata
                Text(
                  '$durationText$targetText',
                  style: AppTypography.secondary(
                    color: secondaryCol,
                    fontSize: 12.5,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (endLine != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    endLine,
                    style: AppTypography.secondary(
                      color: secondaryCol,
                      fontSize: 12.5,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 12),

                // Bottom Financial Summary Row with highlighted Total Due glass pill
                LayoutBuilder(
                  builder: (context, constraints) {
                    final totalDueBox = Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppColors.accentLight.withValues(alpha: 0.14)
                            : const Color(0xFFE7F2EC),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Total due',
                            style: AppTypography.secondary(
                              color: secondaryCol,
                              fontSize: 11.5,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              fmtINR(loan.totalDue()),
                              style: AppTypography.amountCard(
                                color: AppColors.accentFor(isDark),
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );

                    final principalInterestRow = Row(
                      children: [
                        Expanded(
                          child: _statCol(
                            'Principal',
                            fmtINR(loan.loanAmount),
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 30,
                          margin: const EdgeInsets.symmetric(horizontal: 10),
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.12)
                              : const Color(0xFFDCE5DF),
                        ),
                        Expanded(
                          child: _statCol(
                            'Interest',
                            fmtINR(loan.interestAmount),
                          ),
                        ),
                      ],
                    );

                    if (textScale >= 1.4 && constraints.maxWidth < 255) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          principalInterestRow,
                          const SizedBox(height: 10),
                          totalDueBox,
                        ],
                      );
                    }

                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          flex: 10,
                          child: principalInterestRow,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 6,
                          child: totalDueBox,
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _statCol(String label, String value) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.secondary(
            color: AppColors.secondaryText(isDark),
            fontSize: 11.5,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: AppTypography.amountCard(
              color: AppColors.primaryText(isDark),
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmMoveToInactive(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Move to Inactive?'),
        content: const Text(
          'This borrower will be hidden from the active list.\nAll loans, payments, and history will remain safely stored.\nYou can restore this borrower later.',
        ),
        actionsOverflowButtonSpacing: 8,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              minimumSize: const Size(100, 44),
            ),
            child: const Text('Move'),
          ),
        ],
      ),
    );
    if (confirm == true && context.mounted) {
      debugPrint('UI: Moving to inactive. ID=${widget.borrower.id}, Code=${widget.borrower.borrowerCode}');
      await context.read<LoanProvider>().moveToDummy(widget.borrower.id ?? 0);
      debugPrint('UI: Provider reload complete');
      if (mounted) _loadData();
    }
  }

  Future<void> _confirmRestore(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Move to Active?'),
        content: const Text(
          'This borrower will be restored to the active borrower list.\nAll existing loans and history will remain unchanged.',
        ),
        actionsOverflowButtonSpacing: 8,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.success,
              minimumSize: const Size(100, 44),
            ),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (confirm == true && context.mounted) {
      debugPrint('UI: Restoring to active. ID=${widget.borrower.id}, Code=${widget.borrower.borrowerCode}');
      await context.read<LoanProvider>().moveToActive(widget.borrower.id ?? 0);
      debugPrint('UI: Provider reload complete');
      if (mounted) _loadData();
    }
  }
}

class _LoanAgeRing extends StatelessWidget {
  final int days;
  final int limitDays;
  final double size;

  const _LoanAgeRing({
    required this.days,
    required this.limitDays,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final numberColor = isDark ? AppColors.textPrimaryDark : const Color(0xFF143B2E);
    final labelColor = AppColors.secondaryText(isDark);

    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _LoanAgeRingPainter(
          days: days,
          limitDays: limitDays,
          isDark: isDark,
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$days',
                    style: AppTypography.amountCard(
                      color: numberColor,
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    days == 1 ? 'day' : 'days',
                    style: AppTypography.secondary(
                      color: labelColor,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LoanAgeRingPainter extends CustomPainter {
  final int days;
  final int limitDays;
  final bool isDark;

  const _LoanAgeRingPainter({
    required this.days,
    required this.limitDays,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const strokeWidth = 7.5;
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    if (radius <= 0) return;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackColor = isDark
        ? Colors.white.withValues(alpha: 0.10)
        : const Color(0xFFE5EDE8);
    final greenColor = isDark
        ? AppColors.accentLight.withValues(alpha: 0.65)
        : const Color(0xFF96C7A6);
    final redColor = isDark
        ? AppColors.errorDark.withValues(alpha: 0.80)
        : const Color(0xFFEE8E84);

    // Subtle background ring track
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    if (days <= 0) return;

    const startTop = -math.pi / 2;
    const fullCircle = 2 * math.pi;

    if (days <= limitDays) {
      final sweep = (days / limitDays).clamp(0.0, 1.0) * fullCircle;
      if (sweep > 0.01) {
        final greenPaint = Paint()
          ..color = greenColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.round;
        canvas.drawArc(rect, startTop, sweep, false, greenPaint);
      }
      return;
    }

    // Dynamic split: red for overdue portion beyond limit, muted green for within-limit portion
    final overdueDays = days - limitDays;
    final overdueSweep = (overdueDays / days).clamp(0.0, 1.0) * fullCircle;
    final withinSweep = (limitDays / days).clamp(0.0, 1.0) * fullCircle;

    final greenPaint = Paint()
      ..color = greenColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    final redPaint = Paint()
      ..color = redColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    // Draw muted green around from end of overdue back to top
    if (withinSweep > 0.02) {
      canvas.drawArc(
        rect,
        startTop + overdueSweep,
        withinSweep,
        false,
        greenPaint,
      );
    }
    // Draw soft red starting at 12 o'clock clockwise for overdue portion
    if (overdueSweep > 0.02) {
      canvas.drawArc(
        rect,
        startTop,
        overdueSweep,
        false,
        redPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_LoanAgeRingPainter old) =>
      old.days != days || old.limitDays != limitDays || old.isDark != isDark;
}

class _QuickCircleAction extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final Color color;
  final Color fillColor;
  final VoidCallback onPressed;

  const _QuickCircleAction({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.fillColor,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: fillColor,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 17),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
