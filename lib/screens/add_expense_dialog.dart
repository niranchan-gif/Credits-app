import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:provider/provider.dart';
import '../models/expense.dart';
import '../providers/loan_provider.dart';
import '../utils/app_colors.dart';
import '../utils/app_typography.dart';
import '../widgets/app_keyboard/app_keyboard.dart';
import '../widgets/glass_card.dart';

class AddExpenseDialog extends StatefulWidget {
  const AddExpenseDialog({super.key});

  @override
  State<AddExpenseDialog> createState() => _AddExpenseDialogState();
}

class _AddExpenseDialogState extends State<AddExpenseDialog>
    with SingleTickerProviderStateMixin {
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _amountFocusNode = FocusNode();
  final _notesFocusNode = FocusNode();
  String _selectedCategory = 'General';
  DateTime _selectedDate = DateTime.now();
  bool _isSaving = false;

  late AnimationController _animCtrl;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  final List<String> _categories = [
    'General',
    'Transport',
    'Food',
    'Utilities',
    'Maintenance',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.12),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutCubic));
    _animCtrl.forward();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _amountFocusNode.requestFocus();
        AppKeyboardController.instance.attach(
          controller: _amountCtrl,
          focusNode: _amountFocusNode,
          type: AppKeyboardType.number,
          action: AppKeyboardAction.next,
          label: 'Expense Amount',
          onAction: () => _notesFocusNode.requestFocus(),
        );
      }
    });
  }

  @override
  void dispose() {
    if (AppKeyboardController.instance.currentFocusNode == _amountFocusNode ||
        AppKeyboardController.instance.currentFocusNode == _notesFocusNode) {
      AppKeyboardController.instance.hide();
    }
    _animCtrl.dispose();
    _amountFocusNode.dispose();
    _notesFocusNode.dispose();
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (date != null) {
      setState(() => _selectedDate = date);
    }
  }

  void _submitExpense() async {
    final amount = double.tryParse(_amountCtrl.text.trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid amount')),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final expense = Expense(
        amount: amount,
        expenseDate: _selectedDate,
        category: _selectedCategory,
        notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      );

      await context.read<LoanProvider>().addExpense(expense);

      if (mounted) {
        AppKeyboardController.instance.hide();
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Expense ₹${amount.toStringAsFixed(0)} added'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return FadeTransition(
      opacity: _fadeAnim,
      child: SlideTransition(
        position: _slideAnim,
        child: Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          backgroundColor: Colors.transparent,
          elevation: 0,
          child: GlassCard(
            borderRadius: 24,
            blur: 22,
            color: AppColors.sheetSurface(isDark),
            padding: const EdgeInsets.all(22),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Add Expense',
                          style: AppTypography.screenTitle(
                            color: AppColors.primaryText(isDark),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        icon: Icon(
                          LucideIcons.x,
                          size: 19,
                          color: AppColors.secondaryText(isDark),
                        ),
                        onPressed: () {
                          AppKeyboardController.instance.hide();
                          Navigator.pop(context);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _amountCtrl,
                    focusNode: _amountFocusNode,
                    keyboardType:
                        AppKeyboardController.instance.useNativeKeyboard
                            ? const TextInputType.numberWithOptions(decimal: true)
                            : TextInputType.none,
                    showCursor: true,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d+\.?\d{0,2}'),
                      ),
                    ],
                    onTap: () {
                      if (!AppKeyboardController.instance.useNativeKeyboard) {
                        AppKeyboardController.instance.attach(
                          controller: _amountCtrl,
                          focusNode: _amountFocusNode,
                          type: AppKeyboardType.number,
                          action: AppKeyboardAction.next,
                          label: 'Expense Amount',
                          onAction: () => _notesFocusNode.requestFocus(),
                        );
                      }
                    },
                    style: TextStyle(color: cs.onSurface),
                    decoration: const InputDecoration(
                      labelText: 'Amount (₹)',
                      prefixIcon: Icon(LucideIcons.indianRupee, size: 18),
                    ),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: _selectedCategory,
                    dropdownColor: cs.surface,
                    style: TextStyle(color: cs.onSurface),
                    items: _categories
                        .map(
                          (cat) => DropdownMenuItem(
                            value: cat,
                            child: Text(cat),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => _selectedCategory = val);
                      }
                    },
                    decoration: const InputDecoration(
                      labelText: 'Category',
                      prefixIcon: Icon(LucideIcons.tag, size: 18),
                    ),
                  ),
                  const SizedBox(height: 14),
                  InkWell(
                    onTap: _selectDate,
                    borderRadius: BorderRadius.circular(14),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Date',
                        prefixIcon: Icon(LucideIcons.calendar, size: 18),
                      ),
                      child: Text(
                        '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}',
                        style: TextStyle(fontSize: 14, color: cs.onSurface),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _notesCtrl,
                    focusNode: _notesFocusNode,
                    keyboardType:
                        AppKeyboardController.instance.useNativeKeyboard
                            ? TextInputType.text
                            : TextInputType.none,
                    showCursor: true,
                    onTap: () {
                      if (!AppKeyboardController.instance.useNativeKeyboard) {
                        AppKeyboardController.instance.attach(
                          controller: _notesCtrl,
                          focusNode: _notesFocusNode,
                          type: AppKeyboardType.text,
                          action: AppKeyboardAction.done,
                          label: 'Notes',
                          onAction: () => AppKeyboardController.instance.hide(),
                        );
                      }
                    },
                    style: TextStyle(color: cs.onSurface),
                    decoration: const InputDecoration(
                      labelText: 'Notes (optional)',
                      prefixIcon: Icon(LucideIcons.stickyNote, size: 18),
                    ),
                    maxLines: 2,
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            AppKeyboardController.instance.hide();
                            Navigator.pop(context);
                          },
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: _isSaving ? null : _submitExpense,
                          child: _isSaving
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('Add Expense'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
