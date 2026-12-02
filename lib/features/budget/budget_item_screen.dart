import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/formatters.dart';
import '../../domain/budget.dart';
import '../../state/providers.dart';

/// Full-screen editor for one budget row.
///
/// This used to be a bottom sheet, but iOS Safari pans the page when an input
/// inside a bottom sheet is focused (web has no keyboard insets), which pushed
/// the whole Flutter view off-screen. A page with the form near the top keeps
/// the fields visible above the keyboard.
class BudgetItemScreen extends ConsumerStatefulWidget {
  const BudgetItemScreen({
    super.key,
    required this.monthKey,
    required this.initialKind,
    this.item,
  });

  final String monthKey;
  final BudgetKind initialKind;
  final BudgetItem? item;

  @override
  ConsumerState<BudgetItemScreen> createState() => _BudgetItemScreenState();
}

class _BudgetItemScreenState extends ConsumerState<BudgetItemScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _label = TextEditingController(
    text: widget.item?.label ?? '',
  );
  late final TextEditingController _amount = TextEditingController(
    text: widget.item == null ? '' : formatAmountInput(widget.item!.amount),
  );
  late BudgetKind _kind = widget.item?.kind ?? widget.initialKind;
  bool _saving = false;

  bool get _isEditing => widget.item != null;

  @override
  void dispose() {
    _label.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    final notifier = ref.read(budgetProvider.notifier);
    final amount = parseAmount(_amount.text) ?? 0;
    final label = _label.text.trim();
    try {
      if (_isEditing) {
        await notifier.updateItem(
          widget.item!.copyWith(kind: _kind, label: label, amount: amount),
        );
      } else {
        await notifier.addItem(
          BudgetItem(
            id: const Uuid().v4(),
            month: widget.monthKey,
            kind: _kind,
            label: label,
            amount: amount,
            createdAt: DateTime.now(),
          ),
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not save this row.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isEditing
              ? 'Edit expense'
              : _kind == BudgetKind.spent
              ? 'Add expense'
              : 'Add planned expense',
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: const Text('Save'),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<BudgetKind>(
                  segments: const [
                    ButtonSegment(
                      value: BudgetKind.spent,
                      label: Text('Spent'),
                      icon: Icon(Icons.receipt_long_outlined),
                    ),
                    ButtonSegment(
                      value: BudgetKind.planned,
                      label: Text('Planned'),
                      icon: Icon(Icons.event_outlined),
                    ),
                  ],
                  selected: {_kind},
                  showSelectedIcon: false,
                  expandedInsets: EdgeInsets.zero,
                  onSelectionChanged: (selection) {
                    setState(() => _kind = selection.first);
                  },
                ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: _label,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  scrollPadding: const EdgeInsets.only(bottom: 140),
                  decoration: const InputDecoration(
                    labelText: 'What was it for?',
                    hintText: 'e.g. groceries, rent, petrol',
                  ),
                  validator: (value) {
                    if ((value ?? '').trim().isEmpty) {
                      return 'Add a description.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: const [IndianAmountInputFormatter()],
                  scrollPadding: const EdgeInsets.only(bottom: 140),
                  decoration: const InputDecoration(labelText: 'Amount'),
                  validator: (value) {
                    final amount = parseAmount(value ?? '');
                    if (amount == null || amount <= 0) {
                      return 'Enter an amount above zero.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                Text(
                  'This month only. It never changes your holdings or net worth.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Save expense'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
