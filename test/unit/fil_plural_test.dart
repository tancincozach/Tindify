import 'package:flutter_test/flutter_test.dart';
import 'package:tindify/app/localization/generated/app_localizations_fil.dart';

void main() {
  // Intl's Filipino "one" category also covers 2, 3, 5..., so an "=1" case
  // in the ARB once printed "1 item" for two items.
  test('Filipino counts print the real number', () {
    final l = AppLocalizationsFil();
    expect(l.itemCount(1), '1 item');
    expect(l.itemCount(2), '2 item');
    expect(l.itemCount(5), '5 item');
    expect(l.salesCount(3), '3 benta');
    expect(l.itemsSummary(2, 'Kape'), '2 item (Kape)');
  });
}
