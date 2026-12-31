import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:credit/database/db_helper.dart';
import 'package:credit/models/borrower.dart';
import 'package:credit/models/expense.dart';
import 'package:credit/models/loan.dart';
import 'package:credit/models/payment.dart';
import 'package:credit/models/service_cost.dart';
import 'package:credit/providers/loan_provider.dart';
import 'package:credit/providers/theme_provider.dart';
import 'package:credit/screens/completed_loans_screen.dart';
import 'package:credit/screens/date_range_report_screen.dart';
import 'package:credit/screens/investment_screen.dart';
import 'package:credit/screens/on_hand_cash_screen.dart';
import 'package:credit/screens/reports_screen.dart';
import 'package:credit/screens/service_cost_screen.dart';
import 'package:credit/utils/app_theme.dart';
import 'package:credit/widgets/glass_background.dart';

class _FakeReportsLoanProvider extends ChangeNotifier implements LoanProvider {
  double _onHand = 0.0;
  List<Borrower> _borrowers = [];
  List<Expense> _expenses = [];
  List<ServiceCost> _serviceCosts = [];

  void configure({
    double onHand = 0.0,
    List<Borrower>? borrowers,
    List<Expense>? expenses,
    List<ServiceCost>? serviceCosts,
  }) {
    _onHand = onHand;
    if (borrowers != null) _borrowers = borrowers;
    if (expenses != null) _expenses = expenses;
    if (serviceCosts != null) _serviceCosts = serviceCosts;
  }

  @override
  double get onHand => _onHand;

  @override
  List<Borrower> get borrowers => _borrowers;

  @override
  List<Expense> get expenses => _expenses;

  @override
  List<ServiceCost> get serviceCosts => _serviceCosts;

  @override
  List<Map<String, dynamic>> get investments => [];

  @override
  List<Borrower> get closedBorrowers => [];

  @override
  bool get isLoading => false;

  @override
  double get totalInvested => 0.0;

  @override
  double get totalExpenses => _expenses.fold(0.0, (s, e) => s + e.amount);

  @override
  double get totalServiceCosts =>
      _serviceCosts.fold(0.0, (s, c) => s + c.amount);

  @override
  double get monthExpenses => 0.0;

  @override
  double get todayServiceCosts => 0.0;

  @override
  double get monthServiceCosts => 0.0;

  @override
  double get todayCollection => 0.0;

  @override
  Map<String, dynamic> get globalSummary => {
        'totalLoaned': 0.0,
        'totalInterest': 0.0,
        'totalDue': 0.0,
        'totalCollected': 0.0,
        'totalPending': 0.0,
        'totalBorrowers': _borrowers.length,
      };

  @override
  Future<void> loadBorrowers({bool refresh = true}) async {}

  @override
  Future<List<Loan>> getLoans(int borrowerId) async => [];

  @override
  Future<List<Payment>> getPayments(int loanId) async => [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _wrapReportsApp({
  required LoanProvider provider,
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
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
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(textScaler: TextScaler.linear(textScale)),
          child: GlassBackground(child: child!),
        );
      },
      home: const ReportsScreen(),
    ),
  );
}

Future<void> _pumpUntilLoaded(WidgetTester tester) async {
  for (int i = 0; i < 30; i++) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    if (find.text('Recovery overview').evaluate().isNotEmpty ||
        find.text('Could not load reports').evaluate().isNotEmpty) {
      break;
    }
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, (call) async => '.');
  });

  testWidgets(
    'ReportsScreen renders zero-balance dashboard cleanly with all sections and navigation',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.runAsync(() async {
        final db = await DBHelper().database;
        await db.delete('payments');
        await db.delete('loans');
        await db.delete('borrowers');
        await db.delete('investments');
        await db.delete('expenses');
        await db.delete('service_costs');
      });

      final provider = _FakeReportsLoanProvider()..configure(onHand: 0);
      await tester.pumpWidget(_wrapReportsApp(provider: provider));
      await _pumpUntilLoaded(tester);

      expect(find.text('Financial reports'), findsOneWidget);
      expect(find.byTooltip('Download Excel'), findsOneWidget);
      expect(find.text('Overall summary'), findsOneWidget);
      expect(find.text('Select period'), findsOneWidget);
      expect(find.text('On hand cash'), findsOneWidget);
      expect(find.text('Investments'), findsOneWidget);
      expect(find.text('Recovery overview'), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
      expect(find.text('Collected'), findsNWidgets(2));
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Portfolio'), findsOneWidget);
      expect(find.text('Borrowers'), findsOneWidget);
      expect(find.text('Completed loans'), findsOneWidget);
      expect(find.text('Costs'), findsOneWidget);
      expect(find.text('Expenses'), findsOneWidget);
      expect(find.text('Service cost'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ReportsScreen navigation actions open expected detail screens',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final provider = _FakeReportsLoanProvider()..configure(onHand: 5000);
      await tester.pumpWidget(_wrapReportsApp(provider: provider));
      await _pumpUntilLoaded(tester);

      Future<void> verifyRoutePush(String tapLabel, Type screenType) async {
        await tester.scrollUntilVisible(find.text(tapLabel), 150);
        await tester.ensureVisible(find.text(tapLabel));
        await tester.tap(find.text(tapLabel));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(screenType), findsOneWidget);
        // Drain any unrelated child-screen test-font layout warnings before popping.
        tester.takeException();
        Navigator.of(tester.element(find.byType(screenType))).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }

      await verifyRoutePush('Select period', DateRangeReportScreen);
      await verifyRoutePush('Investments', InvestmentScreen);
      await verifyRoutePush('Completed loans', CompletedLoansScreen);
      await verifyRoutePush('Expenses', OnHandCashScreen);
      await verifyRoutePush('Service cost', ServiceCostScreen);
      // Advance FakeAsync past any child-screen sqflite lock timers.
      await tester.pump(const Duration(seconds: 11));
    },
  );

  testWidgets(
    'ReportsScreen computes real collection percentage and adapts at 320px and 1.4x text scale',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.runAsync(() async {
        final helper = DBHelper();
        final db = await helper.database;
        await db.delete('payments');
        await db.delete('loans');
        await db.delete('borrowers');
        await db.delete('investments');
        await db.delete('expenses');
        await db.delete('service_costs');

        final bId = await helper.insertBorrower(
          Borrower(
            borrowerCode: '201',
            name: 'Karthik',
            phone: '9876543210',
          ),
        );
        final lId = await helper.insertLoan(
          Loan(
            borrowerId: bId,
            loanAmount: 80000.0,
            interestAmount: 20000.0,
            loanDate: DateTime(2026, 12, 1),
            installmentDays: 100,
          ),
        );
        await helper.insertPayment(
          Payment(
            loanId: lId,
            amount: 40000.0,
            paymentDate: DateTime(2026, 12, 10),
          ),
        );
      });

      final provider = _FakeReportsLoanProvider()..configure(onHand: 8245000);
      await tester.pumpWidget(
        _wrapReportsApp(
          provider: provider,
          themeMode: ThemeMode.dark,
          textScale: 1.4,
        ),
      );
      await _pumpUntilLoaded(tester);

      expect(find.text('Financial reports'), findsOneWidget);
      expect(find.text('40%'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Portfolio'), 150);
      expect(find.text('1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
