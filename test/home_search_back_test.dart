import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'package:credit/screens/main_navigation_screen.dart';
import 'package:credit/utils/app_theme.dart';
import 'package:credit/widgets/app_keyboard/app_keyboard.dart';
import 'package:credit/widgets/glass_background.dart';

class _MockLoanProvider extends ChangeNotifier implements LoanProvider {
  List<Borrower> _borrowers = [];

  void configure({List<Borrower>? borrowers}) {
    if (borrowers != null) _borrowers = borrowers;
  }

  @override
  List<Borrower> get borrowers => _borrowers;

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
  Map<String, dynamic> get globalSummary => {
        'totalLoaned': 10000.0,
        'totalInterest': 1000.0,
        'totalDue': 11000.0,
        'totalCollected': 2000.0,
        'totalPending': 9000.0,
        'totalBorrowers': _borrowers.length,
      };

  @override
  List<Expense> get expenses => [];

  @override
  List<Map<String, dynamic>> get investments => [];

  @override
  double get totalInvested => 20000.0;

  @override
  double get totalExpenses => 0.0;

  @override
  double get monthExpenses => 0.0;

  @override
  double get todayCollection => 1500.0;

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
  double get onHand => 5000.0;

  @override
  List<Borrower> get collectBorrowers => _borrowers;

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
  required Widget child,
  required LoanProvider provider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<LoanProvider>.value(value: provider),
      ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
    ],
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      builder: (context, appChild) => GlassBackground(
        child: AppKeyboardOverlay(child: appChild!),
      ),
      home: child,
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

  testWidgets('Pressing back on standalone HomeScreen closes open search',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final provider = _MockLoanProvider()
      ..configure(borrowers: [
        Borrower(id: 1, borrowerCode: '101', name: 'Arun', phone: '9999999999'),
      ]);

    await tester.pumpWidget(
      _wrapHome(
        provider: provider,
        child: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const HomeScreen()),
                ),
                child: const Text('Push Home'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Push Home'));
    await tester.pumpAndSettle();

    expect(find.text("Today's Collection"), findsOneWidget);

    await tester.tap(find.byTooltip('Search borrowers'));
    await tester.pumpAndSettle();
    expect(find.text('Search name, code, address...'), findsOneWidget);
    expect(find.text("Today's Collection"), findsNothing);

    // System back closes search cleanly without popping HomeScreen.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Search name, code, address...'), findsNothing);
    expect(find.text("Today's Collection"), findsOneWidget);
    expect(AppKeyboardController.instance.isVisible, isFalse);

    // Second back press pops HomeScreen cleanly.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Push Home'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Pressing back on MainNavigationScreen closes Home search instead of showing exit dialog',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const secureStorageChannel =
        MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      secureStorageChannel,
      (call) async => null,
    );

    final provider = _MockLoanProvider()
      ..configure(borrowers: [
        Borrower(
            id: 1, borrowerCode: '101', name: 'Meena', phone: '9999999999'),
      ]);

    await tester.pumpWidget(
      _wrapHome(
        provider: provider,
        child: const MainNavigationScreen(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Search borrowers'));
    await tester.pumpAndSettle();
    expect(find.text('Search name, code, address...'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Search name, code, address...'), findsNothing);
    expect(find.text("Today's Collection"), findsOneWidget);
    expect(find.text('Backup Before Exit'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
