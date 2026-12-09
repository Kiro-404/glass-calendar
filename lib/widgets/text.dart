import 'package:flutter/widgets.dart' as w;
import '../services/l10n.dart';

/// Drop-in replacement for Flutter's Text that translates its literal
/// through [tr]. Existing `const Text('...')` call sites keep working.
class Text extends w.StatelessWidget {
  const Text(
    this.data, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
    this.softWrap,
  });

  final String data;
  final w.TextStyle? style;
  final int? maxLines;
  final w.TextOverflow? overflow;
  final w.TextAlign? textAlign;
  final bool? softWrap;

  @override
  w.Widget build(w.BuildContext context) {
    // Depending on the locale makes const texts rebuild on a language switch.
    w.Localizations.localeOf(context);
    return w.Text(
      tr(data),
      style: style,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
      softWrap: softWrap,
    );
  }
}
