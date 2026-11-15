import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/categories.dart';
import '../../core/formatters.dart';
import '../../domain/entry.dart';
import '../../state/providers.dart';

class EntryFormScreen extends ConsumerStatefulWidget {
  const EntryFormScreen({
    super.key,
    this.entry,
    this.initialType = EntryType.asset,
  });

  /// Null means "add"; a value means "edit".
  final Entry? entry;

  /// Type preselected for a new entry.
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

  late EntryType _type;
  late Category _category;
  bool _saving = false;

  bool get _isEditing => widget.entry != null;

  @override
  void initState() {
    super.initState();
    final entry = widget.entry;
    _type = entry?.type ?? widget.initialType;
    _category = entry?.category ?? Category.forType(_type).first;
    if (entry != null) {
      _nameController.text = entry.name;
      _valueController.text = formatAmountInput(entry.currentValue);
      final invested = entry.investedAmount;
      if (invested != null) {
        _investedController.text = formatAmountInput(invested);
      }
      _notesController.text = entry.notes ?? '';
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _valueController.dispose();
    _investedController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _onTypeChanged(EntryType type) {
    if (type == _type) return;
    setState(() {
      _type = type;
      _category = Category.forType(type).first;
      if (type == EntryType.liability) {
        _investedController.clear();
      }
    });
  }

  String? _validateName(String? value) {
    if ((value ?? '').trim().isEmpty) return 'Enter a name';
    return null;
  }

  String? _validateValue(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return 'Enter the current value';
    final amount = parseAmount(text);
    if (amount == null || !amount.isFinite) return 'Enter a valid amount';
    if (amount <= 0) return 'Amount must be greater than zero';
    return null;
  }

  String? _validateInvested(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return null;
    final amount = parseAmount(text);
    if (amount == null || !amount.isFinite || amount <= 0) {
      return 'Enter a valid amount';
    }
    return null;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);
    final now = DateTime.now();
    final existing = widget.entry;
    final investedText = _investedController.text.trim();
    final notes = _notesController.text.trim();

    final entry = Entry(
      id: existing?.id ?? const Uuid().v4(),
      name: _nameController.text.trim(),
      category: _category,
      currentValue: parseAmount(_valueController.text)!,
      investedAmount: _type == EntryType.asset && investedText.isNotEmpty
          ? parseAmount(investedText)
          : null,
      notes: notes.isEmpty ? null : notes,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    try {
      if (existing == null) {
        await ref.read(entriesProvider.notifier).add(entry);
      } else {
        await ref.read(entriesProvider.notifier).updateEntry(entry);
      }
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (error) {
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
                if (category != null) setState(() => _category = category);
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'e.g. HDFC FD',
              ),
              validator: _validateName,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _valueController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.next,
              inputFormatters: const [IndianAmountInputFormatter()],
              decoration: const InputDecoration(
                labelText: 'Current value',
                prefixText: '\u20B9 ',
              ),
              validator: _validateValue,
            ),
            if (_type == EntryType.asset) ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: _investedController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.next,
                inputFormatters: const [IndianAmountInputFormatter()],
                decoration: const InputDecoration(
                  labelText: 'Invested amount (optional)',
                  helperText: 'Add this to see gain or loss',
                  prefixText: '\u20B9 ',
                ),
                validator: _validateInvested,
              ),
            ],
            const SizedBox(height: 16),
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
            const SizedBox(height: 28),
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
}
