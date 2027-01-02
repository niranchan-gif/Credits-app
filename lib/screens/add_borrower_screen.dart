import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/borrower.dart';
import '../models/loan.dart';
import '../providers/loan_provider.dart';
import '../utils/app_colors.dart';
import '../utils/app_typography.dart';
import '../widgets/app_keyboard/app_keyboard.dart';
import '../widgets/glass_card.dart';

class AddBorrowerScreen extends StatefulWidget {
  final Borrower? borrower;

  const AddBorrowerScreen({super.key, this.borrower});

  @override
  State<AddBorrowerScreen> createState() => _AddBorrowerScreenState();
}

class _AddBorrowerScreenState extends State<AddBorrowerScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _codeCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _loanAmountCtrl;
  late final TextEditingController _interestAmountCtrl;
  late final TextEditingController _installmentDaysCtrl;
  late final TextEditingController _notesCtrl;

  final _codeFocus = FocusNode();
  final _nameFocus = FocusNode();
  final _phoneFocus = FocusNode();
  final _addressFocus = FocusNode();
  final _loanAmountFocus = FocusNode();
  final _interestAmountFocus = FocusNode();
  final _daysFocus = FocusNode();
  final _notesFocus = FocusNode();

  DateTime _loanDate = DateTime.now();
  bool _isSaving = false;

  bool get _isEditMode => widget.borrower != null;

  bool get _isCodeReadOnly => _isEditMode && widget.borrower?.isDummy != true;

  DateTime? _calculateEndDate(String rawDays) {
    final daysText = rawDays.trim();
    if (daysText.isEmpty) return null;
    final days = int.tryParse(daysText);
    if (days == null) return null;
    return _loanDate.add(Duration(days: days));
  }

  String _normalizedCode() {
    final raw = _codeCtrl.text.trim();
    if (raw.startsWith('#')) {
      return raw.substring(1).trim();
    }
    return raw;
  }

  @override
  void initState() {
    super.initState();
    final b = widget.borrower;
    _codeCtrl = TextEditingController(
        text: (b?.displayBorrowerCode ?? '').replaceFirst(RegExp(r'^#'), ''));
    _nameCtrl = TextEditingController(text: b?.name ?? '');
    _phoneCtrl = TextEditingController(text: b?.phone ?? '');
    _addressCtrl = TextEditingController(text: b?.address ?? '');
    _loanAmountCtrl = TextEditingController();
    _interestAmountCtrl = TextEditingController();
    _installmentDaysCtrl = TextEditingController();
    _notesCtrl = TextEditingController(text: b?.notes ?? '');

    for (final node in [
      _nameFocus,
      _phoneFocus,
      _addressFocus,
      _loanAmountFocus,
      _interestAmountFocus,
      _daysFocus,
      _notesFocus,
    ]) {
      node.addListener(_handleFieldFocusChanged);
    }

    if (b == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final code = await context.read<LoanProvider>().generateBorrowerCode();
        if (mounted && _codeCtrl.text.isEmpty) {
          setState(() => _codeCtrl.text = code.replaceFirst(RegExp(r'^#'), ''));
        }
      });
    }
  }

  @override
  void didUpdateWidget(AddBorrowerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.borrower != widget.borrower) {
      final b = widget.borrower;
      _codeCtrl.text =
          (b?.displayBorrowerCode ?? '').replaceFirst(RegExp(r'^#'), '');
      _nameCtrl.text = b?.name ?? '';
      _phoneCtrl.text = b?.phone ?? '';
      _addressCtrl.text = b?.address ?? '';
      _notesCtrl.text = b?.notes ?? '';
    }
  }

  void _handleFieldFocusChanged() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    for (final node in [
      _nameFocus,
      _phoneFocus,
      _addressFocus,
      _loanAmountFocus,
      _interestAmountFocus,
      _daysFocus,
      _notesFocus,
    ]) {
      node.removeListener(_handleFieldFocusChanged);
    }

    _codeFocus.dispose();
    _nameFocus.dispose();
    _phoneFocus.dispose();
    _addressFocus.dispose();
    _loanAmountFocus.dispose();
    _interestAmountFocus.dispose();
    _daysFocus.dispose();
    _notesFocus.dispose();

    _codeCtrl.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _loanAmountCtrl.dispose();
    _interestAmountCtrl.dispose();
    _installmentDaysCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _dismissKeyboard() {
    FocusScope.of(context).unfocus();
    AppKeyboardController.instance.hide();
  }

  void _beginCodeEdit() {
    if (_isCodeReadOnly) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _codeFocus.requestFocus();
      }
    });
  }

  Future<void> _pickDate() async {
    _dismissKeyboard();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final picked = await showDatePicker(
      context: context,
      initialDate: _loanDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
                  primary: AppColors.accentFor(isDark),
                  surface: Theme.of(context).colorScheme.surface,
                ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && mounted) {
      setState(() => _loanDate = picked);
    }
  }

  Future<void> _save() async {
    _dismissKeyboard();
    final formValid = _formKey.currentState?.validate() ?? false;
    final code = _normalizedCode();

    if (code.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('ID required'),
          backgroundColor: AppColors.error,
        ),
      );
      _beginCodeEdit();
      return;
    }
    if (!formValid) return;

    final provider = context.read<LoanProvider>();

    if (!_isEditMode || widget.borrower?.isDummy == true) {
      final existingWithCode = provider.borrowers.where(
        (b) =>
            (b.borrowerCode.toLowerCase() == code.toLowerCase() ||
                b.displayBorrowerCode.toLowerCase() == code.toLowerCase()) &&
            b.id != widget.borrower?.id,
      );
      if (existingWithCode.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('A borrower with this code already exists!'),
            backgroundColor: AppColors.error,
          ),
        );
        return;
      }
    }

    setState(() => _isSaving = true);

    final borrower = Borrower(
      id: widget.borrower?.id,
      syncId: widget.borrower?.syncId,
      borrowerCode: code,
      name: _nameCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      address:
          _addressCtrl.text.trim().isEmpty ? null : _addressCtrl.text.trim(),
      notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      isDummy: widget.borrower?.isDummy ?? false,
      isClosed: widget.borrower?.isClosed ?? false,
      isDeleted: widget.borrower?.isDeleted ?? false,
      createdAt: widget.borrower?.createdAt ?? 0,
      updatedAt: widget.borrower?.updatedAt ?? 0,
    );

    Loan? initialLoan;
    if (!_isEditMode) {
      final daysText = _installmentDaysCtrl.text.trim();
      final installmentDays =
          daysText.isNotEmpty ? int.tryParse(daysText) : null;
      initialLoan = Loan(
        borrowerId: 0,
        loanAmount: double.parse(_loanAmountCtrl.text.trim()),
        interestAmount: double.parse(
          _interestAmountCtrl.text.trim().isEmpty
              ? '0'
              : _interestAmountCtrl.text.trim(),
        ),
        loanDate: _loanDate,
        installmentDays: installmentDays,
        endDate: _calculateEndDate(daysText),
      );
    }

    if (_isEditMode) {
      await provider.updateBorrower(borrower);
    } else {
      await provider.addBorrower(borrower, initialLoan);
    }

    if (mounted) Navigator.pop(context);
  }

  TextStyle _inputStyle(bool isDark) => AppTypography.body(
        color: AppColors.primaryText(isDark),
        fontSize: 14.5,
        fontWeight: FontWeight.w500,
      ).copyWith(fontFeatures: AppTypography.tabularFeatures);

  InputDecoration _fieldDecoration({
    required bool isDark,
    required String hint,
    String? prefix,
    IconData? suffix,
  }) {
    final accent = AppColors.accentFor(isDark);
    OutlineInputBorder outline(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: BorderSide(color: color, width: width),
        );
    final border = outline(accent.withValues(alpha: isDark ? 0.22 : 0.16));
    final error = outline(AppColors.errorFor(isDark));
    return InputDecoration(
      hintText: hint,
      hintStyle: AppTypography.body(
        color: AppColors.tertiaryText(isDark),
        fontSize: 14.5,
      ),
      prefixText: prefix,
      prefixStyle: _inputStyle(isDark).copyWith(color: accent),
      suffixIcon: suffix == null ? null : Icon(suffix, size: 17, color: accent),
      suffixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 44),
      filled: true,
      fillColor:
          isDark ? AppColors.surfaceElevatedDark : const Color(0xFFF4F8F5),
      isDense: true,
      constraints: const BoxConstraints(minHeight: 48),
      border: border,
      enabledBorder: border,
      focusedBorder: outline(accent.withValues(alpha: 0.78), 1.4),
      errorBorder: error,
      focusedErrorBorder: outline(AppColors.errorFor(isDark), 1.4),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
      errorStyle: AppTypography.secondary(
        color: AppColors.errorFor(isDark),
        fontSize: 11,
      ).copyWith(height: 1.15),
      errorMaxLines: 2,
    );
  }

  Widget _fieldLabel(bool isDark, String label, Widget child) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label,
              style: AppTypography.label(
                  color: AppColors.secondaryText(isDark),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          child,
        ],
      );

  Widget _input({
    required bool isDark,
    required String label,
    required String hint,
    required TextEditingController controller,
    required FocusNode focus,
    required AppKeyboardType keyboard,
    required VoidCallback onSubmitted,
    String? Function(String?)? validator,
    String? prefix,
    IconData? suffix,
    bool readOnly = false,
    int maxLines = 1,
    AppKeyboardAction action = AppKeyboardAction.next,
  }) =>
      _fieldLabel(
          isDark,
          label,
          AppTextFormField(
            controller: controller,
            focusNode: focus,
            labelText: label,
            keyboardType: keyboard,
            textInputAction: action,
            maxLines: maxLines,
            minLines: 1,
            readOnly: readOnly,
            onFieldSubmitted: onSubmitted,
            validator: validator,
            style: _inputStyle(isDark),
            decoration: _fieldDecoration(
                isDark: isDark, hint: hint, prefix: prefix, suffix: suffix),
          ));

  Widget _fieldPair(Widget first, Widget second, double textScale) =>
      LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 300 || textScale >= 1.35) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [first, const SizedBox(height: 12), second],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: first),
              const SizedBox(width: 12),
              Expanded(child: second)
            ],
          );
        },
      );

  List<BoxShadow> _subtleGlassShadow(bool isDark) {
    return [
      BoxShadow(
        color: const Color(0xFF0F241D).withValues(alpha: isDark ? 0.18 : 0.035),
        blurRadius: 14,
        offset: const Offset(0, 4),
      ),
    ];
  }

  Color _glassFill(bool isDark, {double lightAlpha = 0.76}) {
    return isDark
        ? AppColors.cardSurface(true)
        : Colors.white.withValues(alpha: lightAlpha);
  }

  Border _glassBorder(bool isDark, {bool focused = false}) {
    final accent = AppColors.accentFor(isDark);
    if (focused) {
      return Border.all(
        color: accent.withValues(alpha: isDark ? 0.60 : 0.45),
        width: 1.3,
      );
    }
    return Border.all(
      color: isDark
          ? AppColors.subtleBorder(true)
          : Colors.white.withValues(alpha: 0.92),
      width: 1.0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final textScale = media.textScaler.scale(1.0);
    final horizontalPad = media.size.width < 360 ? 14.0 : 18.0;

    return AnimatedBuilder(
      animation: AppKeyboardController.instance,
      builder: (context, child) {
        final kbController = AppKeyboardController.instance;
        final isCustomKeyboardOpen = kbController.isVisible;
        final isKeyboardVisible =
            isCustomKeyboardOpen || media.viewInsets.bottom > 0;

        return PopScope(
          // Intercept back while the custom in-app keyboard is open so pressing
          // Back closes the keyboard cleanly instead of exiting Add Borrower.
          canPop: !isCustomKeyboardOpen,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (AppKeyboardController.instance.isVisible) {
              _dismissKeyboard();
            }
          },
          child: Scaffold(
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            resizeToAvoidBottomInset: true,
            body: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _dismissKeyboard,
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    _buildHeader(
                      context,
                      isDark: isDark,
                      media: media,
                      horizontalPad: horizontalPad,
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: EdgeInsets.fromLTRB(
                          horizontalPad,
                          8,
                          horizontalPad,
                          20,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildPersonalDetailsCard(isDark: isDark),
                            if (!_isEditMode) ...[
                              const SizedBox(height: 20),
                              _buildLoanDetailsHeader(isDark),
                              const SizedBox(height: 12),
                              _buildLoanAmountCard(
                                isDark: isDark,
                                textScale: textScale,
                              ),
                              _buildCalculatedEndDateChip(isDark),
                            ],
                            const SizedBox(height: 12),
                            _buildNotesCard(isDark),
                            if (isKeyboardVisible) ...[
                              const SizedBox(height: 18),
                              _buildCtaButton(isDark),
                            ],
                          ],
                        ),
                      ),
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      child: isKeyboardVisible
                          ? const SizedBox.shrink()
                          : _buildBottomCta(
                              isDark: isDark,
                              media: media,
                              horizontalPad: horizontalPad,
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(
    BuildContext context, {
    required bool isDark,
    required MediaQueryData media,
    required double horizontalPad,
  }) {
    final accent = AppColors.accentFor(isDark);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPad,
        media.padding.top + 8,
        horizontalPad,
        8,
      ),
      child: Row(
        children: [
          Tooltip(
            message: 'Back',
            child: GlassCard(
              borderRadius: 999,
              blur: 14,
              color: _glassFill(isDark, lightAlpha: 0.72),
              border: _glassBorder(isDark),
              boxShadow: _subtleGlassShadow(isDark),
              onTap: () {
                _dismissKeyboard();
                Navigator.pop(context);
              },
              child: SizedBox(
                width: 44,
                height: 44,
                child: Icon(
                  LucideIcons.arrowLeft,
                  size: 19,
                  color: accent,
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              _isEditMode ? 'Edit borrower' : 'New borrower',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.screenTitle(
                color: AppColors.primaryText(isDark),
              ).copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPersonalDetailsCard({
    required bool isDark,
  }) =>
      GlassCard(
        borderRadius: 22,
        blur: 16,
        color: _glassFill(isDark, lightAlpha: 0.82),
        border: _glassBorder(isDark),
        boxShadow: _subtleGlassShadow(isDark),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _input(
                isDark: isDark,
                label: 'Borrower code',
                hint: 'Enter code',
                controller: _codeCtrl,
                focus: _codeFocus,
                keyboard: AppKeyboardType.text,
                readOnly: _isCodeReadOnly,
                suffix: _isCodeReadOnly ? LucideIcons.lock : LucideIcons.pencil,
                onSubmitted: () => _nameFocus.requestFocus(),
                validator: (_) =>
                    _normalizedCode().isEmpty ? 'ID required' : null),
            const SizedBox(height: 12),
            _input(
                isDark: isDark,
                label: 'Borrower name',
                hint: 'Enter name',
                controller: _nameCtrl,
                focus: _nameFocus,
                keyboard: AppKeyboardType.text,
                maxLines: 2,
                onSubmitted: () => _phoneFocus.requestFocus(),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Name required' : null),
            const SizedBox(height: 12),
            _input(
                isDark: isDark,
                label: 'Phone number',
                hint: 'Enter phone number',
                controller: _phoneCtrl,
                focus: _phoneFocus,
                keyboard: AppKeyboardType.phone,
                onSubmitted: () => _addressFocus.requestFocus(),
                validator: (v) =>
                    v != null && v.isNotEmpty && v.trim().length < 10
                        ? 'Enter valid phone'
                        : null),
            const SizedBox(height: 12),
            _input(
                isDark: isDark,
                label: 'Address (optional)',
                hint: 'Enter address',
                controller: _addressCtrl,
                focus: _addressFocus,
                keyboard: AppKeyboardType.text,
                maxLines: 3,
                onSubmitted: () => _isEditMode
                    ? _notesFocus.requestFocus()
                    : _loanAmountFocus.requestFocus()),
          ],
        ),
      );

  Widget _buildLoanDetailsHeader(bool isDark) {
    final accent = AppColors.accentFor(isDark);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        children: [
          Flexible(
            child: Text(
              'Loan details',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.sectionHeading(
                color: AppColors.primaryText(isDark),
                fontSize: 17.5,
              ).copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              height: 1,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.14)
                  : accent.withValues(alpha: 0.18),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoanAmountCard({
    required bool isDark,
    required double textScale,
  }) {
    String? amountValidator(String? value) {
      if (value == null || value.trim().isEmpty) return 'Required';
      if (double.tryParse(value.trim()) == null) return 'Invalid';
      return null;
    }

    final principal = _input(
        isDark: isDark,
        label: 'Loan amount',
        hint: 'Enter amount',
        controller: _loanAmountCtrl,
        focus: _loanAmountFocus,
        keyboard: AppKeyboardType.number,
        prefix: '\u20b9 ',
        onSubmitted: () => _interestAmountFocus.requestFocus(),
        validator: amountValidator);
    final interest = _input(
        isDark: isDark,
        label: 'Interest amount',
        hint: 'Enter amount',
        controller: _interestAmountCtrl,
        focus: _interestAmountFocus,
        keyboard: AppKeyboardType.number,
        prefix: '\u20b9 ',
        onSubmitted: () => _daysFocus.requestFocus(),
        validator: amountValidator);
    final formattedDate = DateFormat('dd MMM yyyy').format(_loanDate);
    final date = Semantics(
      button: true,
      label: 'Loan date, $formattedDate',
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: _pickDate,
        child: _fieldLabel(
          isDark,
          'Loan date',
          InputDecorator(
            decoration: _fieldDecoration(
                isDark: isDark, hint: '', suffix: LucideIcons.calendar),
            child: Text(formattedDate, style: _inputStyle(isDark), maxLines: 1),
          ),
        ),
      ),
    );
    final duration = _input(
        isDark: isDark,
        label: 'Duration (days)',
        hint: 'Enter days',
        controller: _installmentDaysCtrl,
        focus: _daysFocus,
        keyboard: AppKeyboardType.number,
        onSubmitted: () => _notesFocus.requestFocus());
    return GlassCard(
      borderRadius: 22,
      blur: 16,
      color: _glassFill(isDark, lightAlpha: 0.82),
      border: _glassBorder(isDark),
      boxShadow: _subtleGlassShadow(isDark),
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _fieldPair(principal, interest, textScale),
        const SizedBox(height: 12),
        Divider(
            color: AppColors.accentFor(isDark).withValues(alpha: 0.12),
            height: 1),
        const SizedBox(height: 12),
        _fieldPair(date, duration, textScale),
      ]),
    );
  }

  Widget _buildCalculatedEndDateChip(bool isDark) {
    final accent = AppColors.accentFor(isDark);
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _installmentDaysCtrl,
      builder: (context, value, _) {
        final endDate = _calculateEndDate(value.text);
        return AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          child: endDate == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: isDark ? 0.14 : 0.08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.20),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          LucideIcons.calendarCheck,
                          size: 14,
                          color: accent,
                        ),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            'Ends on ${DateFormat('dd MMM yyyy').format(endDate)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.label(
                              color: accent,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }

  Widget _buildNotesCard(bool isDark) => GlassCard(
        borderRadius: 22,
        blur: 16,
        color: _glassFill(isDark, lightAlpha: 0.82),
        border: _glassBorder(isDark),
        boxShadow: _subtleGlassShadow(isDark),
        padding: const EdgeInsets.all(14),
        child: _input(
          isDark: isDark,
          label: 'Additional notes',
          hint: 'Internal notes',
          controller: _notesCtrl,
          focus: _notesFocus,
          keyboard: AppKeyboardType.text,
          maxLines: 4,
          action: AppKeyboardAction.done,
          onSubmitted: _dismissKeyboard,
        ),
      );

  Widget _buildCtaButton(bool isDark) {
    return Container(
      constraints: const BoxConstraints(minHeight: 54),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: AppColors.heroCardGradient,
        boxShadow: [
          BoxShadow(
            color: AppColors.accent.withValues(alpha: isDark ? 0.28 : 0.20),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: _isSaving ? null : _save,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 15),
            child: Center(
              child: _isSaving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      _isEditMode ? 'Update profile' : 'Create borrower',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.label(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomCta({
    required bool isDark,
    required MediaQueryData media,
    required double horizontalPad,
  }) {
    final bottomInset = math.max(media.padding.bottom, 14.0);

    return Padding(
      padding:
          EdgeInsets.fromLTRB(horizontalPad, 6, horizontalPad, bottomInset),
      child: _buildCtaButton(isDark),
    );
  }
}
