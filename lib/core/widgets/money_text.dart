import 'package:material_ui/material_ui.dart';

import '../money/money.dart';

/// Money text uses tabular figures so amounts align (architecture.md theme).
class MoneyText extends StatelessWidget {
  const MoneyText(this.centavos, {super.key, this.style, this.plain = false});

  final int centavos;
  final TextStyle? style;
  final bool plain;

  @override
  Widget build(BuildContext context) {
    final base = style ?? DefaultTextStyle.of(context).style;
    return Text(
      Money(centavos).format(withSymbol: !plain),
      style: base.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
    );
  }
}
