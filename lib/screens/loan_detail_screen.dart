import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../models/borrower.dart';
import '../models/loan.dart';
import '../models/payment.dart';
import '../providers/loan_provider.dart';
import '../services/excel_export_service.dart';
import '../utils/actions.dart';
import '../utils/fmt.dart';
import '../utils/app_colors.dart';
import '../utils/app_typography.dart';
import '../widgets/app_ui.dart';
import '../widgets/glass_card.dart';
import '../services/backup_freshness_service.dart';

class LoanDetailScreen extends StatefulWidget {
  final Borrower borrower;
  final Loan loan;

  const LoanDetailScreen({
    super.key,
    required this.borrower,
    required this.loan,
  });

  @override
  State<LoanDetailScreen> createState() => _LoanDetailScreenState();
}

class _LoanDetailScreenState extends State<LoanDetailScreen> {
  late Loan _loan;
  List<Payment> _payments = [];
  double _totalPaid = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loan = widget.loan;
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final provider = context.read<LoanProvider>();
    final payments = await provider.getPayments(widget.loan.id ?? 0);
    final totalPaid = await provider.getTotalPaid(widget.loan.id ?? 0);
    final freshLoan = await provider.getLoanById(widget.loan.id ?? 0);
    if (mounted) {
      setState(() {
        if (freshLoan != null) _loan = freshLoan;
        _payments = payments;
        _totalPaid = totalPaid;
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
      final path = await ExcelExportService.exportLoanReport(
        borrower: widget.borrower,
        loan: widget.loan,
        payments: _payments,
      );
      showOpenFileSnackBar(messenger: messenger, path: path);
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Export failed: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  void _showAddPaymentDialog() {
    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    DateTime selectedDate = DateTime.now();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final accent = AppColors.accentFor(isDark);

        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return GlassModalSheet(
              borderRadius: 28,
              padding: EdgeInsets.fromLTRB(
                20,
                12,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.tertiaryText(isDark)
                              .withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Add Payment',
                            style: AppTypography.screenTitle(
                              color: AppColors.primaryText(isDark),
                            ),
                          ),
                        ),
                        AppStatusBadge(
                          label: widget.borrower.displayBorrowerCode,
                          color: accent,
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: amountCtrl,
                      keyboardType: TextInputType.number,
                      autofocus: true,
                      decoration: const InputDecoration(
                        labelText: 'Amount Paid (₹)',
                        prefixIcon: Icon(LucideIcons.coins, size: 19),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _buildDateTile(
                      icon: LucideIcons.calendar,
                      title: 'Payment Date',
                      subtitle: DateFormat('dd MMMM yyyy').format(selectedDate),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: selectedDate,
                          firstDate: DateTime(2000),
                          lastDate: DateTime.now(),
                          builder: (context, child) => Theme(
                            data: Theme.of(context).copyWith(
                              colorScheme: Theme.of(context)
                                  .colorScheme
                                  .copyWith(
                                    primary: accent,
                                    surface:
                                        Theme.of(context).colorScheme.surface,
                                  ),
                            ),
                            child: child!,
                          ),
                        );
                        if (picked != null) {
                          setModalState(() => selectedDate = picked);
                        }
                      },
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: notesCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Notes (Optional)',
                        prefixIcon: Icon(LucideIcons.stickyNote, size: 19),
                      ),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: () async {
                        final amtStr = amountCtrl.text.trim();
                        final parsed = double.tryParse(amtStr);
                        if (amtStr.isEmpty || parsed == null || parsed <= 0) {
                          return;
                        }
                        final payment = Payment(
                          loanId: widget.loan.id ?? 0,
                          amount: parsed,
                          paymentDate: selectedDate,
                          notes: notesCtrl.text.trim().isEmpty
                              ? null
                              : notesCtrl.text.trim(),
                        );
                        await context.read<LoanProvider>().addPayment(payment);
                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                        }
                        if (mounted) {
                          _loadData();
                        }
                      },
                      child: const Text('Confirm Payment'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildDateTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.insetSurface(isDark),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border(isDark)),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppColors.accentFor(isDark), size: 20),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.secondary(
                      color: AppColors.secondaryText(isDark),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppTypography.borrowerName(
                      color: AppColors.primaryText(isDark),
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              LucideIcons.chevronRight,
              size: 16,
              color: AppColors.secondaryText(isDark),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final loan = _loan;
    final totalDue = loan.totalDue();
    final balance = totalDue - _totalPaid;
    final progress = totalDue > 0 ? (_totalPaid / totalDue).clamp(0.0, 1.0) : 0.0;
    final isClosed = loan.status == 'cleared' || balance <= 0;

    DateTime endPoint;
    if (isClosed) {
      if (_payments.isNotEmpty) {
        final latestPayment = _payments.reduce(
          (a, b) => a.paymentDate.isAfter(b.paymentDate) ? a : b,
        );
        endPoint = latestPayment.paymentDate;
      } else if (loan.endDate != null) {
        endPoint = loan.endDate!;
      } else {
        endPoint = loan.loanDate;
      }
    } else {
      endPoint = DateTime.now();
    }

    final sDate = DateTime(loan.loanDate.year, loan.loanDate.month, loan.loanDate.day);
    final eDate = DateTime(endPoint.year, endPoint.month, endPoint.day);
    final diffDays = eDate.difference(sDate).inDays;
    final days = diffDays < 0 ? 0 : diffDays;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Loan Details'),
        actions: [
          _buildPopupMenu(),
          const SizedBox(width: 4),
        ],
      ),
      body: _loading
          ? const AppLoadingState(message: 'Loading loan details...')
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
                        _buildLoanStatusCard(
                          loan,
                          totalDue,
                          balance,
                          progress,
                          days,
                          isClosed,
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                          child: AppSectionHeader(
                            title: 'Payment History',
                            padding: EdgeInsets.zero,
                            trailing: AppStatusBadge(
                              label: '${_payments.length} ${_payments.length == 1 ? 'entry' : 'entries'}',
                              color: AppColors.accentFor(isDark),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_payments.isEmpty)
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Padding(
                        padding: EdgeInsets.only(bottom: 90),
                        child: AppEmptyState(
                          icon: LucideIcons.checkCircle,
                          title: 'No payments recorded yet',
                          subtitle: 'Tap Add Payment below to record an installment.',
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 104),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (ctx, i) => _buildPaymentCard(_payments[i]),
                          childCount: _payments.length,
                        ),
                      ),
                    ),
                ],
              ),
            ),
      floatingActionButton: ValueListenableBuilder<bool>(
        valueListenable: BackupFreshnessService.isReadOnlyMode,
        builder: (context, isReadOnly, child) {
          if (isReadOnly) return const SizedBox.shrink();
          return child!;
        },
        child: FloatingActionButton.extended(
          backgroundColor: AppColors.accent,
          foregroundColor: Colors.white,
          elevation: 3,
          icon: const Icon(LucideIcons.plus, size: 20),
          label: Text(
            'Add Payment',
            style: AppTypography.label(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          onPressed: _showAddPaymentDialog,
        ),
      ),
    );
  }

  Widget _buildPopupMenu() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ValueListenableBuilder<bool>(
      valueListenable: BackupFreshnessService.isReadOnlyMode,
      builder: (context, isReadOnly, _) {
        return PopupMenuButton<String>(
          tooltip: 'Loan options',
          icon: const Icon(LucideIcons.moreVertical),
          onSelected: (value) {
            if (value == 'download') {
              _exportExcel();
            } else if (value == 'delete') {
              if (isReadOnly) return;
              _confirmDelete(context);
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
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.trash2,
                      size: 18,
                      color: AppColors.errorFor(isDark),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Delete Loan',
                      style: TextStyle(color: AppColors.errorFor(isDark)),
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

  Widget _buildLoanStatusCard(
    Loan loan,
    double totalDue,
    double balance,
    double progress,
    int days,
    bool isClosed,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final statusColor = isClosed
        ? AppColors.successFor(isDark)
        : (loan.status == 'active'
            ? AppColors.infoFor(isDark)
            : AppColors.successFor(isDark));
    final secondaryCol = AppColors.secondaryText(isDark);

    return Container(
      margin: const EdgeInsets.fromLTRB(18, 10, 18, 8),
      child: GlassCard(
        borderRadius: 22,
        blur: 14,
        color: AppColors.cardSurface(isDark),
        border: Border.all(color: AppColors.subtleBorder(isDark)),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppStatusBadge(
                        label: isClosed ? 'CLEARED' : loan.status.toUpperCase(),
                        color: statusColor,
                        fontSize: 11.5,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        isClosed ? 'Fully Paid' : 'Balance Due',
                        style: AppTypography.secondary(
                          color: secondaryCol,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      fmtINR(balance),
                      style: AppTypography.amountHero(
                        color: balance > 0
                            ? AppColors.errorFor(isDark)
                            : AppColors.successFor(isDark),
                        fontSize: 29,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Divider(color: AppColors.subtleBorder(isDark)),
            const SizedBox(height: 16),
            Row(
              children: [
                _miniStat('Principal', fmtINR(loan.loanAmount)),
                _miniStat('Interest', fmtINR(loan.interestAmount)),
                _miniStat('Paid', fmtINR(_totalPaid)),
              ],
            ),
            const SizedBox(height: 20),
            Container(
              height: 8,
              width: double.infinity,
              decoration: BoxDecoration(
                color: AppColors.insetSurface(isDark),
                borderRadius: BorderRadius.circular(999),
              ),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: progress.clamp(0.0, 1.0),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.easeOutCubic,
                  decoration: BoxDecoration(
                    gradient: AppColors.primaryGradient,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    isClosed
                        ? 'Closed in $days ${days == 1 ? 'day' : 'days'}'
                        : 'Active for $days ${days == 1 ? 'day' : 'days'}',
                    style: AppTypography.secondary(
                      color: isClosed
                          ? AppColors.successFor(isDark)
                          : secondaryCol,
                      fontWeight:
                          isClosed ? FontWeight.w600 : FontWeight.w400,
                      fontSize: 12.5,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${(progress * 100).toStringAsFixed(0)}% Complete',
                  style: AppTypography.status(
                    color: AppColors.primaryText(isDark),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniStat(String label, String value) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTypography.secondary(
              color: AppColors.secondaryText(isDark),
              fontSize: 12,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: AppTypography.amountList(
                color: AppColors.primaryText(isDark),
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentCard(Payment p) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = AppColors.accentFor(isDark);
    final secondaryCol = AppColors.secondaryText(isDark);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        blur: 10,
        borderRadius: 18,
        color: AppColors.cardSurface(isDark),
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: isDark ? 0.16 : 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(LucideIcons.arrowDownLeft, color: accent, size: 19),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    fmtINR(p.amount),
                    style: AppTypography.amountList(
                      color: AppColors.primaryText(isDark),
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    DateFormat('dd MMM yyyy').format(p.paymentDate),
                    style: AppTypography.secondary(
                      color: secondaryCol,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (p.notes != null && p.notes!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      p.notes!,
                      style: AppTypography.secondary(
                        color: AppColors.tertiaryText(isDark),
                        fontSize: 12,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: BackupFreshnessService.isReadOnlyMode,
              builder: (context, isReadOnly, _) {
                if (isReadOnly) return const SizedBox.shrink();
                return AppIconAction(
                  icon: LucideIcons.trash2,
                  color: AppColors.errorFor(isDark).withValues(alpha: 0.8),
                  tooltip: 'Delete payment',
                  onPressed: () => _deletePayment(p),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deletePayment(Payment p) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Payment?'),
        content: Text(
          'Remove ${fmtINR(p.amount)} payment from ${DateFormat('dd MMM').format(p.paymentDate)}?',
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
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) {
      await context
          .read<LoanProvider>()
          .deletePayment(p.id ?? 0, widget.loan.id ?? 0);
      _loadData();
    }
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Loan?'),
        content: const Text(
          'Permanently delete this loan and all associated payments?',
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
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm == true && context.mounted) {
      await context.read<LoanProvider>().deleteLoan(widget.loan.id ?? 0);
      if (context.mounted) Navigator.pop(context);
    }
  }
}
