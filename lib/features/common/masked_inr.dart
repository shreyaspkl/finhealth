import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../domain/app_settings.dart';
import '../../state/providers.dart';

/// Eye toggle used in every main app bar. Persists through AppSettings.
class PrivacyButton extends ConsumerWidget {
  const PrivacyButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(amountsHiddenProvider);
    return IconButton(
      tooltip: hidden ? 'Show amounts' : 'Hide amounts',
      onPressed: () {
        final settings =
            ref.read(appSettingsProvider).value ?? const AppSettings();
        ref
            .read(appSettingsProvider.notifier)
            .save(settings.copyWith(amountsHidden: !hidden));
      },
      icon: Icon(
        hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
      ),
    );
  }
}

/// Masks a rupee amount using the shared privacy setting.
class MaskedInr extends ConsumerWidget {
  const MaskedInr(
    this.value, {
    super.key,
    this.style,
    this.compact = false,
    this.signed = false,
  });

  final num value;
  final TextStyle? style;
  final bool compact;
  final bool signed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(amountsHiddenProvider);
    final text = signed
        ? displaySignedInr(value, hidden: hidden)
        : compact
        ? displayInrCompact(value, hidden: hidden)
        : displayInr(value, hidden: hidden);
    return Text(text, style: style);
  }
}

/// Masks an already-formatted label (for gains with percentages, captions).
class MaskedLabel extends ConsumerWidget {
  const MaskedLabel(this.text, {super.key, this.style, this.textAlign});

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(amountsHiddenProvider);
    return Text(
      hidden ? hiddenAmountText : text,
      style: style,
      textAlign: textAlign,
    );
  }
}
