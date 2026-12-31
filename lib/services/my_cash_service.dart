import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/db_helper.dart';

/// Read-only snapshot of today's cash-affecting transactions.
class MyCashDailyTotals {
  final double collections;
  final double loansGiven;
  final double expenses;
  final double serviceCosts;

  const MyCashDailyTotals({
    this.collections = 0.0,
    this.loansGiven = 0.0,
    this.expenses = 0.0,
    this.serviceCosts = 0.0,
  });

  static const zero = MyCashDailyTotals();
}

/// Independent local storage and live calculator for the **My Cash** feature.
///
/// Expected Cash = Starting Cash + Collections − Loans Given − Expenses − Service Costs
/// (Investments are intentionally excluded; calculated balances are never persisted.)
class MyCashService extends ChangeNotifier {
  static final MyCashService instance = MyCashService();

  MyCashService({
    DateTime Function()? nowProvider,
    Future<MyCashDailyTotals> Function(DateTime date)? totalsLoader,
    String Function()? profileKeyProvider,
  })  : _nowProvider = nowProvider ?? DateTime.now,
        _totalsLoader = totalsLoader ?? _defaultTotalsLoader,
        _profileKeyProvider = profileKeyProvider;

  final DateTime Function() _nowProvider;
  final Future<MyCashDailyTotals> Function(DateTime date) _totalsLoader;
  final String Function()? _profileKeyProvider;

  static const String _baseAmountKey = 'my_cash_starting_amount';
  static const String _baseDateKey = 'my_cash_date';
  static const String _baseIsSetKey = 'my_cash_is_set';

  double _startingCash = 0.0;
  bool _isSet = false;
  String? _activeDateKey;
  String _activeProfileSuffix = '';
  bool _loaded = false;
  bool _disposed = false;
  MyCashDailyTotals _dailyTotals = MyCashDailyTotals.zero;
  Timer? _midnightTimer;

  double get startingCash => _isSet ? _startingCash : 0.0;
  bool get isSet => _isSet;
  bool get isLoaded => _loaded;
  MyCashDailyTotals get dailyTotals => _dailyTotals;

  double get todayCollections => _dailyTotals.collections;
  double get todayLoansGiven => _dailyTotals.loansGiven;
  double get todayExpenses => _dailyTotals.expenses;
  double get todayServiceCosts => _dailyTotals.serviceCosts;

  /// Live expected cash in hand for today. Never persisted.
  double get expectedCash =>
      startingCash +
      _dailyTotals.collections -
      _dailyTotals.loansGiven -
      _dailyTotals.expenses -
      _dailyTotals.serviceCosts;

  DateTime get currentDate => _nowProvider();

  static String formatDateKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static Future<MyCashDailyTotals> _defaultTotalsLoader(DateTime date) async {
    final data = await DBHelper().getDateRangeReport(date, date);
    return MyCashDailyTotals(
      collections: ((data['totalCollected'] ?? 0.0) as num).toDouble(),
      loansGiven: ((data['totalLent'] ?? 0.0) as num).toDouble(),
      expenses: ((data['totalExpenses'] ?? 0.0) as num).toDouble(),
      serviceCosts: ((data['totalServiceCosts'] ?? 0.0) as num).toDouble(),
    );
  }

  String _sanitizeProfileSuffix(String? raw) {
    final trimmed = (raw ?? '').trim().toLowerCase();
    if (trimmed.isEmpty || trimmed == 'default') return '';
    return '_${trimmed.replaceAll(RegExp(r'[^a-z0-9]+'), '_')}';
  }

  String _resolveProfileSuffix(SharedPreferences prefs) {
    final provider = _profileKeyProvider;
    if (provider != null) {
      return _sanitizeProfileSuffix(provider());
    }
    // Scope per signed-in Google account when available, otherwise default keys.
    final storedEmail = prefs.getString('google_drive_user_email') ??
        prefs.getString('signed_in_user_email');
    return _sanitizeProfileSuffix(storedEmail);
  }

  String get _amountKey => '$_baseAmountKey$_activeProfileSuffix';
  String get _dateKey => '$_baseDateKey$_activeProfileSuffix';
  String get _isSetKey => '$_baseIsSetKey$_activeProfileSuffix';

  /// Loads starting cash for today (resetting automatically if stale) and
  /// refreshes today's read-only transaction totals.
  Future<void> initialize() async {
    await validateAndLoad();
    await refreshDailyTotals();
    _scheduleMidnightReset();
  }

  /// Validates stored date against today's local date and reloads starting cash.
  Future<void> validateAndLoad() async {
    final prefs = await SharedPreferences.getInstance();
    final todayKey = formatDateKey(_nowProvider());
    final profileSuffix = _resolveProfileSuffix(prefs);

    _activeProfileSuffix = profileSuffix;
    final storedDate = prefs.getString(_dateKey);
    final storedIsSet = prefs.getBool(_isSetKey) ?? false;
    final storedAmount = prefs.getDouble(_amountKey) ?? 0.0;

    if (storedDate != todayKey) {
      // Never carry yesterday's balance into today.
      await _clearStoredStartingCash(prefs);
      _startingCash = 0.0;
      _isSet = false;
      _activeDateKey = todayKey;
    } else if (storedIsSet && storedAmount >= 0) {
      _startingCash = storedAmount;
      _isSet = true;
      _activeDateKey = todayKey;
    } else {
      _startingCash = 0.0;
      _isSet = false;
      _activeDateKey = todayKey;
    }

    _loaded = true;
    _scheduleMidnightReset();
    _safeNotify();
  }

  /// Sets (replaces) today's starting cash. Allows `0`; rejects negative values.
  Future<void> setStartingCash(double amount) async {
    if (amount.isNaN || amount.isInfinite || amount < 0) {
      throw ArgumentError.value(
        amount,
        'amount',
        'Starting cash must be 0 or greater.',
      );
    }

    final prefs = await SharedPreferences.getInstance();
    final todayKey = formatDateKey(_nowProvider());
    _activeProfileSuffix = _resolveProfileSuffix(prefs);

    await prefs.setDouble(_amountKey, amount);
    await prefs.setString(_dateKey, todayKey);
    await prefs.setBool(_isSetKey, true);

    _startingCash = amount;
    _isSet = true;
    _activeDateKey = todayKey;
    _loaded = true;
    _scheduleMidnightReset();
    _safeNotify();
  }

  /// Refreshes read-only daily transaction totals for today.
  Future<void> refreshDailyTotals() async {
    final now = _nowProvider();
    final todayKey = formatDateKey(now);

    // If midnight passed while the app stayed open, reset starting cash first.
    if (_activeDateKey != null && _activeDateKey != todayKey) {
      await validateAndLoad();
    }

    try {
      final totals = await _totalsLoader(now);
      _dailyTotals = totals;
      _safeNotify();
    } catch (e) {
      debugPrint('MyCashService: failed to refresh daily totals: $e');
    }
  }

  /// Explicitly checks if the local date rolled over (e.g. on app resume).
  Future<void> checkDateRollover() async {
    final todayKey = formatDateKey(_nowProvider());
    if (_activeDateKey != todayKey || !_loaded) {
      await validateAndLoad();
    }
    await refreshDailyTotals();
    _scheduleMidnightReset();
  }

  /// Cancels the scheduled midnight reset timer (e.g. when HomeScreen disposes).
  void stopMidnightTimer() {
    _midnightTimer?.cancel();
    _midnightTimer = null;
  }

  Future<void> _clearStoredStartingCash(SharedPreferences prefs) async {
    await prefs.remove(_amountKey);
    await prefs.remove(_dateKey);
    await prefs.remove(_isSetKey);
  }

  void _scheduleMidnightReset() {
    _midnightTimer?.cancel();
    if (_disposed) return;

    final now = _nowProvider();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1, 0, 0, 1);
    final delay = nextMidnight.difference(now);
    if (delay.isNegative) return;

    _midnightTimer = Timer(delay, () {
      if (_disposed) return;
      unawaited(checkDateRollover());
    });
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _midnightTimer?.cancel();
    _midnightTimer = null;
    super.dispose();
  }
}
