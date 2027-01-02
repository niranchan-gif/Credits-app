import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../providers/loan_provider.dart';
import '../models/borrower.dart';
import '../models/loan.dart';
import '../models/payment.dart';
import '../utils/fmt.dart';
import '../utils/app_colors.dart';
import '../utils/app_typography.dart';
import '../widgets/app_ui.dart';
import '../widgets/glass_card.dart';
import '../widgets/sliding_glass_pill_bar.dart';
import '../widgets/sync_status_indicator.dart';
import 'borrower_loans_screen.dart';
import 'add_borrower_screen.dart';
import '../widgets/quick_add_dialog.dart';
import '../services/backup_freshness_service.dart';
import '../services/my_cash_service.dart';
import '../widgets/app_keyboard/app_keyboard.dart';
import '../widgets/my_cash_sheets.dart';

/// Light-only frosted backdrop: blur all underlying glyphs before
/// compositing a smooth transparency feather at the bottom edge.
class _StatusBarGlass extends StatelessWidget {
  final double height;
  final bool isDark;

  const _StatusBarGlass({required this.height, required this.isDark});

  static Future<ui.FragmentProgram>? _program;
  static bool _reported = false;

  static Future<ui.FragmentProgram> _load() =>
      ui.FragmentProgram.fromAsset('shaders/status_bar_feather.frag');

  @override
  Widget build(BuildContext context) {
    final canvas = AppColors.canvasColor(isDark);
    final tint = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            canvas.withValues(alpha: 0.18),
            canvas.withValues(alpha: 0.12),
            canvas.withValues(alpha: 0.04),
            canvas.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.46, 0.78, 1.0],
        ),
      ),
      child: const SizedBox.expand(),
    );

    // A composited fade is the fallback on renderers without image shaders.
    Widget fallback() => ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white, Colors.white, Colors.transparent],
            stops: [0.0, 0.76, 1.0],
          ).createShader(bounds),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(
                sigmaX: 32, sigmaY: 32, tileMode: ui.TileMode.clamp),
            child: tint,
          ),
        );

    Widget material() {
      if (!ui.ImageFilter.isShaderFilterSupported) return fallback();
      return FutureBuilder<ui.FragmentProgram>(
        future: _program ??= _load(),
        builder: (context, snapshot) {
          final program = snapshot.data;
          if (program == null) return fallback();
          try {
            final shader = program.fragmentShader();
            // Shader slots 0/1 are the filter's input texture dimensions.
            shader.setFloat(2, height * MediaQuery.devicePixelRatioOf(context));
            // True Gaussian pre-filter removes readable text. The shader only
            // fades the already blurred image; it never samples raw glyphs.
            final filter = ui.ImageFilter.compose(
              inner: ui.ImageFilter.blur(
                sigmaX: 32,
                sigmaY: 32,
                tileMode: ui.TileMode.clamp,
              ),
              outer: ui.ImageFilter.shader(shader),
            );
            if (!_reported) {
              _reported = true;
              debugPrint(
                  'Credits status glass: transparent text-free feather active');
            }
            return BackdropFilter(filter: filter, child: tint);
          } catch (_) {
            return fallback();
          }
        },
      );
    }

    return IgnorePointer(
      child: SizedBox(
        key: const ValueKey('home_status_bar_glass'),
        height: height,
        child: ClipRect(child: material()),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  final bool handleBackInternally;
  final MyCashService? myCashService;

  const HomeScreen({
    super.key,
    this.handleBackInternally = true,
    this.myCashService,
  });

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  int _tab = 0;
  bool _isSearchOpen = false;
  late final MyCashService _myCash;
  LoanProvider? _providerRef;
  late final AnimationController _searchAnimController;
  late final Animation<double> _searchExpandAnim;
  late final Animation<double> _searchFadeAnim;
  late final Animation<Offset> _searchSlideAnim;
  late final Animation<double> _heroCollapseAnim;
  late final Animation<double> _heroFadeAnim;
  final _searchCtrl = TextEditingController();
  final _searchFocusNode = FocusNode();
  final _searchFilterCtrl = TextEditingController();
  final _searchFilterFocusNode = FocusNode();
  String _query = '';
  String? _selectedAddress;
  bool _filter10PlusDays = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _myCash = widget.myCashService ?? MyCashService.instance;
    _myCash.initialize();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _providerRef = context.read<LoanProvider>();
      _providerRef?.addListener(_onLoanProviderChanged);
    });
    _searchAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      reverseDuration: const Duration(milliseconds: 240),
    )..addStatusListener(_handleSearchAnimStatus);
    _searchExpandAnim = CurvedAnimation(
      parent: _searchAnimController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _searchFadeAnim = CurvedAnimation(
      parent: _searchAnimController,
      curve: const Interval(0.15, 1.0, curve: Curves.easeOut),
      reverseCurve: const Interval(0.0, 0.70, curve: Curves.easeIn),
    );
    _searchSlideAnim = Tween<Offset>(
      begin: const Offset(0, -0.08),
      end: Offset.zero,
    ).animate(_searchExpandAnim);
    _heroCollapseAnim = ReverseAnimation(
      CurvedAnimation(
        parent: _searchAnimController,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
    );
    _heroFadeAnim = ReverseAnimation(
      CurvedAnimation(
        parent: _searchAnimController,
        curve: const Interval(0.0, 0.70, curve: Curves.easeOut),
        reverseCurve: const Interval(0.20, 1.0, curve: Curves.easeIn),
      ),
    );
  }

  void _handleSearchAnimStatus(AnimationStatus status) {
    if ((status == AnimationStatus.dismissed ||
            status == AnimationStatus.completed) &&
        mounted) {
      setState(() {});
    }
  }

  void _onLoanProviderChanged() {
    if (mounted) {
      _myCash.refreshDailyTotals();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _myCash.checkDateRollover();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _providerRef?.removeListener(_onLoanProviderChanged);
    _myCash.stopMidnightTimer();
    _searchAnimController.removeStatusListener(_handleSearchAnimStatus);
    _searchAnimController.dispose();
    _searchCtrl.dispose();
    _searchFocusNode.dispose();
    _searchFilterCtrl.dispose();
    _searchFilterFocusNode.dispose();
    super.dispose();
  }

  /// Closes the search bar if open. Returns true when it handled the back event.
  bool closeSearchIfOpen() {
    if (!_isSearchOpen) return false;
    _closeSearch();
    return true;
  }

  void _openSearch() {
    if (_isSearchOpen) return;
    setState(() => _isSearchOpen = true);
    _searchAnimController.forward();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_isSearchOpen) return;
      if (AppKeyboardController.instance.useNativeKeyboard) {
        _searchFocusNode.requestFocus();
      } else {
        AppKeyboardController.instance.attach(
          controller: _searchCtrl,
          focusNode: _searchFocusNode,
          type: AppKeyboardType.text,
          action: AppKeyboardAction.search,
          label: 'Search Borrowers',
          onChanged: (v) => setState(() => _query = v),
        );
      }
    });
  }

  void _closeSearch() {
    if (!_isSearchOpen) return;
    _searchCtrl.clear();
    _searchFocusNode.unfocus();
    AppKeyboardController.instance.hide();
    setState(() {
      _query = '';
      _isSearchOpen = false;
    });
    _searchAnimController.reverse();
  }

  void _toggleSearch() {
    if (_isSearchOpen) {
      _closeSearch();
    } else {
      _openSearch();
    }
  }

  void _clearAllFilters() {
    setState(() {
      _selectedAddress = null;
      _filter10PlusDays = false;
      _query = '';
      _searchCtrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final textScale = media.textScaler.scale(1.0);
    final topInset = math.max(
      math.max(media.padding.top, media.viewPadding.top),
      28.0,
    );
    final horizontalPad = media.size.width < 360 ? 14.0 : 16.0;
    final bottomClearance = media.padding.bottom +
        104.0 +
        ((textScale - 1.0).clamp(0.0, 0.8) * 20.0);

    final scaffold = Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _searchExpandAnim,
                builder: (context, _) {
                  final value = _searchExpandAnim.value;
                  if (value <= 0) return const SizedBox.shrink();
                  final target =
                      isDark ? AppColors.backgroundDark : Colors.white;
                  return ColoredBox(
                    color: target.withValues(alpha: value),
                  );
                },
              ),
            ),
          ),
          Consumer<LoanProvider>(
            builder: (context, provider, _) {
              final todayCollection = provider.todayCollection;

              final collectList = provider.collectBorrowers;
              final paidList = provider.paidBorrowers;
              final completedList = provider.closedBorrowers;
              final dummyList = provider.dummyBorrowers;

              // Extract all unique non-empty addresses
              final allAddresses = provider.borrowers
                  .map((b) => b.address?.trim())
                  .where((a) => a != null && a.isNotEmpty)
                  .cast<String>()
                  .toSet()
                  .toList()
                ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

              // Count borrowers per address
              final Map<String, int> addressCounts = {};
              for (final b in provider.borrowers) {
                final addr = b.address?.trim();
                if (addr != null && addr.isNotEmpty) {
                  addressCounts[addr] = (addressCounts[addr] ?? 0) + 1;
                }
              }

              bool matchesFilter(Borrower b) {
                if (_selectedAddress != null && _selectedAddress!.isNotEmpty) {
                  final addr = (b.address ?? '').trim().toLowerCase();
                  if (addr != _selectedAddress!.trim().toLowerCase()) {
                    return false;
                  }
                }

                if (_filter10PlusDays) {
                  if ((b.daysSinceLastPayment ?? 0) < 10) {
                    return false;
                  }
                }

                final q = _query.trim().toLowerCase();
                if (q.isEmpty) return true;

                final code = b.borrowerCode.toLowerCase();
                final displayCode = b.displayBorrowerCode.toLowerCase();
                final name = b.name.toLowerCase();
                final address = (b.address ?? '').toLowerCase();
                final phone = b.phone.toLowerCase();

                final queryNum = int.tryParse(q);
                if (queryNum != null) {
                  final codeNum =
                      int.tryParse(displayCode) ?? int.tryParse(code);
                  final isExactCodeMatch =
                      (codeNum != null && codeNum == queryNum) ||
                          displayCode == q ||
                          code == q;
                  if (isExactCodeMatch) return true;

                  if (q.length >= 5 && phone.contains(q)) return true;
                  return name.contains(q);
                }

                return code.contains(q) ||
                    displayCode.contains(q) ||
                    name.contains(q) ||
                    address.contains(q) ||
                    phone.contains(q);
              }

              final matchingCollect = collectList.where(matchesFilter).toList();
              final matchingPaid = paidList.where(matchesFilter).toList();
              final matchingClosed =
                  completedList.where(matchesFilter).toList();
              final matchingDummy = dummyList.where(matchesFilter).toList();

              final tabMatches = [
                _collectSafe(matchingCollect),
                _collectSafe(matchingPaid),
                _collectSafe(matchingClosed),
                _collectSafe(matchingDummy),
              ][_tab];

              List<Borrower> items;
              bool isCrossTab = false;
              String? crossTabMessage;

              if (_query.trim().isNotEmpty && tabMatches.isEmpty) {
                final allMatches = provider.borrowers
                    .where((b) => !b.isDeleted && matchesFilter(b))
                    .toList();
                if (allMatches.isNotEmpty) {
                  items = allMatches;
                  isCrossTab = true;
                  final tabNames = ['Collect', 'Paid', 'Closed', 'Inactive'];
                  final otherTabsWithMatches = <String>[];
                  if (matchingCollect.isNotEmpty) {
                    otherTabsWithMatches
                        .add('Collect (${matchingCollect.length})');
                  }
                  if (matchingPaid.isNotEmpty) {
                    otherTabsWithMatches.add('Paid (${matchingPaid.length})');
                  }
                  if (matchingClosed.isNotEmpty) {
                    otherTabsWithMatches
                        .add('Closed (${matchingClosed.length})');
                  }
                  if (matchingDummy.isNotEmpty) {
                    otherTabsWithMatches
                        .add('Inactive (${matchingDummy.length})');
                  }
                  crossTabMessage =
                      'No results in ${tabNames[_tab]}. Found: ${otherTabsWithMatches.join(', ')}';
                } else {
                  items = [];
                }
              } else {
                items = tabMatches;
              }

              final isInitialLoading =
                  provider.isLoading && provider.borrowers.isEmpty;

              return RefreshIndicator(
                key: ValueKey<int>(_tab),
                edgeOffset: topInset,
                color: AppColors.accentFor(isDark),
                backgroundColor: Theme.of(context).colorScheme.surface,
                onRefresh: () async {
                  await BackupFreshnessService().checkFreshness();
                  await provider.loadBorrowers();
                },
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      // Keep the system clock/battery region at the top while
                      // allowing the scroll content to pass underneath its blur.
                      PinnedHeaderSliver(
                        child:
                            _StatusBarGlass(height: topInset, isDark: isDark),
                      ),
                      SliverToBoxAdapter(
                        child: _buildHeader(
                          todayCollection,
                          allAddresses,
                          addressCounts,
                          provider,
                          collectCount: collectList.length,
                          paidCount: paidList.length,
                          horizontalPad: horizontalPad,
                        ),
                      ),
                      SliverLayoutBuilder(
                        builder: (context, constraints) => PinnedHeaderSliver(
                          child: ColoredBox(
                            color: AppColors.canvasColor(isDark),
                            child: _buildTabs(
                              _query.trim().isNotEmpty
                                  ? matchingCollect.length
                                  : collectList.length,
                              _query.trim().isNotEmpty
                                  ? matchingPaid.length
                                  : paidList.length,
                              _query.trim().isNotEmpty
                                  ? matchingClosed.length
                                  : completedList.length,
                              _query.trim().isNotEmpty
                                  ? matchingDummy.length
                                  : dummyList.length,
                              horizontalPad: horizontalPad,
                              pinned: constraints.scrollOffset > 0.0,
                            ),
                          ),
                        ),
                      ),
                      if (isCrossTab && crossTabMessage != null)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              horizontalPad,
                              0,
                              horizontalPad,
                              10,
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.accentFor(isDark).withValues(
                                  alpha: isDark ? 0.16 : 0.09,
                                ),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: AppColors.accentFor(isDark)
                                      .withValues(alpha: 0.24),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    LucideIcons.info,
                                    size: 16,
                                    color: AppColors.accentFor(isDark),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      crossTabMessage,
                                      style: AppTypography.secondary(
                                        color: AppColors.accentFor(isDark),
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (isInitialLoading)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Padding(
                            padding: EdgeInsets.only(bottom: bottomClearance),
                            child: const AppLoadingState(
                              message: 'Loading borrowers...',
                            ),
                          ),
                        )
                      else if (items.isEmpty)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Padding(
                            padding: EdgeInsets.only(bottom: bottomClearance),
                            child: _emptyState(),
                          ),
                        )
                      else
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            horizontalPad,
                            4,
                            horizontalPad,
                            bottomClearance,
                          ),
                          sliver: SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (_, i) {
                                final b = items[i];
                                return _buildDismissibleCard(
                                    context, b, provider);
                              },
                              childCount: items.length,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );

    if (!widget.handleBackInternally) {
      return scaffold;
    }

    return PopScope(
      canPop: !_isSearchOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        closeSearchIfOpen();
      },
      child: scaffold,
    );
  }

  Widget _buildHeader(
    double today,
    List<String> addresses,
    Map<String, int> counts,
    LoanProvider provider, {
    required int collectCount,
    required int paidCount,
    required double horizontalPad,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasActiveFilter =
        (_selectedAddress != null && _selectedAddress!.isNotEmpty) ||
            _filter10PlusDays;
    final dateLabel = DateFormat('EEE, d MMM yyyy').format(DateTime.now());
    final accentColor = AppColors.accentFor(isDark);

    return AnimatedBuilder(
      animation: _searchExpandAnim,
      builder: (context, child) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            horizontalPad,
            16.0,
            horizontalPad,
            8.0 - (2.0 * _searchExpandAnim.value),
          ),
          child: child,
        );
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top bar: Date pill on left, accessible 44x44 Search & Filter triggers on right
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.calendar,
                      size: 14,
                      color: AppColors.secondaryText(isDark),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        dateLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.label(
                          color: AppColors.secondaryText(isDark),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _HeaderIconButton(
                tooltip: _isSearchOpen ? 'Close search' : 'Search borrowers',
                isActive: _isSearchOpen || _query.isNotEmpty,
                icon: _isSearchOpen ? LucideIcons.searchX : LucideIcons.search,
                onPressed: _toggleSearch,
              ),
              if (addresses.isNotEmpty || hasActiveFilter) ...[
                const SizedBox(width: 6),
                _HeaderIconButton(
                  tooltip: 'Filter borrowers',
                  isActive: hasActiveFilter,
                  showBadgeDot: hasActiveFilter,
                  icon: LucideIcons.slidersHorizontal,
                  onPressed: () =>
                      _showFilterModal(addresses, counts, provider),
                ),
              ],
            ],
          ),

          // Expandable Search Field
          if (_isSearchOpen || !_searchAnimController.isDismissed)
            IgnorePointer(
              ignoring: !_isSearchOpen,
              child: SizeTransition(
                sizeFactor: _searchExpandAnim,
                alignment: Alignment.topCenter,
                child: FadeTransition(
                  opacity: _searchFadeAnim,
                  child: SlideTransition(
                    position: _searchSlideAnim,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 10, bottom: 4),
                      child: RepaintBoundary(
                        child: GlassCard(
                          borderRadius: 16,
                          enableBlur: false,
                          color: isDark
                              ? AppColors.surfaceElevatedDark
                              : Colors.white,
                          border: Border.all(
                            color: accentColor.withValues(alpha: 0.32),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF0F241D)
                                  .withValues(alpha: isDark ? 0.20 : 0.05),
                              blurRadius: 10,
                              blurStyle: BlurStyle.outer,
                              offset: Offset.zero,
                            ),
                          ],
                          padding: EdgeInsets.zero,
                          child: TextField(
                            controller: _searchCtrl,
                            focusNode: _searchFocusNode,
                            autofocus: AppKeyboardController
                                .instance.useNativeKeyboard,
                            keyboardType:
                                AppKeyboardController.instance.useNativeKeyboard
                                    ? TextInputType.text
                                    : TextInputType.none,
                            showCursor: true,
                            style: AppTypography.body(
                              color: AppColors.primaryText(isDark),
                              fontSize: 14.5,
                            ),
                            onTap: () {
                              if (!AppKeyboardController
                                  .instance.useNativeKeyboard) {
                                AppKeyboardController.instance.attach(
                                  controller: _searchCtrl,
                                  focusNode: _searchFocusNode,
                                  type: AppKeyboardType.text,
                                  action: AppKeyboardAction.search,
                                  label: 'Search Borrowers',
                                  onChanged: (v) => setState(() => _query = v),
                                );
                              }
                            },
                            onChanged: (v) => setState(() => _query = v),
                            decoration: InputDecoration(
                              hintText: 'Search name, code, address...',
                              prefixIcon:
                                  const Icon(LucideIcons.search, size: 18),
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 14,
                              ),
                              suffixIcon: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (_query.isNotEmpty)
                                    IconButton(
                                      tooltip: 'Clear search',
                                      constraints: const BoxConstraints(
                                        minWidth: 44,
                                        minHeight: 44,
                                      ),
                                      icon: const Icon(LucideIcons.x, size: 17),
                                      onPressed: () {
                                        _searchCtrl.clear();
                                        setState(() => _query = '');
                                      },
                                    ),
                                  IconButton(
                                    tooltip: 'Close search',
                                    constraints: const BoxConstraints(
                                      minWidth: 44,
                                      minHeight: 44,
                                    ),
                                    icon: const Icon(LucideIcons.chevronUp,
                                        size: 18),
                                    onPressed: _closeSearch,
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

          // Hero Collection Card (collapsed smoothly when search is active so tabs sit at the top)
          if (!_isSearchOpen || !_searchAnimController.isCompleted)
            IgnorePointer(
              ignoring: _isSearchOpen,
              child: SizeTransition(
                sizeFactor: _heroCollapseAnim,
                alignment: Alignment.topCenter,
                child: FadeTransition(
                  opacity: _heroFadeAnim,
                  child: RepaintBoundary(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 10),
                        GlassCard(
                          borderRadius: 24,
                          enableBlur: false,
                          padding: const EdgeInsets.fromLTRB(
                            16,
                            18,
                            16,
                            12,
                          ),
                          gradient: AppColors.heroCardGradient,
                          border: Border.all(
                            color: Colors.white
                                .withValues(alpha: isDark ? 0.14 : 0.24),
                            width: 1.0,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.accent
                                  .withValues(alpha: isDark ? 0.30 : 0.20),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                            ),
                          ],
                          child: SizedBox(
                            width: double.infinity,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(right: 40),
                                      child: Text(
                                        "Today's Collection",
                                        style: AppTypography.label(
                                          color: Colors.white
                                              .withValues(alpha: 0.86),
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        fmtINR(today),
                                        maxLines: 1,
                                        style: AppTypography.amountHero(
                                          color: Colors.white,
                                          fontSize: 32,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        _HeroSummaryPill(
                                          label: '$paidCount collected',
                                          icon: LucideIcons.checkCircle2,
                                        ),
                                        _HeroSummaryPill(
                                          label: '$collectCount pending',
                                          icon: LucideIcons.clock,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                    _buildMyCashTile(),
                                    const SizedBox(height: 10),
                                    _buildHomeActions(),
                                  ],
                                ),
                                const Positioned(
                                  top: -8,
                                  right: -8,
                                  child: SyncStatusIndicator(
                                    compact: true,
                                    onEmeraldSurface: true,
                                    compactSize: 28,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          // Active Filter Chips
          if (hasActiveFilter) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (_selectedAddress != null && _selectedAddress!.isNotEmpty)
                  _ActiveFilterPill(
                    icon: LucideIcons.mapPin,
                    label: _selectedAddress!,
                    onRemove: () => setState(() => _selectedAddress = null),
                  ),
                if (_filter10PlusDays)
                  _ActiveFilterPill(
                    icon: LucideIcons.calendarClock,
                    label: '10+ days no pay',
                    onRemove: () => setState(() => _filter10PlusDays = false),
                  ),
                if (_selectedAddress != null &&
                    _selectedAddress!.isNotEmpty &&
                    _filter10PlusDays)
                  TextButton(
                    onPressed: _clearAllFilters,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(48, 38),
                    ),
                    child: const Text('Clear all'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMyCashTile() {
    return AnimatedBuilder(
      animation: _myCash,
      builder: (context, _) {
        final isSet = _myCash.isSet;
        final expected = _myCash.expectedCash;
        return Material(
          color: Colors.white.withValues(alpha: 0.09),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
            side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(15),
            onTap: () {
              if (isSet) {
                showMyCashBreakdownSheet(context, service: _myCash);
              } else {
                showStartingCashEntrySheet(context, service: _myCash);
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(
                children: [
                  const Icon(LucideIcons.wallet, size: 19, color: Colors.white),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('My Cash',
                            style: AppTypography.label(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w600)),
                        if (isSet)
                          Text('View breakdown',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.secondary(
                                  color: Colors.white.withValues(alpha: 0.8),
                                  fontSize: 10.5)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    fit: FlexFit.tight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(isSet ? fmtINR(expected) : 'Set cash',
                          maxLines: 1,
                          style: AppTypography.amountList(
                              color: isSet && expected < 0
                                  ? const Color(0xFFFFB4AA)
                                  : Colors.white,
                              fontSize: isSet ? 16 : 12.5,
                              fontWeight:
                                  isSet ? FontWeight.w700 : FontWeight.w600)),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Icon(isSet ? LucideIcons.chevronRight : LucideIcons.plus,
                      size: isSet ? 16 : 14, color: Colors.white),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHomeActions() {
    return ValueListenableBuilder<bool>(
      valueListenable: BackupFreshnessService.isReadOnlyMode,
      builder: (context, locked, _) {
        final scale = MediaQuery.textScalerOf(context).scale(1.0);
        final buttonHeight = 46.0 + (scale - 1.0).clamp(0.0, 0.8) * 24.0;
        Widget action(String label, IconData icon, VoidCallback onTap) {
          const color = Colors.white;
          return Expanded(
            child: Semantics(
              button: true,
              enabled: !locked,
              child: Material(
                color: Colors.white.withValues(alpha: locked ? 0.06 : 0.13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.20)),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: locked
                      ? null
                      : () {
                          if (BackupFreshnessService.isReadOnlyMode.value) {
                            return;
                          }
                          onTap();
                        },
                  child: SizedBox(
                    height: buttonHeight,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(icon,
                              size: 18,
                              color: color.withValues(alpha: locked ? 0.4 : 1)),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(label,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.label(
                                    color: color.withValues(
                                        alpha: locked ? 0.4 : 1),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        return Row(children: [
          action('Add Borrower', LucideIcons.userPlus, () {
            Navigator.push(context,
                MaterialPageRoute(builder: (_) => const AddBorrowerScreen()));
          }),
          const SizedBox(width: 10),
          action('Quick Pay', LucideIcons.zap, () {
            showDialog(
                context: context, builder: (_) => const QuickAddDialog());
          }),
        ]);
      },
    );
  }

  void _showFilterModal(
    List<String> addresses,
    Map<String, int> counts,
    LoanProvider provider,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    _searchFilterCtrl.clear();
    String filterQuery = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final filteredOptions = addresses.where((a) {
              if (filterQuery.trim().isEmpty) return true;
              return a.toLowerCase().contains(filterQuery.toLowerCase().trim());
            }).toList();
            final accent = AppColors.accentFor(isDark);

            return GlassModalSheet(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.85,
              ),
              borderRadius: 26,
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 12),
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.tertiaryText(isDark)
                          .withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color:
                                accent.withValues(alpha: isDark ? 0.16 : 0.10),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            LucideIcons.slidersHorizontal,
                            size: 18,
                            color: accent,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Filters',
                                style: AppTypography.sectionHeading(
                                  color: AppColors.primaryText(isDark),
                                  fontSize: 17,
                                ),
                              ),
                              Text(
                                '${addresses.length} addresses available',
                                style: AppTypography.secondary(
                                  color: AppColors.secondaryText(isDark),
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_selectedAddress != null || _filter10PlusDays)
                          TextButton(
                            onPressed: () {
                              AppKeyboardController.instance.hide();
                              setState(() {
                                _selectedAddress = null;
                                _filter10PlusDays = false;
                              });
                              Navigator.pop(ctx);
                            },
                            child: Text(
                              'Reset',
                              style:
                                  TextStyle(color: AppColors.errorFor(isDark)),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (addresses.length > 4)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: TextField(
                        controller: _searchFilterCtrl,
                        focusNode: _searchFilterFocusNode,
                        keyboardType:
                            AppKeyboardController.instance.useNativeKeyboard
                                ? TextInputType.text
                                : TextInputType.none,
                        showCursor: true,
                        onTap: () {
                          if (!AppKeyboardController
                              .instance.useNativeKeyboard) {
                            AppKeyboardController.instance.attach(
                              controller: _searchFilterCtrl,
                              focusNode: _searchFilterFocusNode,
                              type: AppKeyboardType.text,
                              action: AppKeyboardAction.search,
                              label: 'Search addresses',
                              onChanged: (val) =>
                                  setModalState(() => filterQuery = val),
                              onAction: () =>
                                  AppKeyboardController.instance.hide(),
                            );
                          }
                        },
                        onChanged: (val) =>
                            setModalState(() => filterQuery = val),
                        decoration: InputDecoration(
                          hintText: 'Search addresses...',
                          prefixIcon: const Icon(LucideIcons.search, size: 18),
                          suffixIcon: filterQuery.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Clear address search',
                                  icon: const Icon(LucideIcons.x, size: 16),
                                  onPressed: () {
                                    _searchFilterCtrl.clear();
                                    setModalState(() => filterQuery = '');
                                  },
                                )
                              : null,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 12,
                            horizontal: 14,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    title: Text(
                      '10+ Days Without Payment',
                      style: AppTypography.borrowerName(
                        color: AppColors.primaryText(isDark),
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      'Show borrowers with no payments in 10+ days',
                      style: AppTypography.secondary(
                        color: AppColors.secondaryText(isDark),
                        fontSize: 12,
                      ),
                    ),
                    value: _filter10PlusDays,
                    activeThumbColor: accent,
                    onChanged: (val) {
                      setState(() => _filter10PlusDays = val);
                      setModalState(() {});
                    },
                    secondary: Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: _filter10PlusDays
                            ? AppColors.accent
                            : AppColors.insetSurface(isDark),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        LucideIcons.calendarClock,
                        size: 16,
                        color: _filter10PlusDays
                            ? Colors.white
                            : AppColors.secondaryText(isDark),
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      children: [
                        ListTile(
                          leading: Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: _selectedAddress == null
                                  ? AppColors.accent
                                  : AppColors.insetSurface(isDark),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              LucideIcons.layoutGrid,
                              size: 16,
                              color: _selectedAddress == null
                                  ? Colors.white
                                  : AppColors.secondaryText(isDark),
                            ),
                          ),
                          title: Text(
                            'All Addresses',
                            style: TextStyle(
                              fontWeight: _selectedAddress == null
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: _selectedAddress == null
                                  ? accent
                                  : AppColors.primaryText(isDark),
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${provider.borrowers.length}',
                                style: AppTypography.secondary(
                                  color: AppColors.tertiaryText(isDark),
                                  fontSize: 12.5,
                                ).copyWith(
                                  fontFeatures: AppTypography.tabularFeatures,
                                ),
                              ),
                              if (_selectedAddress == null) ...[
                                const SizedBox(width: 8),
                                Icon(LucideIcons.check,
                                    size: 18, color: accent),
                              ],
                            ],
                          ),
                          onTap: () {
                            AppKeyboardController.instance.hide();
                            setState(() => _selectedAddress = null);
                            Navigator.pop(ctx);
                          },
                        ),
                        ...filteredOptions.map((addr) {
                          final isSelected = _selectedAddress != null &&
                              _selectedAddress!.toLowerCase() ==
                                  addr.toLowerCase();
                          final count = counts[addr] ?? 0;

                          return ListTile(
                            leading: Container(
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? AppColors.accent
                                    : AppColors.insetSurface(isDark),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                LucideIcons.mapPin,
                                size: 16,
                                color: isSelected
                                    ? Colors.white
                                    : AppColors.secondaryText(isDark),
                              ),
                            ),
                            title: Text(
                              addr,
                              style: TextStyle(
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: isSelected
                                    ? accent
                                    : AppColors.primaryText(isDark),
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.insetSurface(isDark),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '$count',
                                    style: AppTypography.status(
                                      color: AppColors.secondaryText(isDark),
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ),
                                if (isSelected) ...[
                                  const SizedBox(width: 8),
                                  Icon(LucideIcons.check,
                                      size: 18, color: accent),
                                ],
                              ],
                            ),
                            onTap: () {
                              AppKeyboardController.instance.hide();
                              setState(() {
                                _selectedAddress = isSelected ? null : addr;
                              });
                              Navigator.pop(ctx);
                            },
                          );
                        }),
                        if (filteredOptions.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 32),
                            child: Center(
                              child: Text(
                                "No addresses matching '$filterQuery'",
                                style: AppTypography.secondary(
                                  color: AppColors.tertiaryText(isDark),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildTabs(
    int collect,
    int paid,
    int completed,
    int dummy, {
    required double horizontalPad,
    required bool pinned,
  }) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    // Match the borrower card's 46px content + 24px vertical padding, even at large text sizes.
    final cardHeight = 46.0 * textScale.clamp(1.0, 1.35) + 24.0;
    final pillTextExtra = (textScale - 1.0).clamp(0.0, 0.8) * 16.0;
    return SlidingGlassPillBar(
      margin: EdgeInsets.fromLTRB(horizontalPad, 0, horizontalPad, 8),
      height: cardHeight - pillTextExtra,
      borderRadius: 24,
      blur: 22,
      // Keep the same control height but remove the visual top inset when
      // pinned. The actual tab touch surface starts at the status-bar edge.
      trackPadding: pinned
          ? const EdgeInsets.fromLTRB(5, 0, 5, 10)
          : const EdgeInsets.all(5),
      badgeFontSize: 16.0,
      labelFontSize: 12.5,
      selectedIndex: _tab,
      onChanged: (index) => setState(() => _tab = index),
      items: [
        SlidingGlassPillItem(label: 'Collect', badgeText: '$collect'),
        SlidingGlassPillItem(label: 'Paid', badgeText: '$paid'),
        SlidingGlassPillItem(label: 'Closed', badgeText: '$completed'),
        SlidingGlassPillItem(label: 'Inactive', badgeText: '$dummy'),
      ],
    );
  }

  Widget _buildDismissibleCard(
    BuildContext context,
    dynamic b,
    LoanProvider provider,
  ) {
    final isPaid = provider.paidTodayIds.contains(b.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: Dismissible(
        key: Key('borrower_${b.id}'),
        direction: DismissDirection.startToEnd,
        confirmDismiss: (dir) async {
          if (BackupFreshnessService.isReadOnlyMode.value) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Cannot record payment in Read Only Mode'),
                backgroundColor: AppColors.error,
              ),
            );
            return false;
          }
          return await _handleQuickPay(context, b);
        },
        background: Container(
          decoration: BoxDecoration(
            color: AppColors.accent,
            borderRadius: BorderRadius.circular(24),
          ),
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.only(left: 20),
          child: Row(
            children: [
              Icon(
                isPaid ? LucideIcons.check : LucideIcons.checkCircle,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: 10),
              Text(
                isPaid ? 'Done ✓' : 'Quick Pay',
                style: AppTypography.label(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        child: _borrowerCard(b, provider),
      ),
    );
  }

  Widget _borrowerCard(dynamic b, LoanProvider provider) {
    final balance = b.totalBalance;
    final due = balance > 0;
    final isPaid = provider.paidTodayIds.contains(b.id);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryColor = AppColors.secondaryText(isDark);
    final dueRed = AppColors.errorFor(isDark);
    final amberColor = AppColors.warningFor(isDark);
    final accentColor = AppColors.accentFor(isDark);

    final paidCount = provider.paidLoanCountsToday[b.id] ?? 0;
    final totalCount = provider.todayLoanCounts[b.id] ?? b.loanCount;
    final hasMultipleLoans = totalCount > 1;
    final isOverdue = b.overdueStatus == 'OVERDUE';
    final isNoPay10Plus = !isPaid && due && (b.daysSinceLastPayment ?? 0) >= 10;

    final addrText = (b.address as String?)?.trim() ?? '';

    final statusPills = <Widget>[];
    if (b.isDummy) {
      statusPills.add(_BorrowerStatusChip(
        label: 'Inactive',
        color: secondaryColor,
      ));
    } else if (b.isClosed || balance <= 0) {
      statusPills.add(_BorrowerStatusChip(
        label: 'Closed',
        color: accentColor,
      ));
    } else {
      if (isOverdue) {
        statusPills.add(_BorrowerStatusChip(
          label: '${b.loanAgeDays}d due',
          color: dueRed,
        ));
      }
      if (isNoPay10Plus) {
        statusPills.add(_BorrowerStatusChip(
          label: '${b.daysSinceLastPayment}d no pay',
          color: amberColor,
        ));
      }
      if (isPaid && statusPills.isEmpty) {
        statusPills.add(_BorrowerStatusChip(
          label: 'Collected',
          color: accentColor,
        ));
      }
    }

    if (hasMultipleLoans) {
      statusPills.add(_BorrowerStatusChip(
        label: '$paidCount/$totalCount',
        color: secondaryColor,
      ));
    }

    final badgeBg = isDark
        ? AppColors.accentLight.withValues(alpha: 0.16)
        : const Color(0xFFE4F2EC);
    final badgeFg = isDark ? AppColors.accentLight : AppColors.accent;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final uniformContentHeight = 46.0 * textScale.clamp(1.0, 1.35);

    final Widget? statusPillsRow = statusPills.isEmpty
        ? null
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (int i = 0; i < statusPills.length; i++) ...[
                if (i > 0) const SizedBox(width: 5),
                statusPills[i],
              ],
            ],
          );

    return GlassCard(
      blur: 10,
      borderRadius: 24,
      color: isDark
          ? const Color(0xFF182822).withValues(alpha: 0.60)
          : Colors.white.withValues(alpha: 0.72),
      border: Border.all(
        color: isDark
            ? Colors.white.withValues(alpha: 0.11)
            : (_isSearchOpen
                ? const Color(0xFFDCE5DF)
                : Colors.white.withValues(alpha: 0.85)),
        width: 0.8,
      ),
      boxShadow: [
        BoxShadow(
          color: isDark
              ? Colors.black.withValues(alpha: 0.22)
              : const Color(0xFF0F241D).withValues(alpha: 0.045),
          blurRadius: 10,
          blurStyle: BlurStyle.outer,
          offset: Offset.zero,
        ),
      ],
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => BorrowerLoansScreen(borrower: b),
          ),
        );
        if (mounted) provider.loadBorrowers();
      },
      child: SizedBox(
        height: uniformContentHeight,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Left: Circular pale-green borrower code badge
            Container(
              width: 42,
              height: 42,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: badgeBg,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    b.displayBorrowerCode,
                    style: AppTypography.status(
                      color: badgeFg,
                      fontSize: 15.0,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),

            // Right: Uniform fixed-height two-row body (long names scale down to fit)
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Row 1: Single-line auto-scaling borrower name + Right-aligned bold balance
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              b.name,
                              maxLines: 1,
                              style: AppTypography.borrowerName(
                                color: AppColors.primaryText(isDark),
                                fontSize: 16.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 116),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            fmtINR(balance),
                            style: AppTypography.amountList(
                              color: due ? dueRed : accentColor,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  // Row 2: Always single-line compact row for address and/or status chips
                  if (addrText.isNotEmpty || statusPillsRow != null) ...[
                    const SizedBox(height: 3),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: addrText.isEmpty
                              ? const SizedBox.shrink()
                              : Text(
                                  addrText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.secondary(
                                    color: secondaryColor,
                                    fontSize: 12.2,
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                        ),
                        if (statusPillsRow != null) ...[
                          if (addrText.isNotEmpty) const SizedBox(width: 8),
                          Flexible(
                            flex: addrText.isEmpty ? 0 : 1,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: statusPillsRow,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<bool> _handleQuickPay(BuildContext context, dynamic b) async {
    if (b == null || b.id == null) return false;
    final double bal = (b.totalBalance as num?)?.toDouble() ?? 0.0;
    if (bal <= 0) return false;

    try {
      if (!context.mounted) return false;

      final provider = context.read<LoanProvider>();
      final activeLoans = (await provider.getLoans(b.id ?? 0))
          .where((l) => l.status == 'active')
          .toList();

      if (activeLoans.isEmpty) {
        debugPrint('Quick Pay: Borrower has no active loans.');
        return false;
      }

      final paidTodayLoanIds = await provider.getLoanIdsPaidToday(b.id ?? 0);

      if (!context.mounted) return false;

      final result = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (ctx) => _QuickPayDialog(
          borrower: b,
          activeLoans: activeLoans,
          paidTodayLoanIds: paidTodayLoanIds,
        ),
      );

      if (result != null && context.mounted) {
        final loanId = result['loanId'] as int;
        final amount = result['amount'] as double;

        await context.read<LoanProvider>().addPayment(Payment(
              loanId: loanId,
              amount: amount,
              paymentDate: DateTime.now(),
              notes: 'Quick Pay (Swipe)',
            ));

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${fmtINR(amount)} recorded for ${b.name}'),
              backgroundColor: AppColors.accent,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Quick Pay Exception caught: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error performing Quick Pay: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
    return false;
  }

  Widget _emptyState() {
    final hasFilter =
        _selectedAddress != null || _query.isNotEmpty || _filter10PlusDays;
    final tabTitles = [
      'No pending collections',
      'No payments recorded today',
      'No closed loans',
      'No inactive borrowers',
    ];
    final tabSubtitles = [
      'All active borrowers have paid today, or add a new borrower using +.',
      'Collected payments for today will appear here.',
      'Borrowers whose loans are fully settled appear here.',
      'Borrowers moved to inactive storage appear here.',
    ];

    if (hasFilter) {
      return AppEmptyState(
        icon:
            _selectedAddress != null ? LucideIcons.mapPin : LucideIcons.searchX,
        title: _selectedAddress != null
            ? "No borrowers in '$_selectedAddress'"
            : 'No matching borrowers',
        subtitle: 'Adjust your search query or reset active filters.',
        actionLabel: 'Clear Filters',
        actionIcon: LucideIcons.x,
        onAction: _clearAllFilters,
      );
    }

    return AppEmptyState(
      icon: LucideIcons.users,
      title: tabTitles[_tab],
      subtitle: tabSubtitles[_tab],
    );
  }

  List<T> _collectSafe<T>(List<T> list) => List<T>.from(list);
}

class _HeaderIconButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final bool isActive;
  final bool showBadgeDot;
  final VoidCallback onPressed;

  const _HeaderIconButton({
    required this.tooltip,
    required this.icon,
    required this.isActive,
    required this.onPressed,
    this.showBadgeDot = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = AppColors.accentFor(isDark);

    return Tooltip(
      message: tooltip,
      child: Material(
        color: isActive
            ? accent.withValues(alpha: isDark ? 0.18 : 0.11)
            : AppColors.glassSurface(isDark),
        shape: CircleBorder(
          side: BorderSide(
            color: isActive
                ? accent.withValues(alpha: 0.35)
                : AppColors.subtleBorder(isDark),
            width: 1,
          ),
        ),
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Stack(
              alignment: Alignment.center,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 0.80, end: 1.0).animate(anim),
                      child: child,
                    ),
                  ),
                  child: Icon(
                    icon,
                    key: ValueKey(icon),
                    size: 19,
                    color: isActive ? accent : AppColors.primaryText(isDark),
                  ),
                ),
                if (showBadgeDot)
                  Positioned(
                    right: 9,
                    top: 9,
                    child: Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: accent,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.canvasColor(isDark),
                          width: 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroSummaryPill extends StatelessWidget {
  final String label;
  final IconData icon;

  const _HeroSummaryPill({
    required this.label,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.20),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: Colors.white.withValues(alpha: 0.9)),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.status(
                color: Colors.white.withValues(alpha: 0.92),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActiveFilterPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onRemove;

  const _ActiveFilterPill({
    required this.icon,
    required this.label,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = AppColors.accentFor(isDark);

    return Material(
      color: accent.withValues(alpha: isDark ? 0.16 : 0.10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(
          color: accent.withValues(alpha: 0.26),
          width: 1,
        ),
      ),
      child: InkWell(
        onTap: onRemove,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.fromLTRB(12, 6, 10, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: accent),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.label(
                    color: accent,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Icon(LucideIcons.x, size: 14, color: accent),
            ],
          ),
        ),
      ),
    );
  }
}

class _BorrowerStatusChip extends StatelessWidget {
  final String label;
  final Color color;

  const _BorrowerStatusChip({
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.status(
          color: color,
          fontSize: 11.0,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _QuickPayDialog extends StatefulWidget {
  final Borrower borrower;
  final List<Loan> activeLoans;
  final Set<int> paidTodayLoanIds;

  const _QuickPayDialog({
    required this.borrower,
    required this.activeLoans,
    required this.paidTodayLoanIds,
  });

  @override
  State<_QuickPayDialog> createState() => _QuickPayDialogState();
}

class _QuickPayDialogState extends State<_QuickPayDialog> {
  late final TextEditingController _amountCtrl;
  late final FocusNode _amountFocus;
  int? _selectedLoanId;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController();
    _amountFocus = FocusNode();
    _selectedLoanId =
        widget.activeLoans.length == 1 ? widget.activeLoans.first.id : null;

    if (_selectedLoanId != null) {
      final l = widget.activeLoans.first;
      if (l.installmentDays != null && l.installmentDays! > 0) {
        _amountCtrl.text =
            (l.totalDue() / l.installmentDays!).toStringAsFixed(0);
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.activeLoans.length == 1) {
        if (AppKeyboardController.instance.useNativeKeyboard) {
          _amountFocus.requestFocus();
        } else {
          AppKeyboardController.instance.attach(
            controller: _amountCtrl,
            focusNode: _amountFocus,
            type: AppKeyboardType.number,
            action: AppKeyboardAction.done,
            onAction: _onConfirm,
            label: 'Amount (₹)',
          );
        }
      }
    });
  }

  @override
  void dispose() {
    AppKeyboardController.instance.hide();
    _amountCtrl.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  void _onConfirm() {
    if (_selectedLoanId == null) return;
    final amt = double.tryParse(_amountCtrl.text);
    if (amt != null && amt > 0) {
      AppKeyboardController.instance.hide();
      Navigator.pop(context, {'loanId': _selectedLoanId, 'amount': amt});
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AlertDialog(
      title: Text(
        'Quick Pay: ${widget.borrower.name}',
        style: AppTypography.sectionHeading(
          color: AppColors.primaryText(isDark),
          fontSize: 17,
        ),
      ),
      actionsOverflowButtonSpacing: 8,
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.activeLoans.length > 1) ...[
              Text(
                'Select Loan',
                style: AppTypography.label(
                  color: AppColors.secondaryText(isDark),
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 8),
              RadioGroup<int>(
                groupValue: _selectedLoanId,
                onChanged: (val) {
                  setState(() {
                    _selectedLoanId = val;
                    final l = widget.activeLoans.firstWhere(
                      (l) => (l.id ?? 0) == val,
                      orElse: () => widget.activeLoans.first,
                    );
                    if (l.installmentDays != null && l.installmentDays! > 0) {
                      _amountCtrl.text = (l.totalDue() / l.installmentDays!)
                          .toStringAsFixed(0);
                    } else {
                      _amountCtrl.text = '';
                    }
                  });
                },
                child: Column(
                  children: widget.activeLoans.map((l) {
                    final isLoanPaidToday =
                        widget.paidTodayLoanIds.contains(l.id);
                    return RadioListTile<int>(
                      value: l.id ?? 0,
                      contentPadding: EdgeInsets.zero,
                      title: Row(
                        children: [
                          Flexible(
                            child: Text(
                              'Loan: ${fmtINR(l.loanAmount)}',
                              style: AppTypography.borrowerName(
                                color: AppColors.primaryText(isDark),
                                fontSize: 14.5,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isLoanPaidToday) ...[
                            const SizedBox(width: 8),
                            Icon(
                              LucideIcons.checkCircle,
                              color: AppColors.successFor(isDark),
                              size: 16,
                            ),
                          ],
                        ],
                      ),
                      subtitle: Text(
                        'Date: ${DateFormat('dd MMM').format(l.loanDate)}',
                        style: AppTypography.secondary(
                          color: AppColors.secondaryText(isDark),
                          fontSize: 12,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const Divider(),
              const SizedBox(height: 8),
            ],
            Text(
              'Amount Received',
              style: AppTypography.label(
                color: AppColors.secondaryText(isDark),
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 10),
            AppTextFormField(
              controller: _amountCtrl,
              focusNode: _amountFocus,
              keyboardType: AppKeyboardType.number,
              textInputAction: AppKeyboardAction.done,
              autofocus: widget.activeLoans.length == 1,
              labelText: 'Amount (₹)',
              prefixIcon: LucideIcons.indianRupee,
              onFieldSubmitted: _onConfirm,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            AppKeyboardController.instance.hide();
            Navigator.pop(context);
          },
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _selectedLoanId == null ? null : _onConfirm,
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(110, 44),
          ),
          child: const Text('Confirm'),
        ),
      ],
    );
  }
}
