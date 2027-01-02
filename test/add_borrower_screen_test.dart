import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:credit/models/borrower.dart';
import 'package:credit/models/expense.dart';
import 'package:credit/models/loan.dart';
import 'package:credit/models/service_cost.dart';
import 'package:credit/providers/loan_provider.dart';
import 'package:credit/screens/add_borrower_screen.dart';
import 'package:credit/utils/app_theme.dart';
import 'package:credit/widgets/app_keyboard/app_keyboard.dart';
import 'package:credit/widgets/glass_background.dart';

class _TestLoanProvider extends ChangeNotifier implements LoanProvider {
  List<Borrower> existingBorrowers = [];
  String generatedCode = '229';
  Borrower? addedBorrower;
  Loan? addedLoan;
  Borrower? updatedBorrower;

  @override
  List<Borrower> get borrowers => existingBorrowers;

  @override
  Future<String> generateBorrowerCode() async => generatedCode;

  @override
  Future<void> addBorrower(Borrower b, [Loan? initialLoan]) async {
    addedBorrower = b;
    addedLoan = initialLoan;
  }

  @override
  Future<void> updateBorrower(Borrower b) async {
    updatedBorrower = b;
  }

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
  double get totalServiceCosts => 0.0;

  @override
  List<ServiceCost> get serviceCosts => [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _wrapScreen({
  required Widget child,
  required LoanProvider provider,
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<LoanProvider>.value(value: provider),
    ],
    child: MaterialApp(
      themeMode: themeMode,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      builder: (context, inner) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(textScaler: TextScaler.linear(textScale)),
          child: GlassBackground(
            child: AppKeyboardOverlay(child: inner!),
          ),
        );
      },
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

  testWidgets(
    'AddBorrowerScreen renders clean bento UI, validates, picks date, and submits',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await AppKeyboardController.instance.setUseNativeKeyboard(true);
      final provider = _TestLoanProvider();
      await tester.pumpWidget(
        _wrapScreen(
          child: const AddBorrowerScreen(),
          provider: provider,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('New borrower'), findsOneWidget);
      expect(find.text('229'), findsOneWidget);
      expect(find.text('Borrower code'), findsOneWidget);
      expect(find.text('#'), findsNothing);
      expect(find.text('Borrower name'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Borrower code')).dy,
          lessThan(tester.getTopLeft(find.text('Borrower name')).dy));
      final codeField = find.widgetWithText(TextFormField, '229');
      final nameField = find.widgetWithText(TextFormField, 'Enter name');
      final phoneField =
          find.widgetWithText(TextFormField, 'Enter phone number');
      expect(tester.getSize(codeField).height,
          closeTo(tester.getSize(nameField).height, 3));
      expect(tester.getSize(phoneField).height,
          closeTo(tester.getSize(nameField).height, 3));
      expect(find.text('Phone number'), findsOneWidget);
      expect(find.text('Address (optional)'), findsOneWidget);
      expect(find.text('Loan details'), findsOneWidget);
      expect(find.text('Loan amount'), findsOneWidget);
      expect(find.text('Interest amount'), findsOneWidget);
      expect(find.text('Loan date'), findsOneWidget);
      expect(
        find.text(DateFormat('dd MMM yyyy').format(DateTime.now())),
        findsOneWidget,
      );
      expect(find.text('Duration (days)'), findsOneWidget);
      expect(find.text('Additional notes'), findsOneWidget);
      expect(find.text('Create borrower'), findsOneWidget);

      // Required validation works cleanly.
      await tester.tap(find.text('Create borrower'));
      await tester.pumpAndSettle();
      expect(find.text('Name required'), findsOneWidget);
      expect(find.text('Required'), findsNWidgets(2));
      expect(provider.addedBorrower, isNull);

      // The borrower code is directly editable above the name.
      await tester.ensureVisible(codeField);
      await tester.tap(codeField);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, '229'),
        '230',
      );

      // Enter Tamil name, phone, address, loan, interest, duration, notes.
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Enter name'),
        'திருமதி மீனாட்சி சுந்தரம்',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Enter phone number'),
        '9876543210',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Enter address'),
        '14 மேற்கு வீதி, மதுரை',
      );

      final amountFields = find.widgetWithText(TextFormField, 'Enter amount');
      expect(amountFields, findsNWidgets(2));
      await tester.ensureVisible(amountFields.at(0));
      await tester.enterText(amountFields.at(0), '25000');
      await tester.ensureVisible(amountFields.at(1));
      await tester.enterText(amountFields.at(1), '2500');
      await tester
          .ensureVisible(find.widgetWithText(TextFormField, 'Enter days'));
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Enter days'),
        '100',
      );
      await tester.pumpAndSettle();

      final expectedEnd = DateFormat('dd MMM yyyy')
          .format(DateTime.now().add(const Duration(days: 100)));
      expect(find.text('Ends on $expectedEnd'), findsOneWidget);

      await tester.ensureVisible(find.text('Loan date'));
      await tester.tap(find.text('Loan date'));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await tester
          .ensureVisible(find.widgetWithText(TextFormField, 'Internal notes'));
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Internal notes'),
        'Morning collection route',
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Create borrower'));
      await tester.tap(find.text('Create borrower'));
      await tester.pumpAndSettle();

      expect(provider.addedBorrower, isNotNull);
      expect(provider.addedBorrower!.borrowerCode, '230');
      expect(provider.addedBorrower!.name, 'திருமதி மீனாட்சி சுந்தரம்');
      expect(provider.addedBorrower!.phone, '9876543210');
      expect(provider.addedBorrower!.address, '14 மேற்கு வீதி, மதுரை');
      expect(provider.addedBorrower!.notes, 'Morning collection route');
      expect(provider.addedLoan, isNotNull);
      expect(provider.addedLoan!.loanAmount, 25000);
      expect(provider.addedLoan!.interestAmount, 2500);
      expect(provider.addedLoan!.installmentDays, 100);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Pressing system back when custom keyboard is open closes keyboard instead of popping route',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await AppKeyboardController.instance.setUseNativeKeyboard(false);

      final provider = _TestLoanProvider();
      await tester.pumpWidget(
        _wrapScreen(
          provider: provider,
          child: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const AddBorrowerScreen(),
                    ),
                  ),
                  child: const Text('Open Add'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Add'));
      await tester.pumpAndSettle();
      expect(find.text('New borrower'), findsOneWidget);
      expect(find.text('Create borrower'), findsOneWidget);

      // Focus name field -> custom AppKeyboard opens cleanly.
      await tester.tap(find.widgetWithText(TextFormField, 'Enter name'));
      await tester.pumpAndSettle();
      expect(AppKeyboardController.instance.isVisible, isTrue);
      expect(find.byType(AppKeyboardView), findsOneWidget);
      expect(find.text('Create borrower'), findsOneWidget);

      // System Back closes the keyboard cleanly and keeps user on New borrower.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(AppKeyboardController.instance.isVisible, isFalse);
      expect(find.text('New borrower'), findsOneWidget);
      expect(find.text('Create borrower'), findsOneWidget);

      // Pressing Back again now pops AddBorrowerScreen.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Open Add'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'AddBorrowerScreen adapts cleanly at 320px and 1.4x text scale and supports edit mode',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await AppKeyboardController.instance.setUseNativeKeyboard(true);
      final provider = _TestLoanProvider();
      await tester.pumpWidget(
        _wrapScreen(
          child: const AddBorrowerScreen(),
          provider: provider,
          textScale: 1.4,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('New borrower'), findsOneWidget);
      expect(find.text('Create borrower'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final existing = Borrower(
        id: 1,
        borrowerCode: '105',
        name: 'Arun Kumar',
        phone: '9876543210',
        address: 'South Street',
        notes: 'Existing note',
      );
      await tester.pumpWidget(
        _wrapScreen(
          child: AddBorrowerScreen(
            key: const ValueKey('edit_borrower'),
            borrower: existing,
          ),
          provider: provider,
          themeMode: ThemeMode.dark,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Edit borrower'), findsOneWidget);
      expect(find.text('105'), findsOneWidget);
      expect(find.text('Loan details'), findsNothing);
      expect(find.text('Update profile'), findsOneWidget);

      await tester.tap(find.text('Update profile'));
      await tester.pumpAndSettle();
      expect(provider.updatedBorrower, isNotNull);
      expect(provider.updatedBorrower!.name, 'Arun Kumar');
      expect(tester.takeException(), isNull);
    },
  );
}
