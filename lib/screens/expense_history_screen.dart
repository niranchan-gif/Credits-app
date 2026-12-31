import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../providers/loan_provider.dart';
import '../utils/app_colors.dart';
import '../utils/app_typography.dart';
import '../utils/fmt.dart';
import '../widgets/app_ui.dart';
import '../widgets/premium_card.dart';

class ExpenseHistoryScreen extends StatefulWidget {
  const ExpenseHistoryScreen({super.key});

  @override
  State<ExpenseHistoryScreen> createState() => _ExpenseHistoryScreenState();
}

class _ExpenseHistoryScreenState extends State<ExpenseHistoryScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Expense History'),
      ),
      body: Consumer<LoanProvider>(
        builder: (context, provider, _) {
          final expenses = provider.expenses;
          final totalExpenses = provider.totalExpenses;

          if (expenses.isEmpty) {
            return const AppEmptyState(
              icon: Icons.receipt_long,
              title: 'No expenses recorded',
              subtitle: 'Added expenses will appear in this list.',
            );
          }

          return Column(
            children: [
              // Summary card
              Padding(
                padding: const EdgeInsets.all(16),
                child: PremiumCard(
                  borderRadius: 16,
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Total Expenses',
                        style: AppTypography.label(
                          fontSize: 14,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            fmtINR(totalExpenses),
                            style: AppTypography.amountCard(
                              color: AppColors.errorFor(Theme.of(context).brightness == Brightness.dark),
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Expenses list
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
                  itemCount: expenses.length,
                  itemBuilder: (context, index) {
                    final expense = expenses[index];
                    final dateStr =
                        DateFormat('dd MMM yyyy').format(expense.expenseDate);
                    const categoryColors = {
                      'General': Color(0xFF666666),
                      'Transport': Color(0xFF2196F3),
                      'Food': Color(0xFF4CAF50),
                      'Utilities': Color(0xFFFF9800),
                      'Maintenance': Color(0xFF9C27B0),
                      'Other': Color(0xFF757575),
                    };

                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: PremiumCard(
                        borderRadius: 16,
                        padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
                        child: Row(
                        children: [
                          // Category icon
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: (categoryColors[expense.category] ??
                                      const Color(0xFF666666))
                                  .withValues( alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              _getCategoryIcon(expense.category),
                              color: categoryColors[expense.category] ??
                                  const Color(0xFF666666),
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Category and date
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  expense.category,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  dateStr,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey,
                                  ),
                                ),
                                if (expense.notes != null &&
                                    expense.notes!.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      expense.notes!,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Theme.of(context).colorScheme.onSurfaceVariant.withValues( alpha: 0.7),
                                        fontStyle: FontStyle.italic,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Amount and delete button
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                fmtINR(expense.amount),
                                style: AppTypography.amountList(
                                  color: AppColors.errorFor(Theme.of(context).brightness == Brightness.dark),
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              AppIconAction(
                                icon: Icons.delete_outline,
                                color: AppColors.errorFor(Theme.of(context).brightness == Brightness.dark).withValues(alpha: 0.8),
                                tooltip: 'Delete expense',
                                onPressed: () =>
                                    _deleteExpense(context, expense.id!),
                              ),
                            ],
                          ),
                        ],
                      ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'Transport':
        return Icons.directions_car;
      case 'Food':
        return Icons.restaurant;
      case 'Utilities':
        return Icons.home;
      case 'Maintenance':
        return Icons.build;
      case 'General':
      default:
        return Icons.receipt_long;
    }
  }

  void _deleteExpense(BuildContext context, int expenseId) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Expense?'),
        content: const Text('This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final messenger = ScaffoldMessenger.of(context);
              await context.read<LoanProvider>().deleteExpense(expenseId);
              if (mounted) {
                messenger.showSnackBar(
                  const SnackBar(content: Text('Expense deleted')),
                );
              }
            },
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}

