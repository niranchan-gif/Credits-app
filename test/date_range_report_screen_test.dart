import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:credit/database/db_helper.dart';
import 'package:credit/models/borrower.dart';
import 'package:credit/models/loan.dart';
import 'package:credit/models/payment.dart';
import 'package:credit/providers/loan_provider.dart';
import 'package:credit/providers/theme_provider.dart';
import 'package:credit/screens/date_range_report_screen.dart';
import 'package:credit/utils/app_theme.dart';
import 'package:credit/widgets/glass_background.dart';
import 'package:credit/widgets/sliding_glass_pill_bar.dart';

class _FakeDateRangeLoanProvider extends ChangeNotifier
    implements LoanProvider {
  bool deletedLoanCalled = false;
  bool deletedPaymentCalled = false;

  @override
  Future<void> deleteLoan(int loanId) async {
    deletedLoanCalled = true;
  }

  @override
  Future<void> deletePayment(int paymentId, int loanId) async {
    deletedPaymentCalled = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _wrapDateRangeApp({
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
      home: const DateRangeReportScreen(),
    ),
  );
}

Future<void> _pumpUntilReportLoaded(WidgetTester tester) async {
  for (int i = 0; i < 30; i++) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    if (find.text('Net cash flow').evaluate().isNotEmpty) {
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
    'DateRangeReportScreen renders sculpted cash flow, tabs, ledger rows, and delete dialog',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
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
            borrowerCode: '005',
            name: 'Kavitha',
            phone: '9876543210',
          ),
        );
        final today = DateTime.now();
        final lId = await helper.insertLoan(
          Loan(
            borrowerId: bId,
            loanAmount: 48000.0,
            interestAmount: 8000.0,
            loanDate: today,
            installmentDays: 100,
          ),
        );
        await helper.insertPayment(
          Payment(
            loanId: lId,
            amount: 124000.0,
            paymentDate: today,
          ),
        );
      });

      final provider = _FakeDateRangeLoanProvider();
      await tester.pumpWidget(_wrapDateRangeApp(provider: provider));
      await _pumpUntilReportLoaded(tester);

      expect(find.text('Date range report'), findsOneWidget);
      expect(find.text('Net cash flow'), findsOneWidget);
      expect(find.text('Collected'), findsOneWidget);
      expect(find.text('Total lent'), findsOneWidget);
      expect(find.text('39%'), findsOneWidget);
      expect(find.text('Expenses'), findsOneWidget);
      expect(find.text('Service cost'), findsOneWidget);
      expect(find.text('New borrowers'), findsNWidgets(2));
      expect(find.text('Closed loans'), findsNWidgets(2));
      expect(find.text('Daily avg. collection'), findsOneWidget);
      expect(find.byType(SlidingGlassPillBar), findsOneWidget);
      expect(find.textContaining('005 · Kavitha'), findsWidgets);
      expect(tester.takeException(), isNull);

      // Switch sliding pill tabs cleanly.
      await tester.tap(find.text('New borrowers').last);
      await tester.pumpAndSettle();
      expect(find.text('005'), findsOneWidget);

      await tester.tap(find.text('Closed loans').last);
      await tester.pumpAndSettle();
      expect(find.text('No closed loans'), findsOneWidget);

      await tester.tap(find.text('Transactions'));
      await tester.pumpAndSettle();

      // Confirm individual delete dialog calls provider delete.
      await tester.tap(find.byTooltip('Delete transaction').first);
      await tester.pumpAndSettle();
      expect(find.text('Confirm Deletion'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pump();
      await _pumpUntilReportLoaded(tester);
      expect(
        provider.deletedLoanCalled || provider.deletedPaymentCalled,
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'DateRangeReportScreen handles zero data cleanly at 320px and 1.4x text scale in dark mode',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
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

      final provider = _FakeDateRangeLoanProvider();
      await tester.pumpWidget(
        _wrapDateRangeApp(
          provider: provider,
          themeMode: ThemeMode.dark,
          textScale: 1.4,
        ),
      );
      await _pumpUntilReportLoaded(tester);

      expect(find.text('Date range report'), findsOneWidget);
      expect(find.text('Net cash flow'), findsOneWidget);
      await tester.drag(find.byType(NestedScrollView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.text('No transactions'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
