import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../database/db_helper.dart';
import '../models/borrower.dart';
import '../models/loan.dart';
import '../models/payment.dart';
import '../providers/loan_provider.dart';
import '../services/backup_freshness_service.dart';
import '../services/excel_export_service.dart';
import '../utils/actions.dart';
import '../utils/app_colors.dart';
import '../utils/app_typography.dart';
import '../utils/fmt.dart';
import '../widgets/app_ui.dart';
import '../widgets/glass_card.dart';
import 'completed_loans_screen.dart';
import 'date_range_report_screen.dart';
import 'investment_screen.dart';
import 'on_hand_cash_screen.dart';
import 'service_cost_screen.dart';

class ReportSummary {
  final Map<String, dynamic> globalSummary;
  final List<BorrowerReport> reports;
  final double totalInvested;
  final double totalExpenses;
  final double totalServiceCosts;

  ReportSummary({
    required this.globalSummary,
    required this.reports,
    required this.totalInvested,
    required this.totalExpenses,
    required this.totalServiceCosts,
  });
}

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  ReportSummary? _cachedSummary;
  bool _loading = true;
  bool _exporting = false;
  bool _isLoadingReports = false;
  bool _hasError = false;
  String _errorMessage = '';

  Map<String, dynamic>? get _summary => _cachedSummary?.globalSummary;
  List<BorrowerReport> get _reports => _cachedSummary?.reports ?? [];
  double get _totalInvested => _cachedSummary?.totalInvested ?? 0.0;
  double get _totalExpenses => _cachedSummary?.totalExpenses ?? 0.0;
  double get _totalServiceCosts => _cachedSummary?.totalServiceCosts ?? 0.0;

  @override
  void initState() {
    super.initState();
    _loadReports();
    context.read<LoanProvider>().addListener(_onProviderChanged);
  }

  @override
  void dispose() {
    try {
      context.read<LoanProvider>().removeListener(_onProviderChanged);
    } catch (_) {}
    super.dispose();
  }

  void _onProviderChanged() {
    if (mounted) {
      _loadReports(force: true);
    }
  }

  Future<void> _loadReports({bool force = false}) async {
    if (_isLoadingReports) return;
    if (_cachedSummary != null && !force) {
      setState(() {
        _loading = false;
        _hasError = false;
      });
      return;
    }

    setState(() {
      if (_cachedSummary == null) {
        _loading = true;
      }
      _hasError = false;
      _errorMessage = '';
      _isLoadingReports = true;
    });

    try {
      final summary =
          await _calculateSummary().timeout(const Duration(seconds: 10));
      if (mounted) {
        setState(() {
          _cachedSummary = summary;
          _loading = false;
          _isLoadingReports = false;
        });
      }
    } on TimeoutException catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _isLoadingReports = false;
          _hasError = true;
          _errorMessage =
              'Loading took too long. Please verify your database integrity.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _isLoadingReports = false;
          _hasError = true;
          _errorMessage = 'Failed to load reports: $e';
        });
      }
    }
  }

  Future<ReportSummary> _calculateSummary() async {
    final dbHelper = DBHelper();

    final globalSummary = await dbHelper.getGlobalSummary();
    final rawReports = await dbHelper.getReportsBreakdown();
    final totalInvested = await dbHelper.getTotalInvested();
    final totalExpenses = await dbHelper.getTotalExpenses();
    final totalServiceCosts = await dbHelper.getTotalServiceCosts();

    final reports = rawReports.map((map) {
      final borrower = Borrower.fromMap(map);
      return BorrowerReport(
        borrower: borrower,
        totalLoanAmount: (map['total_loan_amount'] as num).toDouble(),
        totalInterest: (map['total_interest_amount'] as num).toDouble(),
        totalDue: (map['total_due'] as num).toDouble(),
        totalPaid: (map['total_paid'] as num).toDouble(),
      );
    }).toList();

    reports.sort((a, b) => b.balance.compareTo(a.balance));

    return ReportSummary(
      globalSummary: globalSummary,
      reports: reports,
      totalInvested: totalInvested,
      totalExpenses: totalExpenses,
      totalServiceCosts: totalServiceCosts,
    );
  }

  Future<void> _onRefresh() async {
    await BackupFreshnessService().checkFreshness();
    await _loadReports(force: true);
  }

  Future<void> _exportOverallExcel() async {
    if (_exporting) return;

    setState(() => _exporting = true);
    final messenger = ScaffoldMessenger.of(context);

    try {
      final provider = context.read<LoanProvider>();
      await provider.loadBorrowers();
      final borrowers = provider.borrowers;
      final loansPerBorrower = <int, List<Loan>>{};
      final paymentsPerLoan = <int, List<Payment>>{};

      for (final borrower in borrowers) {
        final borrowerId = borrower.id;
        if (borrowerId == null) continue;
        final loans = await provider.getLoans(borrowerId);
        loansPerBorrower[borrowerId] = loans;
        for (final loan in loans) {
          final loanId = loan.id;
          if (loanId == null) continue;
          paymentsPerLoan[loanId] = await provider.getPayments(loanId);
        }
      }

      final summary = _cachedSummary?.globalSummary ?? provider.globalSummary;
      final totalInv =
          _cachedSummary?.totalInvested ?? await DBHelper().getTotalInvested();

      final path = await ExcelExportService.exportOverallReport(
        borrowers: borrowers,
        loansPerBorrower: loansPerBorrower,
        paymentsPerLoan: paymentsPerLoan,
        summary: summary,
        totalInvested: totalInv,
        expenses: await DBHelper().getAllExpenses(),
        serviceCosts: await DBHelper().getAllServiceCosts(),
      );

      if (!mounted) return;
      showOpenFileSnackBar(
        messenger: messenger,
        path: path,
      );
      await _loadReports(force: true);
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Export failed: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _pushAndRefresh(Widget screen) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => screen),
    );
    if (mounted) {
      await _loadReports(force: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final textScale = media.textScaler.scale(1.0);
    final horizontalPad = media.size.width < 360 ? 14.0 : 18.0;
    final bottomClearance = media.padding.bottom + 104.0;

    if (_loading) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Column(
          children: [
            _buildHeader(isDark, media, horizontalPad, showExport: false),
            const Expanded(
              child: AppLoadingState(message: 'Loading financial reports...'),
            ),
          ],
        ),
      );
    }

    if (_hasError) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Column(
          children: [
            _buildHeader(isDark, media, horizontalPad, showExport: false),
            Expanded(
              child: AppErrorState(
                title: 'Could not load reports',
                message: _errorMessage,
                onRetry: () => _loadReports(force: true),
              ),
            ),
          ],
        ),
      );
    }

    final totalLoanedEver =
        ((_summary?['totalLoaned'] ?? 0.0) as num).toDouble();
    final totalCollectedEver =
        ((_summary?['totalCollected'] ?? 0.0) as num).toDouble();
    final activeCollected = (_summary?['activePending'] != null
        ? (((_summary?['totalDue'] ?? 0.0) as num).toDouble() -
            ((_summary?['totalPending'] ?? 0.0) as num).toDouble())
        : totalCollectedEver);
    final totalBorrowers = _summary?['totalBorrowers'] ?? 0;
    final totalToRecover =
        _reports.fold<double>(0.0, (sum, r) => sum + r.totalDue);
    final totalPending = ((_summary?['totalPending'] ?? 0.0) as num).toDouble();
    final onHand = context.watch<LoanProvider>().onHand;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: RefreshIndicator(
        onRefresh: _onRefresh,
        color: AppColors.accentFor(isDark),
        backgroundColor: Theme.of(context).colorScheme.surface,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: EdgeInsets.fromLTRB(
            horizontalPad,
            media.padding.top + 8,
            horizontalPad,
            bottomClearance,
          ),
          children: [
            _buildHeaderRow(isDark),
            const SizedBox(height: 14),
            _buildSummaryStrip(isDark, textScale),
            const SizedBox(height: 20),
            _buildCashPosition(onHand, isDark, textScale),
            if (onHand < 0 && _totalInvested > 0) ...[
              const SizedBox(height: 14),
              _buildWarningCard(totalLoanedEver, isDark),
            ],
            const SizedBox(height: 20),
            _buildRecoveryOverviewPanel(
              isDark: isDark,
              textScale: textScale,
              totalToRecover: totalToRecover,
              collected: activeCollected,
              pending: totalPending,
            ),
            const SizedBox(height: 24),
            _buildPortfolioSection(
              isDark: isDark,
              textScale: textScale,
              totalBorrowers: totalBorrowers,
              completedAmount: totalCollectedEver,
            ),
            const SizedBox(height: 24),
            _buildCostsSection(isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(
    bool isDark,
    MediaQueryData media,
    double horizontalPad, {
    required bool showExport,
  }) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPad,
        media.padding.top + 8,
        horizontalPad,
        8,
      ),
      child: _buildHeaderRow(isDark, showExport: showExport),
    );
  }

  Widget _buildHeaderRow(bool isDark, {bool showExport = true}) {
    final accent = AppColors.accentFor(isDark);

    return Row(
      children: [
        Expanded(
          child: Text(
            'Financial reports',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.screenTitle(
              color: AppColors.primaryText(isDark),
            ).copyWith(
              fontSize: 21,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (showExport) ...[
          const SizedBox(width: 10),
          Tooltip(
            message: 'Download Excel',
            child: GlassCard(
              borderRadius: 999,
              blur: 14,
              color: isDark
                  ? AppColors.cardSurface(true)
                  : Colors.white.withValues(alpha: 0.72),
              border: Border.all(
                color: isDark
                    ? AppColors.subtleBorder(true)
                    : Colors.white.withValues(alpha: 0.90),
              ),
              onTap: _loading || _exporting ? null : _exportOverallExcel,
              child: SizedBox(
                width: 44,
                height: 44,
                child: Center(
                  child: _exporting
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: accent,
                          ),
                        )
                      : Icon(
                          LucideIcons.download,
                          size: 19,
                          color: accent,
                        ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSummaryStrip(bool isDark, double textScale) {
    final accent = AppColors.accentFor(isDark);
    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.14)
        : accent.withValues(alpha: 0.16);

    return GlassCard(
      borderRadius: 999,
      blur: 16,
      color: isDark
          ? AppColors.cardSurface(true)
          : Colors.white.withValues(alpha: 0.68),
      border: Border.all(
        color: isDark
            ? AppColors.subtleBorder(true)
            : Colors.white.withValues(alpha: 0.90),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 260 || textScale >= 1.55;

          final leftLabel = Text(
            'Overall summary',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.label(
              color: AppColors.primaryText(isDark),
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          );

          final selectPeriodAction = Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => _pushAndRefresh(const DateRangeReportScreen()),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.calendar, size: 15.5, color: accent),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Select period',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.label(
                          color: accent,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 3),
                    Icon(
                      LucideIcons.chevronRight,
                      size: 15,
                      color: accent,
                    ),
                  ],
                ),
              ),
            ),
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: leftLabel,
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: selectPeriodAction,
                ),
              ],
            );
          }

          return Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: leftLabel,
                ),
              ),
              Container(
                width: 1,
                height: 18,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                color: dividerColor,
              ),
              Flexible(child: selectPeriodAction),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCashPosition(double onHand, bool isDark, double textScale) {
    final accent = AppColors.accentFor(isDark);
    final isPositive = onHand >= 0;
    final valueColor = isPositive ? accent : AppColors.errorFor(isDark);

    final cashTap = Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _pushAndRefresh(const OnHandCashScreen()),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      fmtINR(onHand),
                      maxLines: 1,
                      style: AppTypography.amountHero(
                        color: valueColor,
                        fontSize: 31,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  LucideIcons.chevronRight,
                  size: 18,
                  color: AppColors.secondaryText(isDark),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final investmentsPill = GlassCard(
      borderRadius: 999,
      blur: 14,
      color: isDark
          ? AppColors.cardSurface(true)
          : Colors.white.withValues(alpha: 0.72),
      border: Border.all(
        color: isDark
            ? AppColors.subtleBorder(true)
            : Colors.white.withValues(alpha: 0.90),
      ),
      onTap: () => _pushAndRefresh(const InvestmentScreen()),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Investments',
            style: AppTypography.label(
              color: accent,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 5),
          Icon(
            LucideIcons.arrowUpRight,
            size: 14.5,
            color: accent,
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2),
          child: Text(
            'On hand cash',
            style: AppTypography.secondary(
              color: AppColors.secondaryText(isDark),
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, constraints) {
            final stackVertically =
                constraints.maxWidth < 270 || textScale >= 1.55;
            if (stackVertically) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [cashTap]),
                  const SizedBox(height: 10),
                  investmentsPill,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                cashTap,
                const SizedBox(width: 10),
                investmentsPill,
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildRecoveryOverviewPanel({
    required bool isDark,
    required double textScale,
    required double totalToRecover,
    required double collected,
    required double pending,
  }) {
    final accent = AppColors.accentFor(isDark);
    final collectedColor =
        isDark ? AppColors.accentLight : const Color(0xFF1F6E43);
    final pendingColor =
        isDark ? const Color(0xFFF29B8E) : const Color(0xFFF5A396);
    final safeCollected = collected.clamp(0.0, double.infinity);
    final safePending = pending.clamp(0.0, double.infinity);
    final total = safeCollected + safePending;
    final collectedRatio =
        total > 0 ? (safeCollected / total).clamp(0.0, 1.0) : 0.0;
    final pendingRatio = total > 0 ? (1.0 - collectedRatio) : 0.0;
    final collectedPercent = (collectedRatio * 100).round();

    const sculptedRadius = BorderRadius.only(
      topLeft: Radius.circular(28),
      topRight: Radius.circular(68),
      bottomLeft: Radius.circular(32),
      bottomRight: Radius.circular(28),
    );

    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : accent.withValues(alpha: 0.12);

    Widget buildLegendItem({
      required Color dotColor,
      required String label,
      required double amount,
    }) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.secondary(
                    color: AppColors.secondaryText(isDark),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                fmtINR(amount),
                maxLines: 1,
                style: AppTypography.amountCard(
                  color: AppColors.primaryText(isDark),
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      );
    }

    Widget buildDonut(double size) {
      return TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: 1),
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeOutCubic,
        builder: (context, progress, _) {
          return SizedBox(
            width: size,
            height: size,
            child: CustomPaint(
              painter: _RecoveryDonutPainter(
                collectedRatio: collectedRatio * progress,
                pendingRatio: pendingRatio * progress,
                collectedColor: collectedColor,
                pendingColor: pendingColor,
                trackColor: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : accent.withValues(alpha: 0.08),
              ),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$collectedPercent%',
                          style: AppTypography.amountHero(
                            color: accent,
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Collected',
                          style: AppTypography.secondary(
                            color: AppColors.secondaryText(isDark),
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
        },
      );
    }

    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: sculptedRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: 18,
            sigmaY: 18,
            tileMode: TileMode.decal,
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
            decoration: BoxDecoration(
              borderRadius: sculptedRadius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? [
                        const Color(0xFF1B3028).withValues(alpha: 0.68),
                        const Color(0xFF11201B).withValues(alpha: 0.56),
                      ]
                    : [
                        Colors.white.withValues(alpha: 0.78),
                        const Color(0xFFE7F3EC).withValues(alpha: 0.62),
                      ],
              ),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.16)
                    : Colors.white.withValues(alpha: 0.90),
                width: 1.1,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0F241D)
                      .withValues(alpha: isDark ? 0.20 : 0.045),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Recovery overview',
                  style: AppTypography.sectionHeading(
                    color: AppColors.primaryText(isDark),
                    fontSize: 18.5,
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 2,
                  children: [
                    Text(
                      'To recover',
                      style: AppTypography.secondary(
                        color: AppColors.secondaryText(isDark),
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      fmtINR(totalToRecover),
                      style: AppTypography.amountCard(
                        color: accent,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final stackChart =
                        constraints.maxWidth < 260 || textScale >= 1.5;
                    final chartSize =
                        constraints.maxWidth < 300 ? 126.0 : 144.0;

                    final legend = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        buildLegendItem(
                          dotColor: collectedColor,
                          label: 'Collected',
                          amount: activeAmount(collected),
                        ),
                        const SizedBox(height: 16),
                        buildLegendItem(
                          dotColor: pendingColor,
                          label: 'Pending',
                          amount: activeAmount(pending),
                        ),
                      ],
                    );

                    if (stackChart) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Center(child: buildDonut(chartSize)),
                          const SizedBox(height: 16),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: legend,
                          ),
                        ],
                      );
                    }

                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        buildDonut(chartSize),
                        Container(
                          width: 1,
                          height: 108,
                          margin: const EdgeInsets.symmetric(horizontal: 14),
                          color: dividerColor,
                        ),
                        Expanded(child: legend),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  double activeAmount(double value) => value < 0 ? 0.0 : value;

  Widget _buildPortfolioSection({
    required bool isDark,
    required double textScale,
    required int totalBorrowers,
    required double completedAmount,
  }) {
    final accent = AppColors.accentFor(isDark);
    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : accent.withValues(alpha: 0.14);

    final borrowersColumn = Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Borrowers',
            style: AppTypography.secondary(
              color: AppColors.secondaryText(isDark),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$totalBorrowers',
            style: AppTypography.amountCard(
              color: accent,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );

    final completedColumn = Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _pushAndRefresh(const CompletedLoansScreen()),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Completed loans',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.secondary(
                        color: AppColors.secondaryText(isDark),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        fmtINR(completedAmount),
                        maxLines: 1,
                        style: AppTypography.amountCard(
                          color: accent,
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                LucideIcons.chevronRight,
                size: 17,
                color: AppColors.secondaryText(isDark),
              ),
            ],
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Portfolio',
          style: AppTypography.sectionHeading(
            color: AppColors.primaryText(isDark),
            fontSize: 18,
          ).copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        GlassCard(
          borderRadius: 22,
          blur: 16,
          color: isDark
              ? AppColors.cardSurface(true)
              : Colors.white.withValues(alpha: 0.72),
          border: Border.all(
            color: isDark
                ? AppColors.subtleBorder(true)
                : Colors.white.withValues(alpha: 0.90),
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F241D)
                  .withValues(alpha: isDark ? 0.18 : 0.04),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final stackVertically =
                  constraints.maxWidth < 260 || textScale >= 1.55;
              if (stackVertically) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    borrowersColumn,
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child:
                          Divider(height: 1, thickness: 1, color: dividerColor),
                    ),
                    completedColumn,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(flex: 5, child: borrowersColumn),
                  Container(
                    width: 1,
                    height: 42,
                    margin: const EdgeInsets.symmetric(horizontal: 14),
                    color: dividerColor,
                  ),
                  Expanded(flex: 9, child: completedColumn),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildCostsSection(bool isDark) {
    final accent = AppColors.accentFor(isDark);
    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.10)
        : accent.withValues(alpha: 0.12);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Costs',
          style: AppTypography.sectionHeading(
            color: AppColors.primaryText(isDark),
            fontSize: 18,
          ).copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        GlassCard(
          borderRadius: 22,
          blur: 16,
          color: isDark
              ? AppColors.cardSurface(true)
              : Colors.white.withValues(alpha: 0.72),
          border: Border.all(
            color: isDark
                ? AppColors.subtleBorder(true)
                : Colors.white.withValues(alpha: 0.90),
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F241D)
                  .withValues(alpha: isDark ? 0.18 : 0.04),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildCostLedgerRow(
                isDark: isDark,
                icon: LucideIcons.wallet,
                label: 'Expenses',
                amount: _totalExpenses,
                onTap: () => _pushAndRefresh(
                  const OnHandCashScreen(initialIndex: 0, title: 'Expenses'),
                ),
              ),
              Divider(height: 1, thickness: 1, color: dividerColor),
              _buildCostLedgerRow(
                isDark: isDark,
                icon: LucideIcons.layers,
                label: 'Service cost',
                amount: _totalServiceCosts,
                onTap: () => _pushAndRefresh(const ServiceCostScreen()),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCostLedgerRow({
    required bool isDark,
    required IconData icon,
    required String label,
    required double amount,
    required VoidCallback onTap,
  }) {
    final accent = AppColors.accentFor(isDark);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isDark
                        ? accent.withValues(alpha: 0.16)
                        : const Color(0xFFE1EFE7),
                  ),
                  child: Icon(icon, size: 17, color: accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body(
                      color: AppColors.primaryText(isDark),
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      fmtINR(amount),
                      maxLines: 1,
                      style: AppTypography.amountCard(
                        color: accent,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  LucideIcons.chevronRight,
                  size: 16,
                  color: AppColors.secondaryText(isDark),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWarningCard(double totalLoanedEver, bool isDark) {
    final errCol = AppColors.errorFor(isDark);
    return GlassCard(
      color: errCol.withValues(alpha: isDark ? 0.14 : 0.08),
      padding: const EdgeInsets.all(14),
      borderRadius: 16,
      border: Border.all(color: errCol.withValues(alpha: 0.28)),
      child: Row(
        children: [
          Icon(LucideIcons.alertTriangle, color: errCol, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Over-deployed: You have lent ${fmtINR(totalLoanedEver)} against ${fmtINR(_totalInvested)} invested.',
              style: AppTypography.secondary(
                color: errCol,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecoveryDonutPainter extends CustomPainter {
  final double collectedRatio;
  final double pendingRatio;
  final Color collectedColor;
  final Color pendingColor;
  final Color trackColor;

  const _RecoveryDonutPainter({
    required this.collectedRatio,
    required this.pendingRatio,
    required this.collectedColor,
    required this.pendingColor,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final strokeWidth = size.width * 0.14;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = trackColor;
    canvas.drawCircle(center, radius, trackPaint);

    final total = collectedRatio + pendingRatio;
    if (total <= 0) return;

    const startTop = -math.pi / 2;
    final collectedSweep = 2 * math.pi * collectedRatio;
    final pendingSweep = 2 * math.pi * pendingRatio;

    if (pendingSweep > 0) {
      final pendingPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt
        ..color = pendingColor;
      canvas.drawArc(
        rect,
        startTop + collectedSweep,
        pendingSweep,
        false,
        pendingPaint,
      );
    }

    if (collectedSweep > 0) {
      final collectedPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt
        ..color = collectedColor;
      canvas.drawArc(
        rect,
        startTop,
        collectedSweep,
        false,
        collectedPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_RecoveryDonutPainter oldDelegate) {
    return oldDelegate.collectedRatio != collectedRatio ||
        oldDelegate.pendingRatio != pendingRatio ||
        oldDelegate.collectedColor != collectedColor ||
        oldDelegate.pendingColor != pendingColor ||
        oldDelegate.trackColor != trackColor;
  }
}

class BorrowerReport {
  final Borrower borrower;
  final double totalLoanAmount;
  final double totalInterest;
  final double totalDue;
  final double totalPaid;

  BorrowerReport({
    required this.borrower,
    required this.totalLoanAmount,
    required this.totalInterest,
    required this.totalDue,
    required this.totalPaid,
  });

  double get balance => totalDue - totalPaid;
}
