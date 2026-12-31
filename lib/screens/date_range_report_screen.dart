import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/db_helper.dart';
import '../providers/loan_provider.dart';
import '../services/excel_export_service.dart';
import '../utils/actions.dart';
import '../utils/app_colors.dart';
import '../utils/app_typography.dart';
import '../utils/date_parser.dart';
import '../utils/fmt.dart';
import '../widgets/app_ui.dart';
import '../widgets/glass_card.dart';
import '../widgets/sliding_glass_pill_bar.dart';

enum DateRangeSortOrder {
  userInputAsc,
  userInputDesc,
  dateAsc,
  dateDesc,
  borrowerCode,
}

extension DateRangeSortOrderExt on DateRangeSortOrder {
  String get label {
    switch (this) {
      case DateRangeSortOrder.userInputAsc:
        return 'Input Order (As Entered)';
      case DateRangeSortOrder.userInputDesc:
        return 'Input Order (Latest First)';
      case DateRangeSortOrder.dateAsc:
        return 'Date (Oldest to Newest)';
      case DateRangeSortOrder.dateDesc:
        return 'Date (Newest to Oldest)';
      case DateRangeSortOrder.borrowerCode:
        return 'Borrower Code';
    }
  }

  String get shortLabel {
    switch (this) {
      case DateRangeSortOrder.userInputAsc:
        return 'As Entered';
      case DateRangeSortOrder.userInputDesc:
        return 'Latest First';
      case DateRangeSortOrder.dateAsc:
        return 'Oldest First';
      case DateRangeSortOrder.dateDesc:
        return 'Newest First';
      case DateRangeSortOrder.borrowerCode:
        return 'Code';
    }
  }

  String get description {
    switch (this) {
      case DateRangeSortOrder.userInputAsc:
        return 'Chronological order in which entries were inputted';
      case DateRangeSortOrder.userInputDesc:
        return 'Most recently inputted entries first';
      case DateRangeSortOrder.dateAsc:
        return 'Ordered from start of date range to end';
      case DateRangeSortOrder.dateDesc:
        return 'Ordered from end of date range to start';
      case DateRangeSortOrder.borrowerCode:
        return 'Ordered numerically by borrower code';
    }
  }

  IconData get icon {
    switch (this) {
      case DateRangeSortOrder.userInputAsc:
        return LucideIcons.history;
      case DateRangeSortOrder.userInputDesc:
        return LucideIcons.clock;
      case DateRangeSortOrder.dateAsc:
        return LucideIcons.calendar;
      case DateRangeSortOrder.dateDesc:
        return LucideIcons.calendar;
      case DateRangeSortOrder.borrowerCode:
        return LucideIcons.hash;
    }
  }
}

class DateRangeReportScreen extends StatefulWidget {
  const DateRangeReportScreen({super.key});

  @override
  State<DateRangeReportScreen> createState() => _DateRangeReportScreenState();
}

class _DateRangeReportScreenState extends State<DateRangeReportScreen> {
  DateTimeRange? _selectedRange;
  bool _loading = false;
  bool _exporting = false;
  DateRangeSortOrder _sortOrder = DateRangeSortOrder.userInputAsc;

  double _totalLent = 0.0;
  double _totalCollected = 0.0;
  double _totalExpenses = 0.0;
  double _totalServiceCosts = 0.0;
  List<Map<String, dynamic>> _transactions = [];
  List<Map<String, dynamic>> _newBorrowers = [];
  List<Map<String, dynamic>> _closedLoans = [];

  int _selectedTab = 0;
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: 0);
    _loadSavedSortOrder();

    final now = DateTime.now();
    _selectedRange = DateTimeRange(
      start: now.subtract(const Duration(days: 30)),
      end: now,
    );
    _loadReport();
  }

  Future<void> _loadSavedSortOrder() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('date_range_sort_order');
      if (saved != null) {
        final match =
            DateRangeSortOrder.values.cast<DateRangeSortOrder?>().firstWhere(
                  (e) => e?.name == saved,
                  orElse: () => null,
                );
        if (match != null && mounted) {
          setState(() {
            _sortOrder = match;
          });
          _applySort();
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _applySort() {
    int getEffectiveCreatedAt(Map<String, dynamic> tx) {
      final c = tx['created_at'];
      if (c is int && c > 0) return c;
      if (c is num && c > 0) return c.toInt();
      return DateParser.safeParse(tx['date']).millisecondsSinceEpoch;
    }

    int getEffectiveId(Map<String, dynamic> tx) {
      final id = tx['id'];
      if (id is int) return id;
      if (id is num) return id.toInt();
      return 0;
    }

    DateTime getEffectiveDate(Map<String, dynamic> tx) {
      return DateParser.safeParse(tx['date']);
    }

    int parseCode(dynamic code) {
      if (code == null) return 999999;
      final str = code.toString().split('_del_').first.trim();
      return int.tryParse(str) ?? 999999;
    }

    setState(() {
      switch (_sortOrder) {
        case DateRangeSortOrder.userInputAsc:
          _transactions.sort((a, b) {
            final cmp =
                getEffectiveCreatedAt(a).compareTo(getEffectiveCreatedAt(b));
            if (cmp != 0) return cmp;
            return getEffectiveId(a).compareTo(getEffectiveId(b));
          });
          _newBorrowers.sort((a, b) {
            final tA = (a['created_at'] as num?)?.toInt() ?? 0;
            final tB = (b['created_at'] as num?)?.toInt() ?? 0;
            final cmp = tA.compareTo(tB);
            if (cmp != 0) return cmp;
            return ((a['id'] as num?)?.toInt() ?? 0)
                .compareTo((b['id'] as num?)?.toInt() ?? 0);
          });
          _closedLoans.sort((a, b) {
            final dA = DateParser.safeParse(a['end_date']);
            final dB = DateParser.safeParse(b['end_date']);
            final cmp = dA.compareTo(dB);
            if (cmp != 0) return cmp;
            return ((a['id'] as num?)?.toInt() ?? 0)
                .compareTo((b['id'] as num?)?.toInt() ?? 0);
          });
          break;

        case DateRangeSortOrder.userInputDesc:
          _transactions.sort((a, b) {
            final cmp =
                getEffectiveCreatedAt(b).compareTo(getEffectiveCreatedAt(a));
            if (cmp != 0) return cmp;
            return getEffectiveId(b).compareTo(getEffectiveId(a));
          });
          _newBorrowers.sort((a, b) {
            final tA = (a['created_at'] as num?)?.toInt() ?? 0;
            final tB = (b['created_at'] as num?)?.toInt() ?? 0;
            final cmp = tB.compareTo(tA);
            if (cmp != 0) return cmp;
            return ((b['id'] as num?)?.toInt() ?? 0)
                .compareTo((a['id'] as num?)?.toInt() ?? 0);
          });
          _closedLoans.sort((a, b) {
            final dA = DateParser.safeParse(a['end_date']);
            final dB = DateParser.safeParse(b['end_date']);
            final cmp = dB.compareTo(dA);
            if (cmp != 0) return cmp;
            return ((b['id'] as num?)?.toInt() ?? 0)
                .compareTo((a['id'] as num?)?.toInt() ?? 0);
          });
          break;

        case DateRangeSortOrder.dateAsc:
          _transactions.sort((a, b) {
            final cmp = getEffectiveDate(a).compareTo(getEffectiveDate(b));
            if (cmp != 0) return cmp;
            final timeCmp =
                getEffectiveCreatedAt(a).compareTo(getEffectiveCreatedAt(b));
            if (timeCmp != 0) return timeCmp;
            return getEffectiveId(a).compareTo(getEffectiveId(b));
          });
          _newBorrowers.sort((a, b) {
            final tA = (a['created_at'] as num?)?.toInt() ?? 0;
            final tB = (b['created_at'] as num?)?.toInt() ?? 0;
            return tA.compareTo(tB);
          });
          _closedLoans.sort((a, b) {
            final dA = DateParser.safeParse(a['end_date']);
            final dB = DateParser.safeParse(b['end_date']);
            return dA.compareTo(dB);
          });
          break;

        case DateRangeSortOrder.dateDesc:
          _transactions.sort((a, b) {
            final cmp = getEffectiveDate(b).compareTo(getEffectiveDate(a));
            if (cmp != 0) return cmp;
            final timeCmp =
                getEffectiveCreatedAt(b).compareTo(getEffectiveCreatedAt(a));
            if (timeCmp != 0) return timeCmp;
            return getEffectiveId(b).compareTo(getEffectiveId(a));
          });
          _newBorrowers.sort((a, b) {
            final tA = (a['created_at'] as num?)?.toInt() ?? 0;
            final tB = (b['created_at'] as num?)?.toInt() ?? 0;
            return tB.compareTo(tA);
          });
          _closedLoans.sort((a, b) {
            final dA = DateParser.safeParse(a['end_date']);
            final dB = DateParser.safeParse(b['end_date']);
            return dB.compareTo(dA);
          });
          break;

        case DateRangeSortOrder.borrowerCode:
          _transactions.sort((a, b) {
            final cA = parseCode(a['borrower_code']);
            final cB = parseCode(b['borrower_code']);
            final cmp = cA.compareTo(cB);
            if (cmp != 0) return cmp;
            return getEffectiveCreatedAt(a).compareTo(getEffectiveCreatedAt(b));
          });
          _newBorrowers.sort((a, b) {
            final cA = parseCode(a['borrower_code']);
            final cB = parseCode(b['borrower_code']);
            return cA.compareTo(cB);
          });
          _closedLoans.sort((a, b) {
            final cA = parseCode(a['borrower_code']);
            final cB = parseCode(b['borrower_code']);
            return cA.compareTo(cB);
          });
          break;
      }
    });
  }

  void _changeSortOrder(DateRangeSortOrder order) {
    if (_sortOrder == order) return;
    setState(() {
      _sortOrder = order;
    });
    _applySort();
    SharedPreferences.getInstance().then((prefs) {
      prefs.setString('date_range_sort_order', order.name);
    });
  }

  Future<void> _loadReport() async {
    if (_selectedRange == null) return;
    setState(() => _loading = true);
    try {
      final data = await DBHelper()
          .getDateRangeReport(_selectedRange!.start, _selectedRange!.end);
      if (mounted) {
        setState(() {
          _totalLent = (data['totalLent'] as num).toDouble();
          _totalCollected = (data['totalCollected'] as num).toDouble();
          _totalExpenses = (data['totalExpenses'] as num).toDouble();
          _totalServiceCosts =
              (data['totalServiceCosts'] as num?)?.toDouble() ?? 0.0;
          _transactions = List<Map<String, dynamic>>.from(data['transactions']);
          _newBorrowers = List<Map<String, dynamic>>.from(data['newBorrowers']);
          _closedLoans = List<Map<String, dynamic>>.from(data['closedLoans']);
          _loading = false;
        });
        _applySort();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _pickDateRange() async {
    final initialRange = _selectedRange ??
        DateTimeRange(
          start: DateTime.now().subtract(const Duration(days: 30)),
          end: DateTime.now(),
        );
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDateRange: initialRange,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
                  primary: AppColors.accent,
                  onPrimary: AppColors.background,
                ),
          ),
          child: child!,
        );
      },
    );

    if (range != null && range != _selectedRange) {
      setState(() => _selectedRange = range);
      _loadReport();
    }
  }

  Future<void> _downloadReport() async {
    if (_selectedRange == null || _loading || _exporting) return;
    setState(() => _exporting = true);
    final messenger = ScaffoldMessenger.of(context);

    try {
      final path = await ExcelExportService.exportDateRangeReport(
        start: _selectedRange!.start,
        end: _selectedRange!.end,
        totalLent: _totalLent,
        totalCollected: _totalCollected,
        totalExpenses: _totalExpenses,
        transactions: _transactions,
        newBorrowers: _newBorrowers,
        closedLoans: _closedLoans,
      );

      if (!mounted) return;
      showOpenFileSnackBar(
        messenger: messenger,
        path: path,
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Download failed: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _exporting = false);
      }
    }
  }

  Future<void> _deleteTransaction(Map<String, dynamic> tx) async {
    final type = tx['type'] as String? ?? '';
    final id = tx['id'] as int?;
    if (id == null) return;

    if (type == 'Expense' || type == 'Service') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Expense/Service entries cannot be deleted from here'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Confirm Deletion'),
        content: Text('Are you sure you want to delete this $type entry?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    try {
      final provider = context.read<LoanProvider>();
      if (type == 'Lent') {
        await provider.deleteLoan(id);
      } else if (type == 'Collected') {
        final loanId = tx['loan_id'] as int? ?? 0;
        await provider.deletePayment(id, loanId);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Transaction deleted successfully'),
            backgroundColor: AppColors.success,
          ),
        );
        _loadReport();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error deleting transaction: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _deleteAllTransactions() async {
    if (_transactions.isEmpty) return;

    final deletable = _transactions.where((tx) {
      final type = tx['type'] as String? ?? '';
      return type == 'Lent' || type == 'Collected';
    }).toList();

    if (deletable.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No deletable transactions in this period'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete All Transactions'),
        content: Text(
          'This will delete ${deletable.length} transaction(s) (loans & payments). Expenses and service costs are kept.\n\nAre you sure?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Delete All',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _loading = true);

    try {
      final provider = context.read<LoanProvider>();
      for (final tx in deletable) {
        final type = tx['type'] as String? ?? '';
        final id = tx['id'] as int?;
        if (id == null) continue;
        if (type == 'Lent') {
          await provider.deleteLoan(id);
        } else if (type == 'Collected') {
          final loanId = tx['loan_id'] as int? ?? 0;
          await provider.deletePayment(id, loanId);
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('All transactions deleted successfully'),
            backgroundColor: AppColors.success,
          ),
        );
        _loadReport();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error deleting transactions: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  String _formatDateRange(DateTimeRange? range) {
    if (range == null) return 'Select date range';
    final sameYear = range.start.year == range.end.year;
    final startFmt =
        DateFormat(sameYear ? 'dd MMM' : 'dd MMM yyyy').format(range.start);
    final endFmt = DateFormat('dd MMM yyyy').format(range.end);
    return '$startFmt – $endFmt';
  }

  void _onTabSelected(int index) {
    if (_selectedTab == index) return;
    setState(() => _selectedTab = index);
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final textScale = media.textScaler.scale(1.0);
    final horizontalPad = media.size.width < 360 ? 14.0 : 16.0;
    final dateRangeStr = _formatDateRange(_selectedRange);

    final netCashFlow =
        _totalCollected + _totalServiceCosts - _totalLent - _totalExpenses;
    final totalDays = _selectedRange != null
        ? DateTime(
              _selectedRange!.end.year,
              _selectedRange!.end.month,
              _selectedRange!.end.day,
            )
                .difference(
                  DateTime(
                    _selectedRange!.start.year,
                    _selectedRange!.start.month,
                    _selectedRange!.start.day,
                  ),
                )
                .inDays +
            1
        : 1;
    final dailyAvgCollection =
        totalDays > 0 ? (_totalCollected / totalDays) : 0.0;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Column(
        children: [
          _buildHeader(isDark, media, horizontalPad),
          Expanded(
            child: _loading
                ? Column(
                    children: [
                      _buildDateSelector(dateRangeStr, isDark, horizontalPad),
                      const Expanded(
                        child: AppLoadingState(message: 'Loading report...'),
                      ),
                    ],
                  )
                : NestedScrollView(
                    physics: const BouncingScrollPhysics(),
                    headerSliverBuilder: (context, innerBoxIsScrolled) {
                      return [
                        SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildDateSelector(
                                dateRangeStr,
                                isDark,
                                horizontalPad,
                              ),
                              Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: horizontalPad,
                                ),
                                child: _buildCashFlowPanel(
                                  isDark: isDark,
                                  textScale: textScale,
                                  netCashFlow: netCashFlow,
                                ),
                              ),
                              const SizedBox(height: 18),
                              Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: horizontalPad,
                                ),
                                child: _buildPeriodStatsStrip(
                                  isDark: isDark,
                                  textScale: textScale,
                                  dailyAvgCollection: dailyAvgCollection,
                                ),
                              ),
                              const SizedBox(height: 14),
                            ],
                          ),
                        ),
                        SliverPersistentHeader(
                          pinned: true,
                          delegate: _SlidingPillHeaderDelegate(
                            horizontalPad: horizontalPad,
                            height: 60.0 +
                                ((textScale - 1.0).clamp(0.0, 0.8) * 14.0),
                            child: SlidingGlassPillBar(
                              height: 46,
                              borderRadius: 999,
                              blur: 14,
                              selectedIndex: _selectedTab,
                              onChanged: _onTabSelected,
                              labelFontSize: 13,
                              items: const [
                                SlidingGlassPillItem(label: 'Transactions'),
                                SlidingGlassPillItem(label: 'New borrowers'),
                                SlidingGlassPillItem(label: 'Closed loans'),
                              ],
                            ),
                          ),
                        ),
                      ];
                    },
                    body: PageView(
                      controller: _pageController,
                      onPageChanged: (index) {
                        if (_selectedTab != index) {
                          setState(() => _selectedTab = index);
                        }
                      },
                      children: [
                        _buildTransactionsList(
                          isDark,
                          horizontalPad,
                          media.padding.bottom,
                        ),
                        _buildNewBorrowersList(
                          isDark,
                          horizontalPad,
                          media.padding.bottom,
                        ),
                        _buildClosedLoansList(
                          isDark,
                          horizontalPad,
                          media.padding.bottom,
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(
    bool isDark,
    MediaQueryData media,
    double horizontalPad,
  ) {
    final accent = AppColors.accentFor(isDark);
    final errColor = AppColors.errorFor(isDark);

    Widget glassActionCircle({
      required Widget child,
    }) {
      return GlassCard(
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
        child: SizedBox(width: 40, height: 40, child: Center(child: child)),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPad - 4,
        media.padding.top + 8,
        horizontalPad,
        6,
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.pop(context),
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            icon: Icon(
              LucideIcons.arrowLeft,
              size: 20,
              color: accent,
            ),
          ),
          const SizedBox(width: 2),
          Expanded(
            child: Text(
              'Date range report',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.screenTitle(
                color: AppColors.primaryText(isDark),
              ).copyWith(
                fontSize: 19.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 6),
          glassActionCircle(
            child: PopupMenuButton<DateRangeSortOrder>(
              tooltip: 'Order History',
              padding: EdgeInsets.zero,
              icon: Icon(LucideIcons.arrowUpDown, size: 17, color: accent),
              onSelected: _changeSortOrder,
              itemBuilder: (context) => [
                _buildSortMenuItem(
                  DateRangeSortOrder.userInputAsc,
                  'Input Order (As Entered)',
                  LucideIcons.history,
                ),
                _buildSortMenuItem(
                  DateRangeSortOrder.userInputDesc,
                  'Input Order (Latest First)',
                  LucideIcons.clock,
                ),
                _buildSortMenuItem(
                  DateRangeSortOrder.dateAsc,
                  'Date (Oldest to Newest)',
                  LucideIcons.calendar,
                ),
                _buildSortMenuItem(
                  DateRangeSortOrder.dateDesc,
                  'Date (Newest to Oldest)',
                  LucideIcons.calendar,
                ),
                _buildSortMenuItem(
                  DateRangeSortOrder.borrowerCode,
                  'Borrower Code',
                  LucideIcons.hash,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Tooltip(
            message: 'Delete All Transactions',
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: _loading || _transactions.isEmpty
                  ? null
                  : _deleteAllTransactions,
              child: glassActionCircle(
                child: Icon(
                  LucideIcons.trash2,
                  size: 17,
                  color: _loading || _transactions.isEmpty
                      ? errColor.withValues(alpha: 0.35)
                      : errColor,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Tooltip(
            message: 'Download Excel Report',
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: _loading || _exporting ? null : _downloadReport,
              child: glassActionCircle(
                child: _exporting
                    ? SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: accent,
                        ),
                      )
                    : Icon(LucideIcons.download, size: 17, color: accent),
              ),
            ),
          ),
        ],
      ),
    );
  }

  PopupMenuItem<DateRangeSortOrder> _buildSortMenuItem(
    DateRangeSortOrder order,
    String text,
    IconData icon,
  ) {
    final isSelected = _sortOrder == order;
    return PopupMenuItem<DateRangeSortOrder>(
      value: order,
      child: Row(
        children: [
          Icon(
            icon,
            size: 18,
            color: isSelected
                ? AppColors.accent
                : Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected ? AppColors.accent : null,
              ),
            ),
          ),
          if (isSelected)
            const Icon(LucideIcons.check, size: 16, color: AppColors.accent),
        ],
      ),
    );
  }

  Widget _buildDateSelector(
    String dateRangeStr,
    bool isDark,
    double horizontalPad,
  ) {
    final accent = AppColors.accentFor(isDark);
    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPad, 6, horizontalPad, 14),
      child: GlassCard(
        borderRadius: 999,
        blur: 16,
        color: isDark
            ? AppColors.cardSurface(true)
            : Colors.white.withValues(alpha: 0.70),
        border: Border.all(
          color: isDark
              ? AppColors.subtleBorder(true)
              : Colors.white.withValues(alpha: 0.90),
        ),
        onTap: _pickDateRange,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        child: Row(
          children: [
            Icon(LucideIcons.calendar, color: accent, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                dateRangeStr,
                style: AppTypography.label(
                  color: AppColors.primaryText(isDark),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(
              LucideIcons.chevronDown,
              color: AppColors.secondaryText(isDark),
              size: 17,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCashFlowPanel({
    required bool isDark,
    required double textScale,
    required double netCashFlow,
  }) {
    final accent = AppColors.accentFor(isDark);
    final collectedColor =
        isDark ? AppColors.accentLight : const Color(0xFF1F6E43);
    final lentColor =
        isDark ? const Color(0xFFFBBF24) : const Color(0xFFF4B643);
    final trackColor = isDark
        ? Colors.white.withValues(alpha: 0.09)
        : accent.withValues(alpha: 0.10);

    final safeCollected = _totalCollected.clamp(0.0, double.infinity);
    final safeLent = _totalLent.clamp(0.0, double.infinity);
    final maxFlow = math.max(safeCollected, safeLent);
    final collectedRatio =
        maxFlow > 0 ? (safeCollected / maxFlow).clamp(0.0, 1.0) : 0.0;
    final lentRatio = maxFlow > 0 ? (safeLent / maxFlow).clamp(0.0, 1.0) : 0.0;
    final lentPct = (lentRatio * 100).round();

    final String formattedNet;
    final Color netColor;
    if (netCashFlow > 0) {
      formattedNet = '+${fmtINR(netCashFlow)}';
      netColor = accent;
    } else if (netCashFlow < 0) {
      formattedNet = '– ${fmtINR(netCashFlow.abs())}';
      netColor = AppColors.errorFor(isDark);
    } else {
      formattedNet = fmtINR(0);
      netColor = AppColors.primaryText(isDark);
    }

    const sculptedRadius = BorderRadius.only(
      topLeft: Radius.circular(26),
      topRight: Radius.circular(64),
      bottomLeft: Radius.circular(28),
      bottomRight: Radius.circular(28),
    );

    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.10)
        : accent.withValues(alpha: 0.12);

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
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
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
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: 1),
              duration: const Duration(milliseconds: 580),
              curve: Curves.easeOutCubic,
              builder: (context, progress, _) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Net cash flow',
                      style: AppTypography.secondary(
                        color: AppColors.secondaryText(isDark),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formattedNet,
                        maxLines: 1,
                        style: AppTypography.amountHero(
                          color: netColor,
                          fontSize: 31,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _buildComparisonBar(
                      isDark: isDark,
                      label: 'Collected',
                      amountText: fmtINR(_totalCollected),
                      ratio: collectedRatio * progress,
                      barColor: collectedColor,
                      trackColor: trackColor,
                    ),
                    const SizedBox(height: 12),
                    _buildComparisonBar(
                      isDark: isDark,
                      label: 'Total lent',
                      amountText: fmtINR(_totalLent),
                      ratio: lentRatio * progress,
                      barColor: lentColor,
                      trackColor: trackColor,
                      percentageLabel:
                          maxFlow > 0 && lentRatio > 0 ? '$lentPct%' : null,
                      showPercentInside: lentRatio >= 0.22,
                    ),
                    const SizedBox(height: 16),
                    Divider(height: 1, thickness: 1, color: dividerColor),
                    const SizedBox(height: 14),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final stackCosts =
                            constraints.maxWidth < 240 || textScale >= 1.55;
                        final expCol = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Expenses',
                              style: AppTypography.secondary(
                                color: AppColors.secondaryText(isDark),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 3),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                fmtINR(_totalExpenses),
                                style: AppTypography.amountCard(
                                  color: accent,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        );
                        final srvCol = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Service cost',
                              style: AppTypography.secondary(
                                color: AppColors.secondaryText(isDark),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 3),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                fmtINR(_totalServiceCosts),
                                style: AppTypography.amountCard(
                                  color: accent,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        );

                        if (stackCosts) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              expCol,
                              const SizedBox(height: 10),
                              srvCol,
                            ],
                          );
                        }

                        return Row(
                          children: [
                            Expanded(child: expCol),
                            Container(
                              width: 1,
                              height: 36,
                              margin:
                                  const EdgeInsets.symmetric(horizontal: 14),
                              color: dividerColor,
                            ),
                            Expanded(child: srvCol),
                          ],
                        );
                      },
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildComparisonBar({
    required bool isDark,
    required String label,
    required String amountText,
    required double ratio,
    required Color barColor,
    required Color trackColor,
    String? percentageLabel,
    bool showPercentInside = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Row(
                children: [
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
                  if (percentageLabel != null && !showPercentInside) ...[
                    const SizedBox(width: 6),
                    Text(
                      percentageLabel,
                      style: AppTypography.status(
                        color: AppColors.secondaryText(isDark),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              amountText,
              style: AppTypography.amountList(
                color: AppColors.primaryText(isDark),
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, constraints) {
            final fillWidth = constraints.maxWidth * ratio.clamp(0.0, 1.0);
            return Container(
              width: constraints.maxWidth,
              height: showPercentInside ? 17 : 13,
              decoration: BoxDecoration(
                color: trackColor,
                borderRadius: BorderRadius.circular(999),
              ),
              alignment: Alignment.centerLeft,
              child: fillWidth <= 0
                  ? const SizedBox.shrink()
                  : Container(
                      width: fillWidth,
                      height: double.infinity,
                      decoration: BoxDecoration(
                        color: barColor,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      alignment: Alignment.center,
                      child: showPercentInside &&
                              percentageLabel != null &&
                              fillWidth >= 34
                          ? Text(
                              percentageLabel,
                              maxLines: 1,
                              style: AppTypography.status(
                                color: const Color(0xFF1E1A12),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            )
                          : null,
                    ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildPeriodStatsStrip({
    required bool isDark,
    required double textScale,
    required double dailyAvgCollection,
  }) {
    final accent = AppColors.accentFor(isDark);
    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : accent.withValues(alpha: 0.14);

    Widget statCol(String label, String value) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.secondary(
              color: AppColors.secondaryText(isDark),
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: AppTypography.amountCard(
                color: accent,
                fontSize: 19.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      );
    }

    return GlassCard(
      borderRadius: 20,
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
          color:
              const Color(0xFF0F241D).withValues(alpha: isDark ? 0.18 : 0.04),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ],
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wrapRows = constraints.maxWidth < 260 || textScale >= 1.55;
          if (wrapRows) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child:
                          statCol('New borrowers', '${_newBorrowers.length}'),
                    ),
                    Container(
                      width: 1,
                      height: 36,
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                      color: dividerColor,
                    ),
                    Expanded(
                      child: statCol('Closed loans', '${_closedLoans.length}'),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1, thickness: 1, color: dividerColor),
                ),
                statCol('Daily avg. collection', fmtINR(dailyAvgCollection)),
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                flex: 9,
                child: statCol('New borrowers', '${_newBorrowers.length}'),
              ),
              Container(
                width: 1,
                height: 36,
                margin: const EdgeInsets.symmetric(horizontal: 10),
                color: dividerColor,
              ),
              Expanded(
                flex: 8,
                child: statCol('Closed loans', '${_closedLoans.length}'),
              ),
              Container(
                width: 1,
                height: 36,
                margin: const EdgeInsets.symmetric(horizontal: 10),
                color: dividerColor,
              ),
              Expanded(
                flex: 12,
                child: statCol(
                    'Daily avg. collection', fmtINR(dailyAvgCollection)),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTransactionsList(
    bool isDark,
    double horizontalPad,
    double bottomPad,
  ) {
    if (_transactions.isEmpty) {
      return const SingleChildScrollView(
        child: AppEmptyState(
          icon: LucideIcons.receipt,
          title: 'No transactions',
          subtitle: 'No transactions recorded in this date range.',
        ),
      );
    }

    final accent = AppColors.accentFor(isDark);
    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : accent.withValues(alpha: 0.10);
    final dfDayHeader = DateFormat('dd MMM yyyy');
    final dfTime = DateFormat('h:mm a');

    // Group consecutive rows by formatted day header while keeping sort order.
    final entries = <Widget>[];
    String? activeDay;
    List<Widget> currentGroupRows = [];

    void flushGroup() {
      if (activeDay == null || currentGroupRows.isEmpty) return;
      if (entries.isNotEmpty) {
        entries.add(const SizedBox(height: 14));
      }
      entries.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.white.withValues(alpha: 0.68),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                activeDay,
                style: AppTypography.label(
                  color: AppColors.primaryText(isDark),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      );
      entries.add(
        GlassCard(
          borderRadius: 20,
          blur: 14,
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
                  .withValues(alpha: isDark ? 0.16 : 0.035),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: currentGroupRows,
          ),
        ),
      );
      currentGroupRows = [];
    }

    for (int i = 0; i < _transactions.length; i++) {
      final tx = _transactions[i];
      final dateStr = tx['date'] as String? ?? '';
      DateTime? date;
      bool hasTime = false;
      try {
        date = DateParser.safeParse(dateStr);
        hasTime = !(date.hour == 0 && date.minute == 0 && date.second == 0);
        final createdAt = tx['created_at'];
        if (!hasTime && createdAt is int && createdAt > 0) {
          final createdDt = DateTime.fromMillisecondsSinceEpoch(createdAt);
          if (createdDt.year == date.year &&
              createdDt.month == date.month &&
              createdDt.day == date.day) {
            date = createdDt;
            hasTime = true;
          }
        }
      } catch (_) {}

      final dayLabel = date != null ? dfDayHeader.format(date) : dateStr;
      final timeLabel = date != null
          ? (hasTime ? dfTime.format(date) : dfDayHeader.format(date))
          : dateStr;

      if (dayLabel != activeDay) {
        flushGroup();
        activeDay = dayLabel;
      } else {
        currentGroupRows.add(
          Divider(height: 1, thickness: 1, color: dividerColor),
        );
      }

      currentGroupRows.add(
        _buildLedgerRow(
          tx: tx,
          timeLabel: timeLabel,
          isDark: isDark,
        ),
      );
    }
    flushGroup();

    return ListView(
      padding: EdgeInsets.fromLTRB(
        horizontalPad,
        8,
        horizontalPad,
        math.max(bottomPad + 24, 36),
      ),
      children: entries,
    );
  }

  Widget _buildLedgerRow({
    required Map<String, dynamic> tx,
    required String timeLabel,
    required bool isDark,
  }) {
    final type = tx['type'] as String? ?? '';
    final amount = (tx['amount'] as num?)?.toDouble() ?? 0.0;
    final borrowerName = tx['borrower_name'] as String? ?? '';
    String borrowerCode = tx['borrower_code'] as String? ?? '';
    if (borrowerCode.contains('_del_')) {
      borrowerCode = borrowerCode.split('_del_').first;
    }

    final IconData icon;
    final Color color;
    final Color iconBg;
    final String sign;

    if (type == 'Lent') {
      icon = LucideIcons.arrowUp;
      color = isDark ? const Color(0xFFFBBF24) : const Color(0xFFD98218);
      iconBg = isDark
          ? const Color(0xFFFBBF24).withValues(alpha: 0.16)
          : const Color(0xFFFDEFD5);
      sign = '– ';
    } else if (type == 'Collected') {
      icon = LucideIcons.arrowDown;
      color = isDark ? AppColors.accentLight : const Color(0xFF1F6E43);
      iconBg = isDark
          ? AppColors.accentLight.withValues(alpha: 0.16)
          : const Color(0xFFD9F0E3);
      sign = '+';
    } else if (type == 'Service') {
      icon = LucideIcons.wrench;
      color = AppColors.successFor(isDark);
      iconBg = color.withValues(alpha: 0.14);
      sign = '+';
    } else {
      icon = LucideIcons.receipt;
      color = AppColors.errorFor(isDark);
      iconBg = color.withValues(alpha: 0.14);
      sign = '– ';
    }

    final title = borrowerCode.isNotEmpty
        ? '$borrowerCode · $borrowerName'
        : borrowerName;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: iconBg,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 16),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.borrowerName(
                    color: AppColors.primaryText(isDark),
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  timeLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.secondary(
                    color: AppColors.secondaryText(isDark),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '$sign${fmtINR(amount)}',
            textAlign: TextAlign.right,
            style: AppTypography.amountList(
              color: color,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          AppIconAction(
            icon: LucideIcons.trash2,
            iconSize: 16,
            color: AppColors.errorFor(isDark).withValues(alpha: 0.85),
            tooltip: 'Delete transaction',
            onPressed: () => _deleteTransaction(tx),
          ),
        ],
      ),
    );
  }

  Widget _buildNewBorrowersList(
    bool isDark,
    double horizontalPad,
    double bottomPad,
  ) {
    if (_newBorrowers.isEmpty) {
      return const SingleChildScrollView(
        child: AppEmptyState(
          icon: LucideIcons.userPlus,
          title: 'No new borrowers',
          subtitle: 'No new borrowers added in this date range.',
        ),
      );
    }
    final accent = AppColors.accentFor(isDark);
    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : accent.withValues(alpha: 0.10);
    final df = DateFormat('dd MMM yyyy, h:mm a');

    return ListView.separated(
      padding: EdgeInsets.fromLTRB(
        horizontalPad,
        10,
        horizontalPad,
        math.max(bottomPad + 24, 36),
      ),
      itemCount: _newBorrowers.length,
      separatorBuilder: (_, __) =>
          Divider(height: 1, thickness: 1, color: dividerColor),
      itemBuilder: (context, index) {
        final b = _newBorrowers[index];
        final name = b['name'] as String? ?? '';
        final code = b['borrower_code'] as String? ?? '';
        final phone = b['phone'] as String? ?? '';
        final address = b['address'] as String? ?? '';
        final addedEpoch = b['created_at'] as int? ?? 0;
        final addedDate = DateTime.fromMillisecondsSinceEpoch(addedEpoch);

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.18 : 0.10),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  code.isEmpty ? '---' : code,
                  style: AppTypography.status(
                    color: accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.borrowerName(
                        color: AppColors.primaryText(isDark),
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [
                        if (phone.isNotEmpty) phone,
                        if (address.isNotEmpty) address,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.secondary(
                        color: AppColors.secondaryText(isDark),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                df.format(addedDate),
                style: AppTypography.secondary(
                  color: AppColors.tertiaryText(isDark),
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildClosedLoansList(
    bool isDark,
    double horizontalPad,
    double bottomPad,
  ) {
    if (_closedLoans.isEmpty) {
      return const SingleChildScrollView(
        child: AppEmptyState(
          icon: LucideIcons.checkSquare,
          title: 'No closed loans',
          subtitle: 'No loans completed in this date range.',
        ),
      );
    }
    final accent = AppColors.accentFor(isDark);
    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : accent.withValues(alpha: 0.10);
    final df = DateFormat('dd MMM yyyy');

    return ListView.separated(
      padding: EdgeInsets.fromLTRB(
        horizontalPad,
        10,
        horizontalPad,
        math.max(bottomPad + 24, 36),
      ),
      itemCount: _closedLoans.length,
      separatorBuilder: (_, __) =>
          Divider(height: 1, thickness: 1, color: dividerColor),
      itemBuilder: (context, index) {
        final l = _closedLoans[index];
        final name = l['borrower_name'] as String? ?? '';
        final code = l['borrower_code'] as String? ?? '';
        final principal = (l['loan_amount'] as num?)?.toDouble() ?? 0.0;
        final interest = (l['interest_amount'] as num?)?.toDouble() ?? 0.0;
        final endStr = l['end_date'] as String? ?? '';

        DateTime? dateCleared;
        try {
          dateCleared = DateTime.parse(endStr);
        } catch (_) {}

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.18 : 0.10),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  code.isEmpty ? '---' : code,
                  style: AppTypography.status(
                    color: accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.borrowerName(
                        color: AppColors.primaryText(isDark),
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'P: ${fmtINR(principal)} · I: ${fmtINR(interest)} · ${dateCleared != null ? df.format(dateCleared) : endStr}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.secondary(
                        color: AppColors.secondaryText(isDark),
                        fontSize: 12,
                      ).copyWith(fontFeatures: AppTypography.tabularFeatures),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                fmtINR(principal + interest),
                style: AppTypography.amountList(
                  color: accent,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SlidingPillHeaderDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;
  final double height;
  final double horizontalPad;

  const _SlidingPillHeaderDelegate({
    required this.child,
    required this.height,
    required this.horizontalPad,
  });

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      color: shrinkOffset > 0 || overlapsContent
          ? AppColors.canvasColor(isDark).withValues(alpha: 0.92)
          : Colors.transparent,
      padding: EdgeInsets.fromLTRB(horizontalPad, 4, horizontalPad, 8),
      alignment: Alignment.center,
      child: child,
    );
  }

  @override
  bool shouldRebuild(_SlidingPillHeaderDelegate oldDelegate) {
    return oldDelegate.child != child ||
        oldDelegate.height != height ||
        oldDelegate.horizontalPad != horizontalPad;
  }
}
