import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/categories.dart';
import '../../core/dates.dart';
import '../../core/formatters.dart';
import '../../core/platform_features.dart';
import '../../domain/entry.dart';
import '../../domain/fd_rd.dart';
import '../../domain/loan.dart';
import '../../domain/metal_rate.dart';
import '../../domain/tags.dart';
import '../../state/providers.dart';
import '../settings/metal_rates_sheet.dart';

enum _LoanBasis { emi, months }

class EntryFormScreen extends ConsumerStatefulWidget {
  const EntryFormScreen({
    super.key,
    this.entry,
    this.initialType = EntryType.asset,
  });

  final Entry? entry;
  final EntryType initialType;

  @override
  ConsumerState<EntryFormScreen> createState() => _EntryFormScreenState();
}

class _EntryFormScreenState extends ConsumerState<EntryFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _valueController = TextEditingController();
  final _investedController = TextEditingController();
  final _notesController = TextEditingController();
  final _rateController = TextEditingController();
  final _installmentController = TextEditingController();
  final _gramsController = TextEditingController();
  final _emiController = TextEditingController();
  final _monthsController = TextEditingController();

  late EntryType _type;
  late Category _category;
  late ValueMode _valueMode;
  DateTime? _startDate;
  DateTime? _maturityDate;
  bool _remind = false;
  OwnerTag? _owner;
  PurposeTag? _purpose;
  _LoanBasis _loanBasis = _LoanBasis.emi;
  bool _saving = false;
  bool _moreOpen = false;
  String? _dateError;
  String? _metalRateError;

  bool get _isEditing => widget.entry != null;

  @override
  void initState() {
    super.initState();
    final entry = widget.entry;
    _type = entry?.type ?? widget.initialType;
    _category = entry?.category ?? Category.forType(_type).first;
    _valueMode =
        entry?.valueMode ??
        (_category.isDeposit
            ? ValueMode.accrual
            : _category.isMetal
            ? ValueMode.weight
            : ValueMode.manual);
    _startDate = entry?.startDate;
    _maturityDate = entry?.maturityDate;
    _remind = entry?.remind ?? false;
    _owner = entry?.owner;
    _purpose = entry?.purpose;
    _loanBasis = (entry?.emi ?? 0) > 0 ? _LoanBasis.emi : _LoanBasis.months;

    if (entry != null) {
      _nameController.text = entry.name;
      _valueController.text = formatAmountInput(entry.currentValue);
      if (entry.investedAmount != null) {
        _investedController.text = formatAmountInput(entry.investedAmount!);
      }
      _notesController.text = entry.notes ?? '';
      if (entry.interestRate != null) {
        _rateController.text = _number(entry.interestRate!);
      }
      if (entry.installmentAmount != null) {
        _installmentController.text = formatAmountInput(
          entry.installmentAmount!,
        );
      }
      if (entry.quantityGrams != null) {
        _gramsController.text = _number(entry.quantityGrams!);
      }
      if (entry.emi != null) {
        _emiController.text = formatAmountInput(entry.emi!);
      }
      final months = entry.maturityDate == null
          ? null
          : monthsBetween(DateTime.now(), entry.maturityDate!);
      if (months != null && months > 0) {
        _monthsController.text = '$months';
      }
    }

    if (_loanBasis == _LoanBasis.months &&
        _monthsController.text.isEmpty &&
        _maturityDate != null) {
      final months = monthsBetween(DateTime.now(), _maturityDate!);
      if (months > 0) _monthsController.text = '$months';
    }
  }

  String _number(double value) {
    final fixed = value.toStringAsFixed(2);
    return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _valueController.dispose();
    _investedController.dispose();
    _notesController.dispose();
    _rateController.dispose();
    _installmentController.dispose();
    _gramsController.dispose();
    _emiController.dispose();
    _monthsController.dispose();
    super.dispose();
  }

  void _onTypeChanged(EntryType type) {
    if (type == _type) return;
    setState(() {
      _type = type;
      _category = Category.forType(type).first;
      _resetCategoryFields();
    });
  }

  void _onCategoryChanged(Category category) {
    if (category == _category) return;
    setState(() {
      _category = category;
      _valueMode = category.isDeposit
          ? ValueMode.accrual
          : category.isMetal
          ? ValueMode.weight
          : ValueMode.manual;
      _resetCategoryFields();
    });
  }

  void _resetCategoryFields() {
    _rateController.clear();
    _installmentController.clear();
    _gramsController.clear();
    _emiController.clear();
    _monthsController.clear();
    _startDate = null;
    _maturityDate = null;
    _remind = false;
    _valueMode = _category.isDeposit
        ? ValueMode.accrual
        : _category.isMetal
        ? ValueMode.weight
        : ValueMode.manual;
    _loanBasis = _LoanBasis.emi;
    _dateError = null;
    _metalRateError = null;
  }

  Metal? get _metal => switch (_category) {
    Category.gold => Metal.gold,
    Category.silver => Metal.silver,
    _ => null,
  };

  double? _parse(String text) => parseAmount(text);

  double? _computedValue(Map<String, double> rates) {
    switch (_valueMode) {
      case ValueMode.manual:
        return _parse(_valueController.text);
      case ValueMode.weight:
        final grams = _parse(_gramsController.text);
        final metal = _metal;
        final rate = metal == null ? null : rates[metal.id];
        if (grams == null || grams <= 0 || rate == null || rate <= 0) {
          return null;
        }
        return grams * rate;
      case ValueMode.accrual:
        final rate = _parse(_rateController.text);
        if (_category.isFixedDeposit) {
          final principal = _parse(_investedController.text);
          if (principal == null || principal <= 0 || rate == null) return null;
          if (_startDate == null) return null;
          return fdValue(
            principal: principal,
            annualRatePercent: rate,
            start: _startDate!,
            valuation: DateTime.now(),
            maturity: _maturityDate,
          );
        }
        if (_category.isRecurringDeposit) {
          final installment = _parse(_installmentController.text);
          if (installment == null ||
              installment <= 0 ||
              rate == null ||
              _startDate == null ||
              _maturityDate == null) {
            return null;
          }
          return rdValue(
            installment: installment,
            annualRatePercent: rate,
            start: _startDate!,
            maturity: _maturityDate!,
            valuation: DateTime.now(),
          );
        }
        return _parse(_valueController.text);
    }
  }

  double? _computedMaturityValue() {
    final rate = _parse(_rateController.text);
    if (rate == null) return null;
    if (_category.isFixedDeposit) {
      final principal = _parse(_investedController.text);
      if (principal == null ||
          principal <= 0 ||
          _startDate == null ||
          _maturityDate == null) {
        return null;
      }
      return fdMaturityValue(
        principal: principal,
        annualRatePercent: rate,
        start: _startDate!,
        maturity: _maturityDate!,
      );
    }
    if (_category.isRecurringDeposit) {
      final installment = _parse(_installmentController.text);
      if (installment == null ||
          installment <= 0 ||
          _startDate == null ||
          _maturityDate == null) {
        return null;
      }
      return rdMaturityValue(
        installment: installment,
        annualRatePercent: rate,
        start: _startDate!,
        maturity: _maturityDate!,
      );
    }
    return null;
  }

  LoanPayoff? _loanPayoff() {
    final principal = _parse(_valueController.text);
    final rate = _parse(_rateController.text);
    if (principal == null || principal <= 0 || rate == null || rate < 0) {
      return null;
    }
    if (_loanBasis == _LoanBasis.emi) {
      final emi = _parse(_emiController.text);
      if (emi == null || emi <= 0) return null;
      return payoffFromEmi(
        principal: principal,
        annualRatePercent: rate,
        emi: emi,
        today: DateTime.now(),
      );
    }
    final months = double.tryParse(_monthsController.text.trim());
    if (months == null || months <= 0) return null;
    return payoffFromMonths(
      principal: principal,
      annualRatePercent: rate,
      months: months,
      today: DateTime.now(),
    );
  }

  String? _validateName(String? value) {
    if ((value ?? '').trim().isEmpty) return 'Enter a name';
    return null;
  }

  String? _validateManualValue(String? value) {
    if (_valueMode != ValueMode.manual) return null;
    final text = (value ?? '').trim();
    if (text.isEmpty) return 'Enter the current value';
    final amount = parseAmount(text);
    if (amount == null || !amount.isFinite) return 'Enter a valid amount';
    if (amount <= 0) return 'Amount must be greater than zero';
    return null;
  }

  String? _validateInvested(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) {
      if (_category.isFixedDeposit && _valueMode == ValueMode.accrual) {
        return 'Enter the principal';
      }
      return null;
    }
    final amount = parseAmount(text);
    if (amount == null || !amount.isFinite || amount <= 0) {
      return 'Enter a valid amount';
    }
    return null;
  }

  String? _validateRate(String? value, {required bool required}) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return required ? 'Enter a rate' : null;
    final rate = double.tryParse(text);
    if (rate == null || !rate.isFinite || rate < 0 || rate > 100) {
      return 'Enter a rate between 0 and 100';
    }
    return null;
  }

  String? _validatePositive(String? value, String message) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return message;
    final amount = parseAmount(text);
    if (amount == null || !amount.isFinite || amount <= 0) return message;
    return null;
  }

  String? _validateMonths(String? value) {
    final months = double.tryParse((value ?? '').trim());
    if (months == null || !months.isFinite || months <= 0 || months > 720) {
      return 'Enter months between 1 and 720';
    }
    return null;
  }

  bool get _rateRequired =>
      _category.isDeposit ||
      _category.isLoan ||
      (_valueMode == ValueMode.accrual && _category.isDeposit);

  bool get _rateVisible => _category.supportsInterestRate;

  Future<void> _pickDate({required bool start}) async {
    final now = DateTime.now();
    final initial = start
        ? (_startDate ?? now)
        : (_maturityDate ?? _startDate ?? now);
    final firstDate = start ? DateTime(1950) : (_startDate ?? now);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(firstDate) ? firstDate : initial,
      firstDate: firstDate,
      lastDate: start ? now : DateTime(now.year + 40),
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _startDate = picked;
      } else {
        _maturityDate = picked;
      }
      _dateError = null;
    });
  }

  String? _dateValidation() {
    if (_startDate != null &&
        _maturityDate != null &&
        !_maturityDate!.isAfter(_startDate!)) {
      return 'Maturity must be after the start date';
    }
    if (_category.isDeposit && _valueMode == ValueMode.accrual) {
      if (_startDate == null) return 'Select a start date for auto-calculation';
      if (_maturityDate == null) {
        return 'Select a maturity date for auto-calculation';
      }
    }
    if (_remind && _maturityDate == null) {
      return 'Add a maturity date to enable a reminder';
    }
    return null;
  }

  String? _metalValidation(Map<String, double> rates) {
    final metal = _metal;
    if (metal == null || _valueMode != ValueMode.weight) return null;
    final grams = _parse(_gramsController.text);
    if (grams == null || grams <= 0) return 'Enter the weight in grams';
    if ((rates[metal.id] ?? 0) <= 0) {
      return 'Set a ${metal.label.toLowerCase()} rate before saving';
    }
    return null;
  }

  bool _valueChanged(Entry? existing) {
    final current = _valueMode == ValueMode.manual
        ? _parse(_valueController.text)
        : _computedValue(ref.read(metalRatesProvider));
    final invested = _parse(_investedController.text);
    final rate = _parse(_rateController.text);
    final installment = _parse(_installmentController.text);
    final grams = _parse(_gramsController.text);
    final payoff = _category.isLoan ? _loanPayoff() : null;
    return existing == null ||
        existing.valueMode != _valueMode ||
        existing.currentValue != current ||
        existing.investedAmount != invested ||
        existing.interestRate != rate ||
        existing.startDate != _startDate ||
        existing.maturityDate !=
            (_category.isLoan ? payoff?.payoffDate : _maturityDate) ||
        existing.installmentAmount != installment ||
        existing.quantityGrams != grams ||
        existing.emi != payoff?.emi;
  }

  Future<void> _save() async {
    final datesError = _dateValidation();
    setState(() => _dateError = datesError);
    if (!_formKey.currentState!.validate() || datesError != null) return;

    final rates = ref.read(metalRatesProvider);
    final metalError = _metalValidation(rates);
    setState(() => _metalRateError = metalError);
    if (metalError != null) return;

    final now = DateTime.now();
    final payoff = _category.isLoan ? _loanPayoff() : null;
    if (_category.isLoan && (payoff == null || payoff.warning != null)) {
      setState(() {});
      return;
    }

    final currentValue = _valueMode == ValueMode.manual
        ? _parse(_valueController.text)
        : _computedValue(rates);
    if (currentValue == null || currentValue <= 0) {
      setState(() {});
      return;
    }

    setState(() => _saving = true);
    final existing = widget.entry;
    final investedText = _investedController.text.trim();
    final notes = _notesController.text.trim();
    final rate = _parse(_rateController.text);
    final installment =
        _category.isRecurringDeposit && _valueMode == ValueMode.accrual
        ? _parse(_installmentController.text)
        : null;
    final grams = _category.isMetal && _valueMode == ValueMode.weight
        ? _parse(_gramsController.text)
        : null;
    final invested =
        _type == EntryType.asset &&
            _category != Category.recurringDeposit &&
            investedText.isNotEmpty
        ? _parse(investedText)
        : (_category.isFixedDeposit && _valueMode == ValueMode.accrual
              ? _parse(investedText)
              : null);
    final maturity = _category.isLoan
        ? payoff?.payoffDate
        : (_category.supportsMaturity ? _maturityDate : null);

    final entry = Entry(
      id: existing?.id ?? const Uuid().v4(),
      name: _nameController.text.trim(),
      category: _category,
      currentValue: currentValue,
      investedAmount: invested,
      notes: notes.isEmpty ? null : notes,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
      valueMode: _valueMode,
      valueUpdatedAt: _valueChanged(existing)
          ? now
          : existing?.valueUpdatedAt ?? now,
      startDate: _category.supportsStartDate ? _startDate : null,
      maturityDate: maturity,
      interestRate: _rateVisible ? rate : null,
      installmentAmount: installment,
      quantityGrams: grams,
      emi: payoff?.emi,
      remind: _category.supportsReminder ? _remind : false,
      owner: _owner,
      purpose: _purpose,
    );

    try {
      if (existing == null) {
        await ref.read(entriesProvider.notifier).add(entry);
      } else {
        await ref.read(entriesProvider.notifier).updateEntry(entry);
      }
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save this entry. Try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categories = Category.forType(_type);
    final rates = ref.watch(metalRatesProvider);
    final computed = _computedValue(rates);
    final maturity = _computedMaturityValue();
    final payoff = _category.isLoan ? _loanPayoff() : null;
    final metal = _metal;
    final rateNow = metal == null ? null : rates[metal.id];

    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? 'Edit entry' : 'Add entry')),
      body: Form(
        key: _formKey,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Text('Entry type', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            SegmentedButton<EntryType>(
              segments: const [
                ButtonSegment(
                  value: EntryType.asset,
                  label: Text('Asset'),
                  icon: Icon(Icons.trending_up_rounded),
                ),
                ButtonSegment(
                  value: EntryType.liability,
                  label: Text('Liability'),
                  icon: Icon(Icons.trending_down_rounded),
                ),
              ],
              selected: {_type},
              showSelectedIcon: false,
              expandedInsets: EdgeInsets.zero,
              onSelectionChanged: (selection) =>
                  _onTypeChanged(selection.first),
            ),
            const SizedBox(height: 20),
            DropdownButtonFormField<Category>(
              initialValue: _category,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [
                for (final category in categories)
                  DropdownMenuItem(
                    value: category,
                    child: Row(
                      children: [
                        Icon(category.icon, size: 20, color: category.color),
                        const SizedBox(width: 12),
                        Flexible(child: Text(category.label)),
                      ],
                    ),
                  ),
              ],
              onChanged: (category) {
                if (category != null) _onCategoryChanged(category);
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Name',
                hintText: _category.isLoan
                    ? 'e.g. HDFC home loan'
                    : 'e.g. HDFC FD',
              ),
              validator: _validateName,
            ),
            if (_category.supportsAutoValue) ...[
              const SizedBox(height: 18),
              _AutoValueToggle(
                category: _category,
                value: _valueMode,
                onChanged: (mode) => setState(() {
                  _valueMode = mode;
                  _dateError = null;
                  _metalRateError = null;
                }),
              ),
            ],
            if (_valueMode == ValueMode.manual) ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: _valueController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.next,
                inputFormatters: const [IndianAmountInputFormatter()],
                decoration: InputDecoration(
                  labelText: _category.isLoan
                      ? 'Outstanding amount'
                      : 'Current value',
                  prefixText: '\u20B9 ',
                ),
                validator: _validateManualValue,
              ),
            ],
            if (_category.isLoan) ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: _rateController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Interest rate (% per year)',
                  suffixText: '%',
                ),
                validator: (value) => _validateRate(value, required: true),
              ),
              const SizedBox(height: 18),
              _LoanBasisToggle(
                value: _loanBasis,
                onChanged: (basis) => setState(() => _loanBasis = basis),
              ),
              const SizedBox(height: 12),
              if (_loanBasis == _LoanBasis.emi)
                TextFormField(
                  controller: _emiController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: TextInputAction.done,
                  inputFormatters: const [IndianAmountInputFormatter()],
                  decoration: const InputDecoration(
                    labelText: 'EMI',
                    prefixText: '\u20B9 ',
                  ),
                  validator: (value) =>
                      _validatePositive(value, 'Enter a valid EMI'),
                  onChanged: (_) => setState(() {}),
                )
              else
                TextFormField(
                  controller: _monthsController,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(labelText: 'Months left'),
                  validator: _validateMonths,
                  onChanged: (_) => setState(() {}),
                ),
              const SizedBox(height: 12),
              _LoanSummary(payoff: payoff),
            ],
            if (_category.isDeposit || _category.isMetal) ...[
              if (_valueMode == ValueMode.weight) ...[
                const SizedBox(height: 16),
                TextFormField(
                  controller: _gramsController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Weight',
                    suffixText: 'g',
                  ),
                  validator: (value) =>
                      _validatePositive(value, 'Enter the weight in grams'),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                _RateTile(
                  metal: metal!,
                  rate: rateNow,
                  updatedAt: _rateUpdatedAt(metal),
                  onTap: () => showMetalRateSheet(context, metal),
                ),
                if (_metalRateError != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _metalRateError!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer.withValues(
                      alpha: 0.4,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Value at this rate',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      Text(
                        computed == null ? '—' : formatInr(computed),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _DateTile(
                  label: 'Start date (optional)',
                  value: _startDate,
                  onTap: () => _pickDate(start: true),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _investedController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: const [IndianAmountInputFormatter()],
                  decoration: const InputDecoration(
                    labelText: 'Invested amount (optional)',
                    prefixText: '\u20B9 ',
                  ),
                  validator: _validateInvested,
                ),
              ],
              if (_category.isFixedDeposit &&
                  _valueMode == ValueMode.accrual) ...[
                const SizedBox(height: 16),
                TextFormField(
                  controller: _investedController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: const [IndianAmountInputFormatter()],
                  decoration: const InputDecoration(
                    labelText: 'Principal',
                    prefixText: '\u20B9 ',
                  ),
                  validator: _validateInvested,
                  onChanged: (_) => setState(() {}),
                ),
              ],
              if (_category.isRecurringDeposit &&
                  _valueMode == ValueMode.accrual) ...[
                const SizedBox(height: 16),
                TextFormField(
                  controller: _installmentController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: const [IndianAmountInputFormatter()],
                  decoration: const InputDecoration(
                    labelText: 'Monthly instalment',
                    prefixText: '\u20B9 ',
                  ),
                  validator: (value) =>
                      _validatePositive(value, 'Enter the monthly instalment'),
                  onChanged: (_) => setState(() {}),
                ),
              ],
              if (_category.isFixedDeposit ||
                  _category.isRecurringDeposit ||
                  _category == Category.ppf ||
                  _category == Category.bonds) ...[
                if (_rateVisible) ...[
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _rateController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: _rateRequired
                          ? 'Interest rate (% per year)'
                          : 'Interest rate (optional)',
                      suffixText: '%',
                    ),
                    validator: (value) =>
                        _validateRate(value, required: _rateRequired),
                    onChanged: (_) => setState(() {}),
                  ),
                ],
                const SizedBox(height: 14),
                _DateTile(
                  label: 'Start date',
                  value: _startDate,
                  onTap: () => _pickDate(start: true),
                ),
                const SizedBox(height: 12),
                _DateTile(
                  label: 'Maturity date',
                  value: _maturityDate,
                  onTap: () => _pickDate(start: false),
                ),
                if (_dateError != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _dateError!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ],
                if (_valueMode == ValueMode.accrual) ...[
                  const SizedBox(height: 14),
                  _EstimateCard(
                    value: computed,
                    maturity: maturity,
                    category: _category,
                  ),
                ],
                if (_category.supportsReminder && supportsLocalNotifications)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Remind me before maturity'),
                    subtitle: const Text('30 days, 7 days and on the day'),
                    value: _remind,
                    onChanged: (value) => setState(() => _remind = value),
                  ),
              ],
            ],
            if (_category.supportsStartDate &&
                _category.type == EntryType.asset &&
                _category != Category.fixedDeposit &&
                _category != Category.recurringDeposit &&
                _category != Category.ppf &&
                _category != Category.bonds &&
                !(_category.isMetal && _valueMode == ValueMode.weight)) ...[
              const SizedBox(height: 14),
              _DateTile(
                label: 'Start date (optional)',
                value: _startDate,
                onTap: () => _pickDate(start: true),
              ),
            ],
            if (_type == EntryType.asset &&
                !_category.isLoan &&
                !(_category.isRecurringDeposit &&
                    _valueMode == ValueMode.accrual) &&
                !(_category.isFixedDeposit &&
                    _valueMode == ValueMode.accrual) &&
                !(_category.isMetal && _valueMode == ValueMode.weight)) ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: _investedController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: const [IndianAmountInputFormatter()],
                decoration: const InputDecoration(
                  labelText: 'Invested amount (optional)',
                  helperText: 'Enables gain and annualised return',
                  prefixText: '\u20B9 ',
                ),
                validator: _validateInvested,
              ),
            ],
            const SizedBox(height: 12),
            ExpansionTile(
              initiallyExpanded: _moreOpen,
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 8),
              onExpansionChanged: (value) => _moreOpen = value,
              title: const Text('More details'),
              subtitle: const Text('Owner, purpose and notes'),
              children: [
                _tagRow<OwnerTag>(
                  label: 'Owner',
                  values: OwnerTag.values,
                  selected: _owner,
                  onSelected: (value) => setState(() => _owner = value),
                ),
                const SizedBox(height: 10),
                _tagRow<PurposeTag>(
                  label: 'Purpose',
                  values: PurposeTag.values,
                  selected: _purpose,
                  onSelected: (value) => setState(() => _purpose = value),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _notesController,
                  textCapitalization: TextCapitalization.sentences,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Notes (optional)',
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save entry'),
            ),
          ],
        ),
      ),
    );
  }

  DateTime? _rateUpdatedAt(Metal metal) {
    final rates = ref.read(ratesProvider).value ?? const <MetalRate>[];
    for (final rate in rates) {
      if (rate.metal == metal) return rate.updatedAt;
    }
    return null;
  }

  Widget _tagRow<T>({
    required String label,
    required List<T> values,
    required T? selected,
    required ValueChanged<T?> onSelected,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.labelLarge),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final value in values)
              ChoiceChip(
                label: Text(_tagLabel(value)),
                selected: selected == value,
                onSelected: (isSelected) =>
                    onSelected(isSelected ? value : null),
              ),
          ],
        ),
      ],
    );
  }

  String _tagLabel(Object? value) {
    if (value is OwnerTag) return value.label;
    if (value is PurposeTag) return value.label;
    return value.toString();
  }
}

class _AutoValueToggle extends StatelessWidget {
  const _AutoValueToggle({
    required this.category,
    required this.value,
    required this.onChanged,
  });

  final Category category;
  final ValueMode value;
  final ValueChanged<ValueMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final autoLabel = category.isMetal ? 'By weight' : 'Auto-calculate';
    final autoMode = category.isMetal ? ValueMode.weight : ValueMode.accrual;
    return SegmentedButton<ValueMode>(
      segments: [
        const ButtonSegment(value: ValueMode.manual, label: Text('Manual')),
        ButtonSegment(value: autoMode, label: Text(autoLabel)),
      ],
      selected: {
        value == ValueMode.manual ? ValueMode.manual : ValueMode.accrual,
      },
      showSelectedIcon: false,
      expandedInsets: EdgeInsets.zero,
      onSelectionChanged: (selection) => onChanged(selection.first),
    );
  }
}

class _LoanBasisToggle extends StatelessWidget {
  const _LoanBasisToggle({required this.value, required this.onChanged});

  final _LoanBasis value;
  final ValueChanged<_LoanBasis> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<_LoanBasis>(
      segments: const [
        ButtonSegment(value: _LoanBasis.emi, label: Text('Enter EMI')),
        ButtonSegment(value: _LoanBasis.months, label: Text('Months left')),
      ],
      selected: {value},
      showSelectedIcon: false,
      expandedInsets: EdgeInsets.zero,
      onSelectionChanged: (selection) => onChanged(selection.first),
    );
  }
}

class _LoanSummary extends StatelessWidget {
  const _LoanSummary({required this.payoff});

  final LoanPayoff? payoff;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (payoff == null) {
      return Text(
        'Enter the outstanding amount, rate and EMI or tenure to see the payoff.',
        style: theme.textTheme.bodySmall,
      );
    }
    if (payoff!.warning != null) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          payoff!.warning!,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onErrorContainer,
          ),
        ),
      );
    }
    final months = payoff!.monthsLeft!.round();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        'Estimated payoff ${formatFullDate(payoff!.payoffDate!)} · '
        '$months months left · EMI ${formatInr(payoff!.emi)} · '
        'interest ${formatInr(payoff!.totalInterest!)}',
        style: theme.textTheme.bodySmall,
      ),
    );
  }
}

class _DateTile extends StatelessWidget {
  const _DateTile({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final DateTime? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.calendar_month_outlined, size: 20),
        ),
        child: Text(
          value == null ? 'Select date' : formatFullDate(value!),
          style: theme.textTheme.bodyLarge?.copyWith(
            color: value == null
                ? theme.colorScheme.onSurfaceVariant
                : theme.colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}

class _EstimateCard extends StatelessWidget {
  const _EstimateCard({
    required this.value,
    required this.maturity,
    required this.category,
  });

  final double? value;
  final double? maturity;
  final Category category;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (value == null) {
      return Text(
        'Complete the deposit details to see the estimated value.',
        style: theme.textTheme.bodySmall,
      );
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Estimated value today', style: theme.textTheme.bodySmall),
          const SizedBox(height: 2),
          Text(
            formatInr(value!),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (maturity != null) ...[
            const SizedBox(height: 8),
            Text(
              'Estimated maturity value ${formatInr(maturity!)}',
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 4),
          Text(
            'Banks may round differently.',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _RateTile extends StatelessWidget {
  const _RateTile({
    required this.metal,
    required this.rate,
    required this.updatedAt,
    required this.onTap,
  });

  final Metal metal;
  final double? rate;
  final DateTime? updatedAt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: '${metal.label} rate',
          suffixIcon: const Icon(Icons.edit_outlined, size: 18),
        ),
        child: Text(
          rate == null
              ? 'Set a rate per gram'
              : '${formatInr(rate!)}/g · updated '
                    '${updatedAt == null ? 'unknown' : formatFullDate(updatedAt!)}',
          style: theme.textTheme.bodyMedium,
        ),
      ),
    );
  }
}
