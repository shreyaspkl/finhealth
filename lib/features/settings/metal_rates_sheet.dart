import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../domain/metal_rate.dart';
import '../../state/providers.dart';

Future<void> showMetalRateSheet(BuildContext context, Metal metal) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _MetalRateSheet(metal: metal),
  );
}

class _MetalRateSheet extends ConsumerStatefulWidget {
  const _MetalRateSheet({required this.metal});

  final Metal metal;

  @override
  ConsumerState<_MetalRateSheet> createState() => _MetalRateSheetState();
}

class _MetalRateSheetState extends ConsumerState<_MetalRateSheet> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    final rates = ref.read(ratesProvider).value ?? const <MetalRate>[];
    MetalRate? current;
    for (final rate in rates) {
      if (rate.metal == widget.metal) current = rate;
    }
    _controller = TextEditingController(
      text: current == null ? '' : formatAmountInput(current.perGram),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final value = parseAmount(_controller.text);
    if (value == null || !value.isFinite || value <= 0) {
      setState(() => _error = 'Enter a rate greater than zero');
      return;
    }
    await ref.read(ratesProvider.notifier).setRate(widget.metal, value);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rates = ref.watch(ratesProvider).value ?? const <MetalRate>[];
    MetalRate? current;
    for (final rate in rates) {
      if (rate.metal == widget.metal) current = rate;
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${widget.metal.label} rate', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            current == null
                ? 'No rate set yet.'
                : 'Updated ${formatFullDate(current.updatedAt)}. '
                      'Use the rate that matches your purity.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: const [IndianAmountInputFormatter()],
            decoration: InputDecoration(
              labelText: 'Rate per gram',
              prefixText: '\u20B9 ',
              errorText: _error,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const SizedBox(height: 18),
          FilledButton(onPressed: _save, child: const Text('Save rate')),
        ],
      ),
    );
  }
}
