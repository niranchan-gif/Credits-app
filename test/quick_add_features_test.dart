import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:credit/database/db_helper.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
  });

  test('Test getTotalCollectedOnDate and getLastPaymentBorrowerCode', () async {
    final dbHelper = DBHelper();
    final db = await dbHelper.database;

    await db.execute('DELETE FROM payments');
    await db.execute('DELETE FROM loans');
    await db.execute('DELETE FROM borrowers');

    // Insert borrower 1
    final b1Id = await db.insert('borrowers', {
      'sync_id': 'b-sync-1',
      'borrower_code': '101',
      'name': 'Borrower 101',
      'phone': '1234567890',
      'created_at': 1000,
      'updated_at': 1000,
      'is_deleted': 0,
      'is_dummy': 0,
    });

    // Insert borrower 2
    final b2Id = await db.insert('borrowers', {
      'sync_id': 'b-sync-2',
      'borrower_code': '102',
      'name': 'Borrower 102',
      'phone': '9876543210',
      'created_at': 2000,
      'updated_at': 2000,
      'is_deleted': 0,
      'is_dummy': 0,
    });

    // Insert active loans
    final l1Id = await db.insert('loans', {
      'sync_id': 'loan-sync-1',
      'borrower_id': b1Id,
      'loan_amount': 5000.0,
      'interest_amount': 500.0,
      'loan_date': '2026-09-13 10:00:00',
      'status': 'active',
      'created_at': 1000,
      'updated_at': 1000,
      'is_deleted': 0,
    });

    final l2Id = await db.insert('loans', {
      'sync_id': 'loan-sync-2',
      'borrower_id': b2Id,
      'loan_amount': 3000.0,
      'interest_amount': 300.0,
      'loan_date': '2026-09-13 10:00:00',
      'status': 'active',
      'created_at': 2000,
      'updated_at': 2000,
      'is_deleted': 0,
    });

    // Test total before any payments
    final today = DateTime(2026, 9, 13);
    final tomorrow = DateTime(2026, 9, 14);

    expect(await dbHelper.getTotalCollectedOnDate(today), 0.0);
    expect(await dbHelper.getLastPaymentBorrowerCode(), isNull);

    // Insert payment for borrower 1 on 2026-09-13
    await db.insert('payments', {
      'sync_id': 'pay-1',
      'loan_id': l1Id,
      'amount': 500.0,
      'payment_date': '2026-09-13T11:30:00.000',
      'created_at': 3000,
      'updated_at': 3000,
      'is_deleted': 0,
    });

    expect(await dbHelper.getTotalCollectedOnDate(today), 500.0);
    expect(await dbHelper.getLastPaymentBorrowerCode(), '101');

    // Insert another payment for borrower 2 on 2026-09-13
    await db.insert('payments', {
      'sync_id': 'pay-2',
      'loan_id': l2Id,
      'amount': 300.0,
      'payment_date': '2026-09-13 14:00:00',
      'created_at': 4000,
      'updated_at': 4000,
      'is_deleted': 0,
    });

    // Today's total is now 800.0
    expect(await dbHelper.getTotalCollectedOnDate(today), 800.0);
    // Last payment entered is now borrower 102
    expect(await dbHelper.getLastPaymentBorrowerCode(), '102');

    // Test getDateRangeReport for today (day transactions)
    final report = await dbHelper.getDateRangeReport(today, today);
    expect(report['totalCollected'], 800.0);
    final txs = report['transactions'] as List;
    // 2 loans (Lent) + 2 payments (Collected) = 4 transactions
    expect(txs.length, 4);
    expect(txs.any((t) => t['borrower_code'] == '101' && t['amount'] == 500.0 && t['type'] == 'Collected'), isTrue);
    expect(txs.any((t) => t['borrower_code'] == '102' && t['amount'] == 300.0 && t['type'] == 'Collected'), isTrue);
    expect(txs.any((t) => t['borrower_code'] == '101' && t['type'] == 'Lent'), isTrue);
    expect(txs.any((t) => t['borrower_code'] == '102' && t['type'] == 'Lent'), isTrue);

    // On tomorrow, transactions list is empty
    final tomorrowReport = await dbHelper.getDateRangeReport(tomorrow, tomorrow);
    expect(tomorrowReport['totalCollected'], 0.0);
    expect((tomorrowReport['transactions'] as List).isEmpty, isTrue);

    // Test _del_ stripping in getLastPaymentBorrowerCode and generateBorrowerCode
    final b3Id = await db.insert('borrowers', {
      'sync_id': 'b-sync-3',
      'borrower_code': '177_del_1788147239000',
      'name': 'Borrower 177',
      'phone': '1112223334',
      'created_at': 5000,
      'updated_at': 5000,
      'is_deleted': 0,
      'is_dummy': 0,
    });
    final l3Id = await db.insert('loans', {
      'sync_id': 'loan-sync-3',
      'borrower_id': b3Id,
      'loan_amount': 1000.0,
      'interest_amount': 100.0,
      'loan_date': '2026-09-13 15:00:00',
      'status': 'active',
      'created_at': 5000,
      'updated_at': 5000,
      'is_deleted': 0,
    });
    await db.insert('payments', {
      'sync_id': 'pay-3',
      'loan_id': l3Id,
      'amount': 200.0,
      'payment_date': '2026-09-13 16:00:00',
      'created_at': 6000,
      'updated_at': 6000,
      'is_deleted': 0,
    });

    // Even though DB has '177_del_1788147239000', getLastPaymentBorrowerCode must return '177'
    expect(await dbHelper.getLastPaymentBorrowerCode(), '177');

    // generateBorrowerCode must parse '177' and return '178'
    expect(await dbHelper.generateBorrowerCode(), '178');

    // Test moveToActiveBorrower restores clean code
    await dbHelper.moveToActiveBorrower(b3Id);
    final updatedB3 = await db.query('borrowers', where: 'id = ?', whereArgs: [b3Id]);
    expect(updatedB3.first['borrower_code'], '177');
  });

  test('Test closed loan duration finishes on last transaction day and active loan calculates to today', () async {
    final dbHelper = DBHelper();
    final db = await dbHelper.database;

    await db.execute('DELETE FROM payments');
    await db.execute('DELETE FROM loans');
    await db.execute('DELETE FROM borrowers');

    final bId = await db.insert('borrowers', {
      'sync_id': 'b-duration-1',
      'borrower_code': '201',
      'name': 'Duration Tester',
      'phone': '9998887776',
      'created_at': 1000,
      'updated_at': 1000,
      'is_deleted': 0,
      'is_dummy': 0,
    });

    // Loan started 100 days ago
    final loanStartDate = DateTime.now().subtract(const Duration(days: 100));
    final loanStartDateStr = loanStartDate.toIso8601String();

    // 1. Insert an active loan
    await db.insert('loans', {
      'sync_id': 'loan-active-1',
      'borrower_id': bId,
      'loan_amount': 1000.0,
      'interest_amount': 100.0,
      'loan_date': loanStartDateStr,
      'status': 'active',
      'created_at': 1000,
      'updated_at': 1000,
      'is_deleted': 0,
    });

    final activeLoans = await dbHelper.getLoansForBorrower(bId);
    expect(activeLoans.first.status, 'active');
    // Active loan duration should be ~100 days (calculates to today)
    expect(activeLoans.first.durationDays, 100);

    // 2. Insert a closed loan that closed 60 days after start (i.e. 40 days ago)
    final lastTransactionDate = loanStartDate.add(const Duration(days: 60));
    final lastTransactionDateStr = lastTransactionDate.toIso8601String();

    final closedLoanId = await db.insert('loans', {
      'sync_id': 'loan-closed-1',
      'borrower_id': bId,
      'loan_amount': 2000.0,
      'interest_amount': 200.0,
      'loan_date': loanStartDateStr,
      'end_date': lastTransactionDateStr,
      'status': 'cleared',
      'created_at': 1000,
      'updated_at': 1000,
      'is_deleted': 0,
    });

    await db.insert('payments', {
      'sync_id': 'pay-closed-1',
      'loan_id': closedLoanId,
      'amount': 2200.0,
      'payment_date': lastTransactionDateStr,
      'created_at': 2000,
      'updated_at': 2000,
      'is_deleted': 0,
    });

    // Verify getLoansForBorrower returns the closed loan with duration frozen at 60 days
    final loans = await dbHelper.getLoansForBorrower(bId);
    final closedLoan = loans.firstWhere((l) => l.id == closedLoanId);
    expect(closedLoan.status, 'cleared');
    expect(closedLoan.durationDays, 60); // Must be 60 days (not 100 days!)

    // Verify getCompletedLoans returns the exact last transaction date
    final completed = await dbHelper.getCompletedLoans();
    expect(completed.length, 1);
    expect(completed.first['id'], closedLoanId);
    expect(completed.first['end_date'], lastTransactionDateStr);

    // Verify getLoanById also returns durationDays == 60
    final fetchedLoan = await dbHelper.getLoanById(closedLoanId);
    expect(fetchedLoan, isNotNull);
    expect(fetchedLoan!.status, 'cleared');
    expect(fetchedLoan.durationDays, 60);
  });
}

