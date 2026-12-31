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
  bool _codeEditing = false;
  bool _notesExpanded = false;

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
    _codeCtrl = TextEditingController(text: b?.displayBorrowerCode ?? '');
    _nameCtrl = TextEditingController(text: b?.name ?? '');
    _phoneCtrl = TextEditingController(text: b?.phone ?? '');
    _addressCtrl = TextEditingController(text: b?.address ?? '');
    _loanAmountCtrl = TextEditingController();
    _interestAmountCtrl = TextEditingController();
    _installmentDaysCtrl = TextEditingController();
    _notesCtrl = TextEditingController(text: b?.notes ?? '');
    _notesExpanded = _notesCtrl.text.trim().isNotEmpty;

    _codeFocus.addListener(_handleCodeFocusChange);
    _notesFocus.addListener(_handleNotesFocusChange);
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
          setState(() => _codeCtrl.text = code);
        }
      });
    }
  }

  @override
  void didUpdateWidget(AddBorrowerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.borrower != widget.borrower) {
      final b = widget.borrower;
      _codeCtrl.text = b?.displayBorrowerCode ?? '';
      _nameCtrl.text = b?.name ?? '';
      _phoneCtrl.text = b?.phone ?? '';
      _addressCtrl.text = b?.address ?? '';
      _notesCtrl.text = b?.notes ?? '';
      _notesExpanded = _notesCtrl.text.trim().isNotEmpty;
    }
  }

  void _handleCodeFocusChange() {
    if (!mounted) return;
    final focused = _codeFocus.hasFocus;
    if (focused != _codeEditing) {
      setState(() => _codeEditing = focused);
    }
  }

  void _handleNotesFocusChange() {
    if (!mounted) return;
    final shouldExpand =
        _notesFocus.hasFocus || _notesCtrl.text.trim().isNotEmpty;
    if (shouldExpand != _notesExpanded) {
      setState(() => _notesExpanded = shouldExpand);
    }
  }

  void _handleFieldFocusChanged() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    _codeFocus.removeListener(_handleCodeFocusChange);
    _notesFocus.removeListener(_handleNotesFocusChange);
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
    if (!_codeEditing) {
      setState(() => _codeEditing = true);
    }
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

  InputDecoration _bentoInputDecoration({
    required bool isDark,
    required String hintText,
    required TextStyle hintStyle,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: hintStyle,
      filled: false,
      isDense: true,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      errorBorder: InputBorder.none,
      focusedErrorBorder: InputBorder.none,
      contentPadding: EdgeInsets.zero,
      errorStyle: AppTypography.secondary(
        color: AppColors.errorFor(isDark),
        fontSize: 11,
        fontWeight: FontWeight.w500,
      ).copyWith(height: 1.15),
    );
  }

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
                            _buildPersonalDetailsCard(
                              isDark: isDark,
                              textScale: textScale,
                            ),
                            if (!_isEditMode) ...[
                              const SizedBox(height: 20),
                              _buildLoanDetailsHeader(isDark),
                              const SizedBox(height: 12),
                              _buildLoanAmountCard(
                                isDark: isDark,
                                textScale: textScale,
                              ),
                              const SizedBox(height: 12),
                              _buildDateAndDurationRow(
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
          const SizedBox(width: 10),
          _buildBorrowerCodePill(isDark, accent),
        ],
      ),
    );
  }

  Widget _buildBorrowerCodePill(bool isDark, Color accent) {
    return FormField<String>(
      validator: (_) => _normalizedCode().isEmpty ? 'ID required' : null,
      builder: (field) {
        final borderColor = field.hasError
            ? AppColors.errorFor(isDark)
            : (_codeEditing
                ? accent.withValues(alpha: 0.60)
                : (isDark
                    ? AppColors.subtleBorder(true)
                    : Colors.white.withValues(alpha: 0.92)));

        return Tooltip(
          message: _isCodeReadOnly ? 'Borrower code' : 'Edit borrower code',
          child: GlassCard(
            borderRadius: 999,
            blur: 14,
            color: _glassFill(isDark, lightAlpha: 0.78),
            border: Border.all(
              color: borderColor,
              width: _codeEditing || field.hasError ? 1.3 : 1.0,
            ),
            boxShadow: _subtleGlassShadow(isDark),
            onTap: _isCodeReadOnly ? null : _beginCodeEdit,
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '#',
                  style: AppTypography.amountList(
                    color: accent,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (_codeEditing && !_isCodeReadOnly)
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      maxWidth: 82,
                    ),
                    child: IntrinsicWidth(
                      child: AppTextFormField(
                        controller: _codeCtrl,
                        focusNode: _codeFocus,
                        keyboardType: AppKeyboardType.text,
                        textInputAction: AppKeyboardAction.next,
                        onChanged: (_) => field.didChange(_codeCtrl.text),
                        onFieldSubmitted: () => _nameFocus.requestFocus(),
                        style: AppTypography.amountList(
                          color: accent,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                        decoration: _bentoInputDecoration(
                          isDark: isDark,
                          hintText: 'ID',
                          hintStyle: AppTypography.amountList(
                            color: accent.withValues(alpha: 0.45),
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _codeCtrl,
                    builder: (context, value, _) {
                      final codeText = value.text.trim();
                      final display = codeText.startsWith('#')
                          ? codeText.substring(1)
                          : codeText;
                      return ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 90),
                        child: Text(
                          display.isEmpty ? '---' : display,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.amountList(
                            color: accent,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      );
                    },
                  ),
                if (!_isCodeReadOnly) ...[
                  const SizedBox(width: 6),
                  Icon(
                    LucideIcons.pencil,
                    size: 13.5,
                    color: accent,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPersonalDetailsCard({
    required bool isDark,
    required double textScale,
  }) {
    final accent = AppColors.accentFor(isDark);
    final secondaryText = AppColors.secondaryText(isDark);
    final hintColor = AppColors.tertiaryText(isDark);

    final nameSurfaceFill = isDark
        ? accent.withValues(alpha: 0.14)
        : const Color(0xFFE3F0E9).withValues(alpha: 0.78);
    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.10)
        : accent.withValues(alpha: 0.14);

    return GlassCard(
      borderRadius: 22,
      blur: 16,
      color: _glassFill(isDark, lightAlpha: 0.78),
      border: _glassBorder(
        isDark,
        focused: _nameFocus.hasFocus ||
            _phoneFocus.hasFocus ||
            _addressFocus.hasFocus,
      ),
      boxShadow: _subtleGlassShadow(isDark),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Borrower name',
            style: AppTypography.label(
              color: secondaryText,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _nameFocus.requestFocus(),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: nameSurfaceFill,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(
                  color: _nameFocus.hasFocus
                      ? accent.withValues(alpha: 0.55)
                      : accent.withValues(alpha: isDark ? 0.20 : 0.10),
                  width: _nameFocus.hasFocus ? 1.2 : 1.0,
                ),
              ),
              child: AppTextFormField(
                controller: _nameCtrl,
                focusNode: _nameFocus,
                keyboardType: AppKeyboardType.text,
                textInputAction: AppKeyboardAction.next,
                maxLines: 2,
                onFieldSubmitted: () => _phoneFocus.requestFocus(),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Name required' : null,
                style: AppTypography.borrowerName(
                  color: AppColors.primaryText(isDark),
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
                decoration: _bentoInputDecoration(
                  isDark: isDark,
                  hintText: 'Enter name',
                  hintStyle: AppTypography.borrowerName(
                    color: hintColor,
                    fontSize: 18,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 15),
          LayoutBuilder(
            builder: (context, constraints) {
              final stackFields =
                  constraints.maxWidth < 270 || textScale >= 1.45;

              final phoneColumn = _buildSubFieldColumn(
                isDark: isDark,
                label: 'Phone number',
                focusNode: _phoneFocus,
                child: AppTextFormField(
                  controller: _phoneCtrl,
                  focusNode: _phoneFocus,
                  keyboardType: AppKeyboardType.phone,
                  textInputAction: AppKeyboardAction.next,
                  onFieldSubmitted: () => _addressFocus.requestFocus(),
                  validator: (v) =>
                      v != null && v.isNotEmpty && v.trim().length < 10
                          ? 'Enter valid phone'
                          : null,
                  style: AppTypography.body(
                    color: AppColors.primaryText(isDark),
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                  ).copyWith(fontFeatures: AppTypography.tabularFeatures),
                  decoration: _bentoInputDecoration(
                    isDark: isDark,
                    hintText: 'Enter phone number',
                    hintStyle: AppTypography.body(
                      color: hintColor,
                      fontSize: 13.5,
                    ),
                  ),
                ),
              );

              final addressColumn = _buildSubFieldColumn(
                isDark: isDark,
                label: 'Address (optional)',
                focusNode: _addressFocus,
                child: AppTextFormField(
                  controller: _addressCtrl,
                  focusNode: _addressFocus,
                  keyboardType: AppKeyboardType.text,
                  textInputAction: AppKeyboardAction.next,
                  maxLines: 3,
                  onFieldSubmitted: () => _isEditMode
                      ? _notesFocus.requestFocus()
                      : _loanAmountFocus.requestFocus(),
                  style: AppTypography.body(
                    color: AppColors.primaryText(isDark),
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                  ),
                  decoration: _bentoInputDecoration(
                    isDark: isDark,
                    hintText: 'Enter address',
                    hintStyle: AppTypography.body(
                      color: hintColor,
                      fontSize: 13.5,
                    ),
                  ),
                ),
              );

              if (stackFields) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    phoneColumn,
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Container(height: 1, color: dividerColor),
                    ),
                    addressColumn,
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: phoneColumn),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 4,
                    ),
                    child: Container(
                      width: 1,
                      height: 44,
                      color: dividerColor,
                    ),
                  ),
                  Expanded(child: addressColumn),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSubFieldColumn({
    required bool isDark,
    required String label,
    required FocusNode focusNode,
    required Widget child,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => focusNode.requestFocus(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTypography.label(
              color: AppColors.secondaryText(isDark),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),
          child,
        ],
      ),
    );
  }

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
    final accent = AppColors.accentFor(isDark);
    final secondaryText = AppColors.secondaryText(isDark);
    final hintColor = AppColors.tertiaryText(isDark);

    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.10)
        : accent.withValues(alpha: 0.14);
    final interestFill = isDark
        ? accent.withValues(alpha: 0.14)
        : const Color(0xFFE3F0E9).withValues(alpha: 0.78);

    Widget buildPrincipalBlock() {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _loanAmountFocus.requestFocus(),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Loan amount',
                style: AppTypography.label(
                  color: secondaryText,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '₹',
                    style: AppTypography.amountHero(
                      color: accent,
                      fontSize: 25,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: AppTextFormField(
                      controller: _loanAmountCtrl,
                      focusNode: _loanAmountFocus,
                      keyboardType: AppKeyboardType.number,
                      textInputAction: AppKeyboardAction.next,
                      onFieldSubmitted: () =>
                          _interestAmountFocus.requestFocus(),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'Required';
                        if (double.tryParse(v.trim()) == null) {
                          return 'Invalid';
                        }
                        return null;
                      },
                      style: AppTypography.amountHero(
                        color: AppColors.primaryText(isDark),
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                      decoration: _bentoInputDecoration(
                        isDark: isDark,
                        hintText: 'Enter amount',
                        hintStyle: AppTypography.body(
                          color: hintColor,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    Widget buildInterestBlock() {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _interestAmountFocus.requestFocus(),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
          decoration: BoxDecoration(
            color: interestFill,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _interestAmountFocus.hasFocus
                  ? accent.withValues(alpha: 0.55)
                  : accent.withValues(alpha: isDark ? 0.20 : 0.12),
              width: _interestAmountFocus.hasFocus ? 1.2 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Interest amount',
                style: AppTypography.label(
                  color: secondaryText,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 7),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '₹',
                    style: AppTypography.amountCard(
                      color: accent,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: AppTextFormField(
                      controller: _interestAmountCtrl,
                      focusNode: _interestAmountFocus,
                      keyboardType: AppKeyboardType.number,
                      textInputAction: AppKeyboardAction.next,
                      onFieldSubmitted: () => _daysFocus.requestFocus(),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'Required';
                        if (double.tryParse(v.trim()) == null) {
                          return 'Invalid';
                        }
                        return null;
                      },
                      style: AppTypography.amountCard(
                        color: AppColors.primaryText(isDark),
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                      decoration: _bentoInputDecoration(
                        isDark: isDark,
                        hintText: 'Enter amount',
                        hintStyle: AppTypography.body(
                          color: hintColor,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return GlassCard(
      borderRadius: 22,
      blur: 16,
      color: _glassFill(isDark, lightAlpha: 0.78),
      border: _glassBorder(
        isDark,
        focused: _loanAmountFocus.hasFocus,
      ),
      boxShadow: _subtleGlassShadow(isDark),
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stackVertically =
              constraints.maxWidth < 270 || textScale >= 1.5;

          if (stackVertically) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                buildPrincipalBlock(),
                const SizedBox(height: 12),
                buildInterestBlock(),
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(flex: 11, child: buildPrincipalBlock()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Container(
                  width: 1,
                  height: 54,
                  color: dividerColor,
                ),
              ),
              Expanded(flex: 9, child: buildInterestBlock()),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDateAndDurationRow({
    required bool isDark,
    required double textScale,
  }) {
    final accent = AppColors.accentFor(isDark);
    final secondaryText = AppColors.secondaryText(isDark);
    final hintColor = AppColors.tertiaryText(isDark);
    final formattedDate = DateFormat('dd MMM yyyy').format(_loanDate);

    final dateTile = Semantics(
      button: true,
      label: 'Loan date, $formattedDate',
      child: GlassCard(
        borderRadius: 20,
        blur: 16,
        color: _glassFill(isDark, lightAlpha: 0.78),
        border: _glassBorder(isDark),
        boxShadow: _subtleGlassShadow(isDark),
        onTap: _pickDate,
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Loan date',
                style: AppTypography.label(
                  color: secondaryText,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 7),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  formattedDate,
                  maxLines: 1,
                  style: AppTypography.amountCard(
                    color: accent,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final durationTile = GlassCard(
      borderRadius: 20,
      blur: 16,
      color: _glassFill(isDark, lightAlpha: 0.78),
      border: _glassBorder(isDark, focused: _daysFocus.hasFocus),
      boxShadow: _subtleGlassShadow(isDark),
      onTap: () => _daysFocus.requestFocus(),
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Duration (days)',
              style: AppTypography.label(
                color: secondaryText,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 7),
            AppTextFormField(
              controller: _installmentDaysCtrl,
              focusNode: _daysFocus,
              keyboardType: AppKeyboardType.number,
              textInputAction: AppKeyboardAction.next,
              onFieldSubmitted: () => _notesFocus.requestFocus(),
              style: AppTypography.amountCard(
                color: AppColors.primaryText(isDark),
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
              decoration: _bentoInputDecoration(
                isDark: isDark,
                hintText: 'Enter days',
                hintStyle: AppTypography.body(
                  color: hintColor,
                  fontSize: 15,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final stackTiles = constraints.maxWidth < 220 || textScale >= 1.65;
        if (stackTiles) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              dateTile,
              const SizedBox(height: 12),
              durationTile,
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: dateTile),
            const SizedBox(width: 12),
            Expanded(child: durationTile),
          ],
        );
      },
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

  Widget _buildNotesCard(bool isDark) {
    final secondaryText = AppColors.secondaryText(isDark);
    final hintColor = AppColors.tertiaryText(isDark);

    return GlassCard(
      borderRadius: 20,
      blur: 16,
      color: _glassFill(isDark, lightAlpha: 0.78),
      border: _glassBorder(isDark, focused: _notesFocus.hasFocus),
      boxShadow: _subtleGlassShadow(isDark),
      onTap: () => _notesFocus.requestFocus(),
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Additional notes',
            style: AppTypography.label(
              color: secondaryText,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topLeft,
            child: AppTextFormField(
              controller: _notesCtrl,
              focusNode: _notesFocus,
              keyboardType: AppKeyboardType.text,
              textInputAction: AppKeyboardAction.done,
              maxLines: _notesExpanded ? 4 : 1,
              onChanged: (_) => _handleNotesFocusChange(),
              onFieldSubmitted: _dismissKeyboard,
              style: AppTypography.body(
                color: AppColors.primaryText(isDark),
                fontSize: 14.5,
                fontWeight: FontWeight.w500,
              ),
              decoration: _bentoInputDecoration(
                isDark: isDark,
                hintText: 'Internal notes',
                hintStyle: AppTypography.body(
                  color: hintColor,
                  fontSize: 14.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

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
