import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/dates.dart';
import '../../core/formatters.dart';
import '../../domain/owed.dart';
import '../../state/providers.dart';

class OwedFormScreen extends ConsumerStatefulWidget {
  const OwedFormScreen({super.key, this.item, this.initialDirection});

  final Owed? item;
  final OwedDirection? initialDirection;

  @override
  ConsumerState<OwedFormScreen> createState() => _OwedFormScreenState();
}

class _OwedFormScreenState extends ConsumerState<OwedFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late OwedDirection _direction =
      widget.item?.direction ??
      widget.initialDirection ??
      OwedDirection.receivable;

  late final TextEditingController _party = TextEditingController(
    text: widget.item?.party ?? '',
  );
  late final TextEditingController _note = TextEditingController(
    text: widget.item?.note ?? '',
  );
  late final TextEditingController _amount = TextEditingController(
    text: widget.item == null ? '' : formatAmountInput(widget.item!.amount),
  );
  late final TextEditingController _paid = TextEditingController(
    text: widget.item == null || widget.item!.paidAmount == 0
        ? ''
        : formatAmountInput(widget.item!.paidAmount),
  );

  DateTime? _dueDate;
  bool _saving = false;

  bool get _isEditing => widget.item != null;

  @override
  void initState() {
    super.initState();
    _dueDate = widget.item?.dueDate;
  }

  @override
  void dispose() {
    _party.dispose();
    _note.dispose();
    _amount.dispose();
    _paid.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final initial = _dueDate ?? now.add(const Duration(days: 30));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 10),
      lastDate: DateTime(now.year + 20),
      helpText: 'Due date (optional)',
    );
    if (picked == null) return;
    setState(() => _dueDate = dateOnly(picked));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    final amount = parseAmount(_amount.text) ?? 0;
    final paid = parseAmount(_paid.text) ?? 0;
    final settled = paid >= amount - 0.005;
    final note = _note.text.trim().isEmpty ? null : _note.text.trim();
    final now = DateTime.now();

    final item = Owed(
      id: widget.item?.id ?? const Uuid().v4(),
      direction: _direction,
      party: _party.text.trim(),
      note: note,
      amount: amount,
      paidAmount: paid,
      status: settled ? OwedStatus.settled : OwedStatus.open,
      createdAt: widget.item?.createdAt ?? now,
      dueDate: _dueDate,
      settledAt: settled ? (widget.item?.settledAt ?? now) : null,
    );

    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (_isEditing) {
        await ref.read(owedProvider.notifier).updateItem(item);
      } else {
        await ref.read(owedProvider.notifier).add(item);
      }
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not save this record.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final receivable = _direction == OwedDirection.receivable;

    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? 'Edit record' : 'New record')),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<OwedDirection>(
                  segments: const [
                    ButtonSegment(
                      value: OwedDirection.receivable,
                      label: Text('Owed to me'),
                      icon: Icon(Icons.south_west_rounded),
                    ),
                    ButtonSegment(
                      value: OwedDirection.payable,
                      label: Text('I owe'),
                      icon: Icon(Icons.north_east_rounded),
                    ),
                  ],
                  selected: {_direction},
                  showSelectedIcon: false,
                  expandedInsets: EdgeInsets.zero,
                  onSelectionChanged: (selection) {
                    setState(() => _direction = selection.first);
                  },
                ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: _party,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: receivable
                        ? 'Who will pay you'
                        : 'Who you need to pay',
                    hintText: 'Person or company',
                  ),
                  validator: (value) {
                    if ((value ?? '').trim().isEmpty) {
                      return 'Add a name.';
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
                  decoration: const InputDecoration(labelText: 'Amount'),
                  validator: (value) {
                    final parsed = parseAmount(value ?? '');
                    if (parsed == null || parsed <= 0) {
                      return 'Enter an amount above zero.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _paid,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: const [IndianAmountInputFormatter()],
                  decoration: const InputDecoration(
                    labelText: 'Already paid (optional)',
                    helperText:
                        'Balance = amount − paid. Leave blank for none.',
                  ),
                  validator: (value) {
                    final paid = parseAmount(value ?? '');
                    if (paid == null) return null;
                    if (paid < 0) return 'Cannot be negative.';
                    final amount = parseAmount(_amount.text);
                    if (amount != null && paid > amount + 0.005) {
                      return 'Paid cannot exceed the amount.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _note,
                  textCapitalization: TextCapitalization.sentences,
                  maxLines: 3,
                  minLines: 1,
                  decoration: const InputDecoration(
                    labelText: 'Description (optional)',
                    hintText: 'e.g. dinner, rent share, bike loan',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 14),
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _pickDueDate,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Due date (optional)',
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _dueDate == null
                                ? 'Select date'
                                : formatFullDate(_dueDate!),
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: _dueDate == null
                                  ? theme.colorScheme.onSurfaceVariant
                                  : null,
                            ),
                          ),
                        ),
                        if (_dueDate != null)
                          IconButton(
                            onPressed: () => setState(() => _dueDate = null),
                            tooltip: 'Clear due date',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.close_rounded, size: 18),
                          )
                        else
                          Icon(
                            Icons.event_outlined,
                            size: 20,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Owed money is tracked here only. It is not added to your '
                  'net worth, allocation or snapshots.',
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
                      : const Text('Save record'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
