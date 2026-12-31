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
import '../widgets/glass_card.dart';
import '../widgets/sliding_glass_pill_bar.dart';
import '../widgets/sync_status_indicator.dart';
import 'borrower_loans_screen.dart';
import '../services/backup_freshness_service.dart';
import '../widgets/app_keyboard/app_keyboard.dart';
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  bool _isSearchOpen = false;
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
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocusNode.dispose();
    _searchFilterCtrl.dispose();
    _searchFilterFocusNode.dispose();
    super.dispose();
  }



  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Consumer<LoanProvider>(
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
              final codeNum = int.tryParse(displayCode) ?? int.tryParse(code);
              final isExactCodeMatch = (codeNum != null && codeNum == queryNum) ||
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
          final matchingClosed = completedList.where(matchesFilter).toList();
          final matchingDummy = dummyList.where(matchesFilter).toList();

          final tabMatches = [
            _collectSafe(matchingCollect),
            _collectSafe(matchingPaid),
            _collectSafe(matchingClosed),
            _collectSafe(matchingDummy)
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
              if (matchingCollect.isNotEmpty) otherTabsWithMatches.add('Collect (${matchingCollect.length})');
              if (matchingPaid.isNotEmpty) otherTabsWithMatches.add('Paid (${matchingPaid.length})');
              if (matchingClosed.isNotEmpty) otherTabsWithMatches.add('Closed (${matchingClosed.length})');
              if (matchingDummy.isNotEmpty) otherTabsWithMatches.add('Inactive (${matchingDummy.length})');
              crossTabMessage = 'No results in ${tabNames[_tab]}. Found: ${otherTabsWithMatches.join(', ')}';
            } else {
              items = [];
            }
          } else {
            items = tabMatches;
          }

          final bottomClearance = MediaQuery.of(context).padding.bottom + 156.0;

          return Consumer<LoanProvider>(
            key: ValueKey<int>(_tab),
            builder: (context, provider, _) {
                return RefreshIndicator(
                  color: AppColors.accent,
                  backgroundColor: Theme.of(context).colorScheme.surface,
                  onRefresh: () async {
                    await BackupFreshnessService().checkFreshness();
                    await provider.loadBorrowers();
                  },
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    child: CustomScrollView(
                      slivers: [
                        SliverToBoxAdapter(
                          child: _buildHeader(
                            todayCollection,
                            allAddresses,
                            addressCounts,
                            provider,
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: _buildTabs(
                            _query.trim().isNotEmpty ? matchingCollect.length : collectList.length,
                            _query.trim().isNotEmpty ? matchingPaid.length : paidList.length,
                            _query.trim().isNotEmpty ? matchingClosed.length : completedList.length,
                            _query.trim().isNotEmpty ? matchingDummy.length : dummyList.length,
                          ),
                        ),
                      if (isCrossTab && crossTabMessage != null)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              decoration: BoxDecoration(
                                color: AppColors.accent.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppColors.accent.withValues(alpha: 0.25)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(LucideIcons.info, size: 16, color: AppColors.accent),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      crossTabMessage,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.accent,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (items.isEmpty)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Padding(
                            padding: EdgeInsets.only(bottom: bottomClearance),
                            child: _emptyState(),
                          ),
                        )
                      else
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(16, 6, 16, bottomClearance),
                          sliver: SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (_, i) {
                                final b = items[i];
                                return _buildDismissibleCard(context, b, provider);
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
            );
        },
      ),
    );
  }

  Widget _buildHeader(
    double today,
    List<String> addresses,
    Map<String, int> counts,
    LoanProvider provider,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight;
    final hasActiveFilter = (_selectedAddress != null && _selectedAddress!.isNotEmpty) || _filter10PlusDays;
    final dateLabel = DateFormat('EEE, d MMM yyyy').format(DateTime.now());

    return Padding(
      padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 10, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top bar: Compact Date & Day on left, Search & Filter icons on right
          Row(
            children: [
              Expanded(
                child: Text(
                  dateLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.label(
                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Search',
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  setState(() {
                    _isSearchOpen = !_isSearchOpen;
                    if (_isSearchOpen) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (!mounted) return;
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
                    } else {
                      _searchCtrl.clear();
                      _query = '';
                      _searchFocusNode.unfocus();
                      AppKeyboardController.instance.hide();
                    }
                  });
                },
                icon: Icon(
                  _isSearchOpen ? LucideIcons.searchX : LucideIcons.search,
                  size: 21,
                  color: _isSearchOpen || _query.isNotEmpty
                      ? (isDark ? AppColors.accentLight : AppColors.accent)
                      : theme.colorScheme.onSurface,
                ),
              ),
              if (addresses.isNotEmpty || hasActiveFilter)
                IconButton(
                  tooltip: 'Filter',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _showFilterModal(addresses, counts, provider),
                  icon: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Icon(
                        LucideIcons.slidersHorizontal,
                        size: 21,
                        color: hasActiveFilter
                            ? (isDark ? AppColors.accentLight : AppColors.accent)
                            : theme.colorScheme.onSurface,
                      ),
                      if (hasActiveFilter)
                        Positioned(
                          right: -2,
                          top: -2,
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: AppColors.accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),

          // Expandable Search Field
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: _isSearchOpen
                ? Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 10),
                    child: GlassCard(
                      borderRadius: 14,
                      blur: 14,
                      padding: EdgeInsets.zero,
                      child: TextField(
                        controller: _searchCtrl,
                        focusNode: _searchFocusNode,
                        autofocus: AppKeyboardController.instance.useNativeKeyboard,
                        keyboardType: AppKeyboardController.instance.useNativeKeyboard
                            ? TextInputType.text
                            : TextInputType.none,
                        showCursor: true,
                        style: TextStyle(fontSize: 14, color: theme.colorScheme.onSurface),
                        onTap: () {
                          if (!AppKeyboardController.instance.useNativeKeyboard) {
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
                          prefixIcon: const Icon(LucideIcons.search, size: 18),
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(vertical: 12),
                          suffixIcon: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_query.isNotEmpty)
                                IconButton(
                                  tooltip: 'Clear',
                                  icon: const Icon(LucideIcons.x, size: 16),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _query = '');
                                  },
                                ),
                              IconButton(
                                tooltip: 'Close search',
                                icon: const Icon(LucideIcons.chevronUp, size: 18),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  _searchFocusNode.unfocus();
                                  AppKeyboardController.instance.hide();
                                  setState(() {
                                    _query = '';
                                    _isSearchOpen = false;
                                  });
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),

          const SizedBox(height: 12),

          // Larger Floating Frosted-Emerald Collection Tile
          GlassCard(
            borderRadius: 28,
            blur: 18,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 26),
            gradient: AppColors.primaryGradient,
            border: Border.all(
              color: Colors.white.withValues(alpha: isDark ? 0.16 : 0.28),
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.accent.withValues(alpha: isDark ? 0.30 : 0.22),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Today's Collection",
                        style: AppTypography.label(
                          color: Colors.white.withValues(alpha: 0.90),
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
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
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                const SyncStatusIndicator(compact: true, onEmeraldSurface: true),
              ],
            ),
          ),

          // Active Filter Chips (when applied)
          if (hasActiveFilter) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (_selectedAddress != null && _selectedAddress!.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderColor, width: 0.7),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.mapPin, size: 12, color: AppColors.accent),
                        const SizedBox(width: 5),
                        Text(
                          _selectedAddress!,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.accent,
                          ),
                        ),
                        const SizedBox(width: 6),
                        GestureDetector(
                          onTap: () => setState(() => _selectedAddress = null),
                          child: const Icon(LucideIcons.x, size: 13, color: AppColors.accent),
                        ),
                      ],
                    ),
                  ),
                if (_filter10PlusDays)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderColor, width: 0.7),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          '10+ days no pay',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.accent,
                          ),
                        ),
                        const SizedBox(width: 6),
                        GestureDetector(
                          onTap: () => setState(() => _filter10PlusDays = false),
                          child: const Icon(LucideIcons.x, size: 13, color: AppColors.accent),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _showFilterModal(List<String> addresses, Map<String, int> counts, LoanProvider provider) {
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

            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.85,
              ),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1A231F) : Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 12),
                  // Drag handle
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white24 : Colors.black12,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Title & Clear
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(LucideIcons.mapPin, size: 18, color: AppColors.accent),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "Filters",
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : const Color(0xFF15221B),
                                ),
                              ),
                              Text(
                                "${addresses.length} addresses available",
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark ? const Color(0xFF8FA89A) : const Color(0xFF5A7A68),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_selectedAddress != null)
                          TextButton(
                            onPressed: () {
                              AppKeyboardController.instance.hide();
                              setState(() => _selectedAddress = null);
                              Navigator.pop(ctx);
                            },
                            child: const Text("Clear", style: TextStyle(color: AppColors.error)),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  // Search within addresses
                  if (addresses.length > 4)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: TextField(
                        controller: _searchFilterCtrl,
                        focusNode: _searchFilterFocusNode,
                        keyboardType: AppKeyboardController.instance.useNativeKeyboard
                            ? TextInputType.text
                            : TextInputType.none,
                        showCursor: true,
                        onTap: () {
                          if (!AppKeyboardController.instance.useNativeKeyboard) {
                            AppKeyboardController.instance.attach(
                              controller: _searchFilterCtrl,
                              focusNode: _searchFilterFocusNode,
                              type: AppKeyboardType.text,
                              action: AppKeyboardAction.search,
                              label: 'Search addresses',
                              onChanged: (val) => setModalState(() => filterQuery = val),
                              onAction: () => AppKeyboardController.instance.hide(),
                            );
                          }
                        },
                        onChanged: (val) => setModalState(() => filterQuery = val),
                        decoration: InputDecoration(
                          hintText: "Search addresses...",
                          prefixIcon: const Icon(LucideIcons.search, size: 18),
                          suffixIcon: filterQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(LucideIcons.x, size: 16),
                                  onPressed: () {
                                    _searchFilterCtrl.clear();
                                    setModalState(() => filterQuery = '');
                                  },
                                )
                              : null,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(vertical: 10),
                          filled: true,
                          fillColor: isDark ? const Color(0xFF141C18) : const Color(0xFFF2F6F4),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  
                  // 10+ Days Filter Toggle
                  SwitchListTile(
                    title: const Text(
                      "10+ Days Without Payment",
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),
                    subtitle: const Text(
                      "Show borrowers with no payments in 10+ days",
                      style: TextStyle(fontSize: 12),
                    ),
                    value: _filter10PlusDays,
                    activeThumbColor: AppColors.accent,
                    onChanged: (val) {
                      setState(() => _filter10PlusDays = val);
                      setModalState(() {});
                    },
                    secondary: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: _filter10PlusDays
                            ? AppColors.accent
                            : (isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05)),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        LucideIcons.calendarClock,
                        size: 16,
                        color: _filter10PlusDays
                            ? Colors.white
                            : (isDark ? Colors.white70 : Colors.black54),
                      ),
                    ),
                  ),
                  
                  const Divider(height: 1),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      children: [
                        // "All Addresses" option
                        ListTile(
                          leading: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: _selectedAddress == null
                                  ? AppColors.accent
                                  : (isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05)),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              LucideIcons.layoutGrid,
                              size: 16,
                              color: _selectedAddress == null
                                  ? Colors.white
                                  : (isDark ? Colors.white70 : Colors.black54),
                            ),
                          ),
                          title: Text(
                            "All Addresses",
                            style: TextStyle(
                              fontWeight: _selectedAddress == null ? FontWeight.bold : FontWeight.w500,
                              color: _selectedAddress == null
                                  ? AppColors.accent
                                  : (isDark ? Colors.white : Colors.black87),
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                "${provider.borrowers.length}",
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark ? Colors.white38 : Colors.black38,
                                ),
                              ),
                              if (_selectedAddress == null) ...[
                                const SizedBox(width: 8),
                                const Icon(LucideIcons.check, size: 18, color: AppColors.accent),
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
                              _selectedAddress!.toLowerCase() == addr.toLowerCase();
                          final count = counts[addr] ?? 0;

                          return ListTile(
                            leading: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? AppColors.accent
                                    : (isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05)),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                LucideIcons.mapPin,
                                size: 16,
                                color: isSelected
                                    ? Colors.white
                                    : (isDark ? Colors.white70 : Colors.black54),
                              ),
                            ),
                            title: Text(
                              addr,
                              style: TextStyle(
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                color: isSelected
                                    ? AppColors.accent
                                    : (isDark ? Colors.white : Colors.black87),
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    "$count ${count == 1 ? 'borrower' : 'borrowers'}",
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isDark ? Colors.white70 : Colors.black54,
                                    ),
                                  ),
                                ),
                                if (isSelected) ...[
                                  const SizedBox(width: 8),
                                  const Icon(LucideIcons.check, size: 18, color: AppColors.accent),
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
                                style: TextStyle(
                                  color: isDark ? Colors.white38 : Colors.black38,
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

  Widget _buildTabs(int collect, int paid, int completed, int dummy) {
    return SlidingGlassPillBar(
      margin: const EdgeInsets.fromLTRB(16, 2, 16, 10),
      height: 62,
      borderRadius: 28,
      blur: 20,
      trackPadding: const EdgeInsets.all(5),
      badgeFontSize: 16.5,
      labelFontSize: 13.0,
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

  Widget _buildDismissibleCard(BuildContext context, dynamic b, LoanProvider provider) {
    final isPaid = provider.paidTodayIds.contains(b.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      child: Dismissible(
        key: Key('borrower_${b.id}'),
        direction: DismissDirection.startToEnd,
        confirmDismiss: (dir) async {
          if (BackupFreshnessService.isReadOnlyMode.value) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text("Cannot record payment in Read Only Mode"),
                backgroundColor: AppColors.error,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            );
            return false;
          }
          return await _handleQuickPay(context, b);
        },
        background: Container(
          decoration: BoxDecoration(
            color: AppColors.accent,
            borderRadius: BorderRadius.circular(18),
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
                isPaid ? "Done ✓" : "Quick Pay",
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryColor =
        isDark ? const Color(0xFFBAC8C2) : const Color(0xFF4B5E56);
    final dueRed =
        isDark ? const Color(0xFFF87171) : const Color(0xFFAE3434);
    final amberColor =
        isDark ? const Color(0xFFFBBF24) : const Color(0xFF9A5B06);

    // Existing conditions preserved
    final paidCount = provider.paidLoanCountsToday[b.id] ?? 0;
    final totalCount = provider.todayLoanCounts[b.id] ?? b.loanCount;
    final hasMultipleLoans = totalCount > 1;
    final isOverdue = b.overdueStatus == 'OVERDUE';
    final isNoPay10Plus = !isPaid && due && (b.daysSinceLastPayment ?? 0) >= 10;

    // Line 2: address only (phone removed from list to give space for name)
    final addrText = (b.address as String?)?.trim() ?? '';

    // Build Line 3: overdue & no-pay or lifecycle status (only when relevant)
    final statusSpans = <InlineSpan>[];
    if (b.isDummy) {
      statusSpans.add(TextSpan(
        text: 'Inactive',
        style: AppTypography.status(color: secondaryColor),
      ));
    } else if (b.isClosed || balance <= 0) {
      statusSpans.add(TextSpan(
        text: 'Closed',
        style: AppTypography.status(
          color: isDark ? AppColors.accentLight : AppColors.accent,
        ),
      ));
    } else {
      if (isOverdue) {
        statusSpans.add(TextSpan(
          text: '${b.loanAgeDays}d due',
          style: AppTypography.status(color: dueRed),
        ));
      }
      if (isNoPay10Plus) {
        if (statusSpans.isNotEmpty) {
          statusSpans.add(TextSpan(
            text: '  ·  ',
            style: AppTypography.status(color: secondaryColor),
          ));
        }
        statusSpans.add(TextSpan(
          text: '${b.daysSinceLastPayment}d no pay',
          style: AppTypography.status(color: amberColor),
        ));
      }
      if (isPaid && statusSpans.isEmpty) {
        statusSpans.add(TextSpan(
          text: 'Collected',
          style: AppTypography.status(
            color: isDark ? AppColors.accentLight : AppColors.accent,
          ),
        ));
      }
    }

    final codeColor = due
        ? dueRed
        : (isDark ? AppColors.accentLight : AppColors.accent);

    return GlassCard(
      enableBlur: false,
      borderRadius: 18,
      color: isDark
          ? const Color(0xFF1A2D26).withValues(alpha: 0.62)
          : Colors.white.withValues(alpha: 0.56),
      border: Border.all(
        color: isDark
            ? Colors.white.withValues(alpha: 0.12)
            : AppColors.accent.withValues(alpha: 0.16),
        width: 1.0,
      ),
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => BorrowerLoansScreen(borrower: b),
            ),
          );
          if (mounted) provider.loadBorrowers();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Compact 38dp circular borrower code badge
              Container(
                width: 38,
                height: 38,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: codeColor.withValues(alpha: isDark ? 0.16 : 0.11),
                  border: Border.all(
                    color: codeColor.withValues(alpha: 0.28),
                    width: 1.0,
                  ),
                ),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      b.displayBorrowerCode,
                      style: AppTypography.amountList(
                        color: codeColor,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Line 1: full borrower name (maximum width for Tamil names)
                    Text(
                      b.name,
                      style: AppTypography.borrowerName(
                        color: theme.colorScheme.onSurface,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),

                    // Line 2: address
                    if (addrText.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        addrText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.secondary(
                          color: secondaryColor,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],

                    // Line 3: overdue & no-payment status (only when relevant)
                    if (statusSpans.isNotEmpty) ...[
                      const SizedBox(height: 2.5),
                      Text.rich(
                        TextSpan(children: statusSpans),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // Trailing: amount vertically centered in the middle of the borrower tile
              Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    fmtINR(balance),
                    style: AppTypography.amountList(
                      color: due
                          ? dueRed
                          : (isDark ? AppColors.accentLight : AppColors.accent),
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (hasMultipleLoans) ...[
                    const SizedBox(height: 2),
                    Text(
                      '$paidCount/$totalCount',
                      style: AppTypography.status(
                        color: secondaryColor,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ).copyWith(fontFeatures: AppTypography.tabularFeatures),
                    ),
                  ],
                ],
              ),
            ],
          ),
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
          .where((l) => l.status == 'active').toList();
      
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
              content: Text('₹$amount recorded for ${b.name}'),
              backgroundColor: AppColors.accent,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
    final hasFilter = _selectedAddress != null || _query.isNotEmpty;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            _selectedAddress != null ? LucideIcons.mapPin : LucideIcons.users,
            size: 64,
            color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.2),
          ),
          const SizedBox(height: 16),
          Text(
            _selectedAddress != null
                ? "No borrowers found in '$_selectedAddress'"
                : "No borrowers found",
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
              fontSize: 16,
            ),
          ),
          if (hasFilter) ...[
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () {
                setState(() {
                  _selectedAddress = null;
                  _query = '';
                  _searchCtrl.clear();
                });
              },
              icon: const Icon(LucideIcons.x, size: 14),
              label: const Text("Clear Filters"),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.accent,
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<T> _collectSafe<T>(List<T> list) => List<T>.from(list);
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
    _selectedLoanId = widget.activeLoans.length == 1 ? widget.activeLoans.first.id : null;

    if (_selectedLoanId != null) {
      final l = widget.activeLoans.first;
      if (l.installmentDays != null && l.installmentDays! > 0) {
        _amountCtrl.text = (l.totalDue() / l.installmentDays!).toStringAsFixed(0);
      }
    }

    // Attach keyboard once on initial build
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
    return AlertDialog(
      title: Text('Quick Pay: ${widget.borrower.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.activeLoans.length > 1) ...[
              const Text('Select Loan:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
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
                      _amountCtrl.text = (l.totalDue() / l.installmentDays!).toStringAsFixed(0);
                    } else {
                      _amountCtrl.text = '';
                    }
                  });
                },
                child: Column(
                  children: widget.activeLoans.map((l) {
                    final isLoanPaidToday = widget.paidTodayLoanIds.contains(l.id);
                    return RadioListTile<int>(
                      value: l.id ?? 0,
                      title: Row(
                        children: [
                          Text('Loan: ${fmtINR(l.loanAmount)}', style: const TextStyle(fontSize: 14)),
                          if (isLoanPaidToday) ...[
                            const SizedBox(width: 8),
                            const Icon(LucideIcons.checkCircle, color: Colors.white, size: 14),
                          ],
                        ],
                      ),
                      subtitle: Text(
                        'Date: ${DateFormat('dd MMM').format(l.loanDate)}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const Divider(),
            ],
            const Text('Amount Received:'),
            const SizedBox(height: 12),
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
          child: const Text('Confirm'),
        ),
      ],
    );
  }
}

