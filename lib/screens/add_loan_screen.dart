import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:intl/intl.dart';

import '../models/borrower.dart';
import '../models/loan.dart';
import '../providers/loan_provider.dart';
import '../utils/app_colors.dart';
import '../utils/app_typography.dart';
import '../widgets/app_keyboard/app_keyboard.dart';
import '../widgets/app_ui.dart';
import '../widgets/premium_card.dart';

class AddLoanScreen extends StatefulWidget {
  final Borrower borrower;

  const AddLoanScreen({super.key, required this.borrower});

  @override
  State<AddLoanScreen> createState() => _AddLoanScreenState();
}

class _AddLoanScreenState extends State<AddLoanScreen> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _loanAmountCtrl;
  late TextEditingController _interestAmountCtrl;
  late TextEditingController _installmentDaysCtrl;
  late TextEditingController _notesCtrl;
  late TextEditingController _loanDateCtrl;

  DateTime _loanDate = DateTime.now();
  bool _isSaving = false;

  DateTime? get _calculatedEndDate {
    final daysText = _installmentDaysCtrl.text.trim();
    if (daysText.isEmpty) return null;
    final days = int.tryParse(daysText);
    if (days == null) return null;
    return _loanDate.add(Duration(days: days));
  }

  @override
  void initState() {
    super.initState();
    _loanAmountCtrl = TextEditingController();
    _interestAmountCtrl = TextEditingController();
    _installmentDaysCtrl = TextEditingController();
    _notesCtrl = TextEditingController();
    _loanDateCtrl = TextEditingController(
      text: DateFormat('dd MMMM yyyy').format(_loanDate),
    );
  }

  @override
  void dispose() {
    _loanAmountCtrl.dispose();
    _interestAmountCtrl.dispose();
    _installmentDaysCtrl.dispose();
    _notesCtrl.dispose();
    _loanDateCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final picked = await showDatePicker(
      context: context,
      initialDate: _loanDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
                primary: AppColors.accentFor(isDark),
                surface: Theme.of(context).colorScheme.surface,
              ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        _loanDate = picked;
        _loanDateCtrl.text = DateFormat('dd MMMM yyyy').format(_loanDate);
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    final daysText = _installmentDaysCtrl.text.trim();
    final installmentDays = daysText.isNotEmpty ? int.tryParse(daysText) : null;

    final loan = Loan(
      borrowerId: widget.borrower.id!,
      loanAmount: double.parse(_loanAmountCtrl.text.trim()),
      interestAmount: double.parse(
        _interestAmountCtrl.text.trim().isEmpty
            ? '0'
            : _interestAmountCtrl.text.trim(),
      ),
      loanDate: _loanDate,
      installmentDays: installmentDays,
      endDate: _calculatedEndDate,
      notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
    );

    await context.read<LoanProvider>().addLoan(loan);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = AppColors.accentFor(isDark);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Add New Loan'),
      ),
      body: SafeArea(
        top: false,
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
            children: [
              AppSectionHeader(
                title: 'Borrower',
                trailing: AppStatusBadge(
                  label: widget.borrower.displayBorrowerCode,
                  color: accent,
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  widget.borrower.name,
                  style: AppTypography.borrowerName(
                    color: AppColors.primaryText(isDark),
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              PremiumCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    _buildField(
                      controller: _loanAmountCtrl,
                      label: 'Loan Amount (₹)',
                      icon: LucideIcons.coins,
                      keyboardType: TextInputType.number,
                      validator: (v) => v == null || v.trim().isEmpty
                          ? 'Amount required'
                          : null,
                    ),
                    const SizedBox(height: 14),
                    GestureDetector(
                      onTap: _pickDate,
                      child: AbsorbPointer(
                        child: _buildField(
                          controller: _loanDateCtrl,
                          label: 'Loan Date',
                          icon: LucideIcons.calendar,
                          readOnly: true,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _buildField(
                      controller: _installmentDaysCtrl,
                      label: 'Duration (Days)',
                      icon: LucideIcons.timer,
                      keyboardType: TextInputType.number,
                      onChanged: (v) => setState(() {}),
                    ),
                    if (_calculatedEndDate != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: isDark ? 0.14 : 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.22),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              LucideIcons.calendarCheck,
                              size: 15,
                              color: accent,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                'Ends on ${DateFormat('dd MMM yyyy').format(_calculatedEndDate!)}',
                                style: AppTypography.label(
                                  color: accent,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    _buildField(
                      controller: _interestAmountCtrl,
                      label: 'Interest Amount (₹)',
                      icon: LucideIcons.trendingUp,
                      keyboardType: TextInputType.number,
                      validator: (v) =>
                          v == null || v.trim().isEmpty ? 'Required' : null,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              const AppSectionHeader(title: 'Additional Notes'),
              const SizedBox(height: 10),
              PremiumCard(
                padding: const EdgeInsets.all(18),
                child: _buildField(
                  controller: _notesCtrl,
                  label: 'Internal Notes',
                  icon: LucideIcons.stickyNote,
                  maxLines: 3,
                ),
              ),
              const SizedBox(height: 28),
              SizedBox(
                height: 54,
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _save,
                  child: _isSaving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Create Loan'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
    void Function(String)? onChanged,
    int maxLines = 1,
    bool readOnly = false,
  }) {
    final appKbType = keyboardType == TextInputType.number
        ? AppKeyboardType.number
        : (keyboardType == TextInputType.phone
            ? AppKeyboardType.phone
            : AppKeyboardType.text);

    return AppTextFormField(
      controller: controller,
      labelText: label,
      prefixIcon: icon,
      keyboardType: appKbType,
      textInputAction: AppKeyboardAction.next,
      maxLines: maxLines,
      validator: validator,
      onChanged: onChanged,
      readOnly: readOnly,
    );
  }
}
