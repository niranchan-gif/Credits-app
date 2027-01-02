import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:credit/models/borrower.dart';
import 'package:credit/models/expense.dart';
import 'package:credit/models/loan.dart';
import 'package:credit/models/payment.dart';
import 'package:credit/models/service_cost.dart';
import 'package:credit/providers/loan_provider.dart';
import 'package:credit/providers/theme_provider.dart';
import 'package:credit/screens/home_screen.dart';
import 'package:credit/services/my_cash_service.dart';
import 'package:credit/utils/app_theme.dart';
import 'package:credit/widgets/app_keyboard/app_keyboard.dart';
import 'package:credit/widgets/glass_background.dart';
import 'package:credit/widgets/glass_card.dart';

class _MyCashMockLoanProvider extends ChangeNotifier implements LoanProvider {
  @override
  List<Borrower> get borrowers => [];

  @override
  bool get isLoading => false;

  @override
  Set<int> get paidTodayIds => {};

  @override
  Set<int> get partiallyPaidTodayIds => {};

  @override
  Map<int, int> get paidLoanCountsToday => {};

  @override
  Map<int, int> get todayLoanCounts => {};

  @override
  Set<int> get completedIds => {};

  @override
  Map<String, dynamic> get globalSummary => {};

  @override
  List<Expense> get expenses => [];

  @override
  List<Map<String, dynamic>> get investments => [];

  @override
  double get totalInvested => 0.0;

  @override
  double get totalExpenses => 0.0;

  @override
  double get monthExpenses => 0.0;

  @override
  double get todayCollection => 12000.0;

  @override
  int get todayCompletedLoansCount => 0;

  @override
  int get todayNewBorrowersCount => 0;

  @override
  List<ServiceCost> get serviceCosts => [];

  @override
  double get totalServiceCosts => 0.0;

  @override
  double get todayServiceCosts => 0.0;

  @override
  double get monthServiceCosts => 0.0;

  @override
  double get onHand => 0.0;

  @override
  List<Borrower> get collectBorrowers => [];

  @override
  List<Borrower> get paidBorrowers => [];

  @override
  List<Borrower> get closedBorrowers => [];

  @override
  List<Borrower> get dummyBorrowers => [];

  @override
  Future<void> loadBorrowers({bool refresh = true}) async {}

  @override
  Future<List<Loan>> getLoans(int borrowerId) async => [];

  @override
  Future<List<Payment>> getPayments(int loanId) async => [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _wrapHome({
  required LoanProvider provider,
  required MyCashService myCash,
  ThemeMode themeMode = ThemeMode.light,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<LoanProvider>.value(value: provider),
      ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
    ],
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      builder: (context, child) => GlassBackground(
        child: AppKeyboardOverlay(child: child!),
      ),
      home: HomeScreen(myCashService: myCash),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    AppKeyboardController.instance.hide();
  });

  group('MyCashService unit tests', () {
    test('computes expected cash live without persisting calculated balance',
        () async {
      final now = DateTime(2026, 12, 31, 14, 0);
      final service = MyCashService(
        nowProvider: () => now,
        totalsLoader: (_) async => const MyCashDailyTotals(
          collections: 12000,
          loansGiven: 4000,
          expenses: 500,
          serviceCosts: 200,
        ),
      );
      addTearDown(service.dispose);

      await service.initialize();
      expect(service.isSet, isFalse);
      expect(service.startingCash, 0);
      expect(service.expectedCash, 7300);

      await service.setStartingCash(5000);
      expect(service.isSet, isTrue);
      expect(service.startingCash, 5000);
      expect(service.expectedCash, 12300);

      // Replaces previous amount instead of accumulating.
      await service.setStartingCash(2000);
      expect(service.startingCash, 2000);
      expect(service.expectedCash, 9300);

      // Allows 0, rejects negative values.
      await service.setStartingCash(0);
      expect(service.isSet, isTrue);
      expect(service.startingCash, 0);
      await expectLater(
        () => service.setStartingCash(-1),
        throwsA(isA<ArgumentError>()),
      );

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getDouble('my_cash_starting_amount'), 0);
      expect(prefs.getString('my_cash_date'), '2026-12-31');
      expect(prefs.getBool('my_cash_is_set'), isTrue);
      expect(prefs.getKeys().any((k) => k.contains('expected')), isFalse);
    });

    test('resets automatically when local date rolls past midnight', () async {
      var now = DateTime(2026, 12, 31, 23, 55);
      final service = MyCashService(
        nowProvider: () => now,
        totalsLoader: (_) async => MyCashDailyTotals.zero,
      );
      addTearDown(service.dispose);

      await service.initialize();
      await service.setStartingCash(5000);
      expect(service.isSet, isTrue);
      expect(service.startingCash, 5000);

      // Advance past midnight and simulate app resume check.
      now = DateTime(2027, 1, 1, 0, 2);
      await service.checkDateRollover();

      expect(service.isSet, isFalse);
      expect(service.startingCash, 0);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('my_cash_date'), isNull);
      expect(prefs.getDouble('my_cash_starting_amount'), isNull);
      expect(prefs.getBool('my_cash_is_set'), isNull);
    });

    test('isolates stored starting cash per user profile', () async {
      String activeProfile = 'alice@example.com';
      final now = DateTime(2026, 12, 31, 10, 0);
      final service = MyCashService(
        nowProvider: () => now,
        profileKeyProvider: () => activeProfile,
        totalsLoader: (_) async => MyCashDailyTotals.zero,
      );
      addTearDown(service.dispose);

      await service.setStartingCash(5000);
      expect(service.startingCash, 5000);

      activeProfile = 'bob@example.com';
      await service.validateAndLoad();
      expect(service.isSet, isFalse);
      expect(service.startingCash, 0);

      await service.setStartingCash(1500);
      expect(service.startingCash, 1500);

      activeProfile = 'alice@example.com';
      await service.validateAndLoad();
      expect(service.isSet, isTrue);
      expect(service.startingCash, 5000);
    });
  });

  testWidgets(
    'HomeScreen shows My Cash tile below Today\'s Collection, opens entry when unset, and breakdown when set',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await AppKeyboardController.instance.setUseNativeKeyboard(true);

      final myCash = MyCashService(
        nowProvider: () => DateTime(2026, 12, 31, 14, 0),
        totalsLoader: (_) async => const MyCashDailyTotals(
          collections: 12000,
          loansGiven: 4000,
          expenses: 500,
          serviceCosts: 200,
        ),
      );
      addTearDown(myCash.dispose);

      await tester.pumpWidget(
        _wrapHome(
          provider: _MyCashMockLoanProvider(),
          myCash: myCash,
        ),
      );
      await tester.pumpAndSettle();

      // Unset state shows My Cash + Set cash directly below Today's Collection.
      expect(find.text("Today's Collection"), findsOneWidget);
      expect(find.text('My Cash'), findsOneWidget);
      expect(find.text('Set cash'), findsOneWidget);
      expect(tester.widget<Text>(find.text('Set cash')).style!.fontSize,
          lessThanOrEqualTo(13));

      final heroBottom =
          tester.getBottomLeft(find.text("Today's Collection")).dy;
      final myCashTop = tester.getTopLeft(find.text('My Cash')).dy;
      expect(myCashTop, greaterThan(heroBottom));
      // The cash row lives inside the very same green GlassCard.
      final hero = find
          .ancestor(
            of: find.text("Today's Collection"),
            matching: find.byType(GlassCard),
          )
          .first;
      expect(find.descendant(of: hero, matching: find.text('My Cash')),
          findsOneWidget);
      expect(find.descendant(of: hero, matching: find.text('Add Borrower')),
          findsOneWidget);
      expect(find.descendant(of: hero, matching: find.text('Quick Pay')),
          findsOneWidget);
      expect(tester.getTopLeft(find.text('Quick Pay')).dy,
          greaterThan(tester.getBottomLeft(find.text('My Cash')).dy));
      expect(tester.getTopLeft(find.text('Collect')).dy,
          greaterThan(tester.getBottomLeft(hero).dy));

      // Tapping unset tile opens Starting cash entry sheet directly (Option 3).
      await tester.tap(find.text('My Cash'));
      await tester.pumpAndSettle();
      expect(find.text('Starting cash'), findsOneWidget);
      expect(find.text('Save amount'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField), '5000');
      await tester.tap(find.text('Save amount'));
      await tester.pumpAndSettle();

      // Tile updates live to ₹12,300 (5000 + 12000 - 4000 - 500 - 200).
      expect(find.text('View breakdown'), findsOneWidget);
      expect(find.textContaining('12,300'), findsOneWidget);

      // Tapping set tile opens My Cash breakdown sheet.
      await tester.tap(find.text('My Cash'));
      await tester.pumpAndSettle();
      expect(find.text('Expected cash in hand'), findsOneWidget);
      expect(find.text('Starting cash'), findsOneWidget);
      expect(find.text('Money in'), findsOneWidget);
      expect(find.text('Collections'), findsOneWidget);
      expect(find.text('Money out'), findsOneWidget);
      expect(find.text('Loans given'), findsOneWidget);
      expect(find.text('Expenses'), findsOneWidget);
      expect(find.text('Service cost'), findsOneWidget);
      expect(
        find.text('Starting cash resets at midnight.'),
        findsOneWidget,
      );
      expect(find.text('Edit starting cash'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
