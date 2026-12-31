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
import 'package:credit/services/backup_freshness_service.dart';
import 'package:credit/providers/theme_provider.dart';
import 'package:credit/screens/add_borrower_screen.dart';
import 'package:credit/screens/add_loan_screen.dart';
import 'package:credit/screens/borrower_loans_screen.dart';
import 'package:credit/screens/home_screen.dart';
import 'package:credit/screens/loan_detail_screen.dart';
import 'package:credit/screens/main_navigation_screen.dart';
import 'package:credit/screens/reports_screen.dart';
import 'package:credit/screens/settings_screen.dart';
import 'package:credit/utils/app_theme.dart';
import 'package:credit/widgets/app_ui.dart';
import 'package:credit/widgets/glass_background.dart';

class _FakeLoanProvider extends ChangeNotifier implements LoanProvider {
  List<Borrower> _borrowers = [];
  bool _isLoading = false;
  Set<int> _paidTodayIds = {};
  Map<int, int> _paidLoanCountsToday = {};
  Map<int, int> _todayLoanCounts = {};
  double _todayCollection = 0.0;
  List<Loan> _loans = [];
  List<Payment> _payments = [];

  void configure({
    List<Borrower>? borrowers,
    bool isLoading = false,
    Set<int>? paidTodayIds,
    Map<int, int>? paidLoanCountsToday,
    Map<int, int>? todayLoanCounts,
    double todayCollection = 0.0,
    List<Loan>? loans,
    List<Payment>? payments,
  }) {
    if (borrowers != null) _borrowers = borrowers;
    _isLoading = isLoading;
    if (paidTodayIds != null) _paidTodayIds = paidTodayIds;
    if (paidLoanCountsToday != null) _paidLoanCountsToday = paidLoanCountsToday;
    if (todayLoanCounts != null) _todayLoanCounts = todayLoanCounts;
    _todayCollection = todayCollection;
    if (loans != null) _loans = loans;
    if (payments != null) _payments = payments;
    notifyListeners();
  }

  @override
  List<Borrower> get borrowers => _borrowers;

  @override
  bool get isLoading => _isLoading;

  @override
  Set<int> get paidTodayIds => _paidTodayIds;

  @override
  Set<int> get partiallyPaidTodayIds => {};

  @override
  Map<int, int> get paidLoanCountsToday => _paidLoanCountsToday;

  @override
  Map<int, int> get todayLoanCounts => _todayLoanCounts;

  @override
  Set<int> get completedIds => {};

  @override
  Map<String, dynamic> get globalSummary => {
        'totalLoaned': 50000.0,
        'totalInterest': 5000.0,
        'totalDue': 55000.0,
        'totalCollected': 25000.0,
        'totalPending': 30000.0,
        'totalBorrowers': _borrowers.length,
      };

  @override
  List<Expense> get expenses => [];

  @override
  List<Map<String, dynamic>> get investments => [];

  @override
  double get totalInvested => 60000.0;

  @override
  double get totalExpenses => 0.0;

  @override
  double get monthExpenses => 0.0;

  @override
  double get todayCollection => _todayCollection;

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
  double get onHand => 35000.0;

  @override
  List<Borrower> get collectBorrowers => _borrowers
      .where((b) =>
          !b.isDummy &&
          !b.isClosed &&
          b.totalBalance > 0 &&
          !_paidTodayIds.contains(b.id))
      .toList();

  @override
  List<Borrower> get paidBorrowers => _borrowers
      .where((b) =>
          !b.isDummy &&
          !b.isClosed &&
          b.totalBalance > 0 &&
          _paidTodayIds.contains(b.id))
      .toList();

  @override
  List<Borrower> get closedBorrowers => _borrowers
      .where((b) => !b.isDummy && (b.isClosed || b.totalBalance <= 0))
      .toList();

  @override
  List<Borrower> get dummyBorrowers =>
      _borrowers.where((b) => b.isDummy).toList();

  @override
  Future<void> loadBorrowers({bool refresh = true}) async {}

  @override
  Future<List<Loan>> getLoans(int borrowerId) async => _loans;

  @override
  Future<Loan?> getLoanById(int loanId) async =>
      _loans.isNotEmpty ? _loans.first : null;

  @override
  Future<List<Payment>> getPayments(int loanId) async => _payments;

  @override
  Future<double> getTotalPaid(int loanId) async =>
      _payments.fold<double>(0.0, (s, p) => s + p.amount);

  @override
  Future<Set<int>> getLoanIdsPaidToday(int borrowerId) async => {};

  @override
  Future<String> generateBorrowerCode() async => '105';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void _setTestSurface(WidgetTester tester, Size logicalSize) {
  tester.view.physicalSize = logicalSize;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Widget _wrapTestApp({
  required Widget child,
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
      builder: (context, appChild) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: GlassBackground(child: appChild!),
        );
      },
      home: child,
    ),
  );
}

void _mockPlatformChannels(WidgetTester tester) {
  const secureStorageChannel =
      MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  const localAuthChannel = MethodChannel('plugins.flutter.io/local_auth');
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    secureStorageChannel,
    (call) async => null,
  );
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    localAuthChannel,
    (call) async {
      if (call.method == 'getAvailableBiometrics') return <String>[];
      return false;
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
    await DBHelper().database;
  });

  group('UI Refresh Smoke & Responsive Tests', () {
    testWidgets('HomeScreen shows loading state then empty state cleanly', (tester) async {
      _setTestSurface(tester, const Size(390, 844));
      final provider = _FakeLoanProvider()
        ..configure(isLoading: true, borrowers: []);

      await tester.pumpWidget(_wrapTestApp(
        child: const HomeScreen(),
        provider: provider,
      ));
      await tester.pump();

      expect(find.byType(AppLoadingState), findsOneWidget);
      expect(find.text('Loading borrowers...'), findsOneWidget);

      provider.configure(isLoading: false, borrowers: []);
      await tester.pumpAndSettle();

      expect(find.byType(AppEmptyState), findsOneWidget);
      expect(find.text('No pending collections'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'HomeScreen renders on narrow 320px screen with 1.6x text scale in dark mode without overflow',
      (tester) async {
        _setTestSurface(tester, const Size(320, 640));

        final borrowers = [
          Borrower(
            id: 1,
            borrowerCode: '101',
            name: 'திருமதி மீனாட்சி சுந்தரம்',
            phone: '9876543210',
            address: 'Gandhi Market Road, Madurai',
            totalBalance: 12500,
            loanCount: 2,
            loanAgeDays: 145,
            overdueStatus: 'OVERDUE',
          )..daysSinceLastPayment = 12,
          Borrower(
            id: 2,
            borrowerCode: '102',
            name: 'Karthik Rajan',
            phone: '9123456780',
            address: 'Anna Nagar',
            totalBalance: 4500,
            loanCount: 1,
            loanAgeDays: 20,
            overdueStatus: 'ACTIVE',
          ),
        ];

        final provider = _FakeLoanProvider()
          ..configure(
            borrowers: borrowers,
            paidTodayIds: {2},
            paidLoanCountsToday: {1: 1, 2: 1},
            todayLoanCounts: {1: 2, 2: 1},
            todayCollection: 1250.0,
          );

        await tester.pumpWidget(_wrapTestApp(
          child: const HomeScreen(),
          provider: provider,
          themeMode: ThemeMode.dark,
          textScale: 1.6,
        ));
        await tester.pumpAndSettle();

        expect(find.text("Today's Collection"), findsOneWidget);
        expect(find.text('திருமதி மீனாட்சி சுந்தரம்'), findsOneWidget);
        expect(find.text('145d due'), findsOneWidget);
        expect(find.text('12d no pay'), findsOneWidget);

        await tester.tap(find.byTooltip('Search borrowers'));
        await tester.pumpAndSettle();
        expect(find.text('Search name, code, address...'), findsOneWidget);

        await tester.tap(find.text('Paid'));
        await tester.pumpAndSettle();
        expect(find.text('Karthik Rajan'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'BorrowerLoansScreen and LoanDetailScreen render responsively at 320px and 1.5x text scale',
      (tester) async {
        _setTestSurface(tester, const Size(320, 640));

        final borrower = Borrower(
          id: 1,
          borrowerCode: '101',
          name: 'Arun Kumar',
          phone: '9876543210',
          address: '14 West Street',
          notes: 'Prefers evening collection',
          totalBalance: 8000,
          loanCount: 1,
          loanAgeDays: 142,
          overdueStatus: 'OVERDUE',
        );

        final loan = Loan(
          id: 10,
          borrowerId: 1,
          loanAmount: 10000,
          interestAmount: 1000,
          loanDate: DateTime(2026, 8, 1),
          installmentDays: 100,
          status: 'active',
        );

        final payments = [
          Payment(
            id: 100,
            loanId: 10,
            amount: 3000,
            paymentDate: DateTime(2026, 9, 1),
            notes: 'Installment 1',
          ),
        ];

        final provider = _FakeLoanProvider()
          ..configure(
            borrowers: [borrower],
            loans: [loan],
            payments: payments,
          );

        await tester.pumpWidget(_wrapTestApp(
          child: BorrowerLoansScreen(borrower: borrower),
          provider: provider,
          themeMode: ThemeMode.light,
          textScale: 1.5,
        ));
        await tester.pumpAndSettle();

        expect(find.text('Borrower profile'), findsOneWidget);
        expect(find.text('Overdue'), findsOneWidget);
        expect(find.text('Start new loan'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(_wrapTestApp(
          child: LoanDetailScreen(borrower: borrower, loan: loan),
          provider: provider,
          themeMode: ThemeMode.dark,
          textScale: 1.5,
        ));
        await tester.pumpAndSettle();

        expect(find.text('Loan Details'), findsOneWidget);
        expect(find.text('Payment History'), findsOneWidget);
        expect(find.text('Add Payment'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'AddBorrowerScreen, AddLoanScreen, ReportsScreen, and SettingsScreen render cleanly at 320px and 1.4x text scale',
      (tester) async {
        _setTestSurface(tester, const Size(320, 640));
        _mockPlatformChannels(tester);

        final borrower = Borrower(
          id: 1,
          borrowerCode: '101',
          name: 'Suresh',
          phone: '9876543210',
        );
        final provider = _FakeLoanProvider()..configure(borrowers: [borrower]);

        await tester.pumpWidget(_wrapTestApp(
          child: const AddBorrowerScreen(),
          provider: provider,
          textScale: 1.4,
        ));
        await tester.pumpAndSettle();
        expect(find.text('New Borrower'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Create Borrower'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Create Borrower'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(_wrapTestApp(
          child: AddLoanScreen(borrower: borrower),
          provider: provider,
          themeMode: ThemeMode.dark,
          textScale: 1.4,
        ));
        await tester.pumpAndSettle();
        expect(find.text('Add New Loan'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Create Loan'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Create Loan'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(_wrapTestApp(
          child: const ReportsScreen(),
          provider: provider,
          textScale: 1.4,
        ));
        for (int i = 0; i < 30; i++) {
          await tester.runAsync(() async {
            await Future.delayed(const Duration(milliseconds: 200));
          });
          await tester.pump();
          if (find.text('On Hand Cash').evaluate().isNotEmpty ||
              find.text('Could not load reports').evaluate().isNotEmpty) {
            break;
          }
        }
        await tester.pumpAndSettle();
        expect(find.text('Financial Reports'), findsOneWidget);
        expect(find.text('On Hand Cash'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(_wrapTestApp(
          child: const SettingsScreen(),
          provider: provider,
          themeMode: ThemeMode.dark,
          textScale: 1.4,
        ));
        await tester.runAsync(() async {
          await Future.delayed(const Duration(milliseconds: 400));
        });
        await tester.pumpAndSettle();
        expect(find.text('Settings'), findsOneWidget);
        expect(find.text('Dark Mode'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'MainNavigationScreen inline + pill, active-only labels, and read-only lock render cleanly at 320px and 1.5x text scale',
      (tester) async {
        _setTestSurface(tester, const Size(320, 640));
        _mockPlatformChannels(tester);
        BackupFreshnessService.isReadOnlyMode.value = false;
        addTearDown(() {
          BackupFreshnessService.isReadOnlyMode.value = false;
        });

        final provider = _FakeLoanProvider()..configure(borrowers: []);

        await tester.pumpWidget(_wrapTestApp(
          child: const MainNavigationScreen(),
          provider: provider,
          textScale: 1.5,
        ));
        for (int i = 0; i < 20; i++) {
          await tester.runAsync(() async {
            await Future.delayed(const Duration(milliseconds: 200));
          });
          await tester.pump();
        }
        await tester.pumpAndSettle();

        // Active destination shows its label; inactive destinations are icon-only
        expect(find.text('Home'), findsOneWidget);
        expect(find.text('Reports'), findsNothing);
        expect(find.text('Settings'), findsNothing);
        expect(find.byTooltip('Reports'), findsOneWidget);
        expect(find.byTooltip('Settings'), findsOneWidget);

        // Switching tabs updates active-only label visibility cleanly
        await tester.tap(find.byTooltip('Reports'));
        await tester.pumpAndSettle();
        expect(find.text('Home'), findsNothing);
        expect(find.text('Settings'), findsNothing);
        expect(find.byTooltip('Home'), findsOneWidget);
        expect(find.byTooltip('Settings'), findsOneWidget);
        expect(find.byTooltip('Reports'), findsNothing);
        expect(find.text('Reports'), findsAtLeastNWidgets(1));

        // Open inline + menu inside bottom nav track and verify pills render cleanly
        await tester.tap(find.byTooltip('Quick actions'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Close quick actions'), findsOneWidget);
        expect(find.text('Quick Pay'), findsOneWidget);
        expect(find.text('Add Borrower'), findsOneWidget);
        final openQuickPayOpacity = tester.widget<AnimatedOpacity>(
          find
              .ancestor(
                of: find.text('Quick Pay'),
                matching: find.byType(AnimatedOpacity),
              )
              .first,
        );
        expect(openQuickPayOpacity.opacity, 1.0);

        // Enabling read-only mode collapses the open quick menu and disables +
        BackupFreshnessService.isReadOnlyMode.value = true;
        await tester.pumpAndSettle();
        expect(find.byTooltip('Read-only mode'), findsOneWidget);
        expect(find.byTooltip('Close quick actions'), findsNothing);
        final lockedQuickPayOpacity = tester.widget<AnimatedOpacity>(
          find
              .ancestor(
                of: find.text('Quick Pay'),
                matching: find.byType(AnimatedOpacity),
              )
              .first,
        );
        expect(lockedQuickPayOpacity.opacity, 0.0);
        expect(tester.takeException(), isNull);

        // Dispose widget tree and advance past any internal timeout timers
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 12));
      },
    );
  });
}
