import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tindify/app/app.dart';
import 'package:tindify/app/providers.dart';
import 'package:tindify/app/router/app_router.dart';
import 'package:tindify/app/theme/theme_preference.dart';
import 'package:tindify/app/theme/tindify_tokens.dart';

import '../helpers/test_helpers.dart';

void main() {
  Future<TestHarness> pumpApp(WidgetTester tester, String? theme) async {
    final h = await TestHarness.create();
    await h.onboarded();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(h.db),
          clockProvider.overrideWithValue(h.clock),
          idGeneratorProvider.overrideWithValue(h.ids),
          initialThemeCodeProvider.overrideWithValue(theme),
        ],
        child: TindifyApp(router: createRouter(AppRouterNotifier(h.db, true))),
      ),
    );
    await tester.pumpAndSettle();
    return h;
  }

  Color scaffoldColor(WidgetTester tester) {
    final ctx = tester.element(find.text('Get your store ready'));
    return Theme.of(ctx).scaffoldBackgroundColor;
  }

  tearDown(() => TindifyColors.use(Brightness.light));

  testWidgets('saved dark theme paints the dark palette', (tester) async {
    final h = await pumpApp(tester, 'dark');
    expect(TindifyColors.palette, same(TindifyPalette.dark));
    expect(scaffoldColor(tester), TindifyPalette.dark.background);
    await h.db.close();
  });

  testWidgets('following the phone picks up its dark mode', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final h = await pumpApp(tester, null);
    expect(TindifyColors.palette, same(TindifyPalette.dark));
    await h.db.close();
  });

  testWidgets('light theme stays light on a dark phone', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final h = await pumpApp(tester, 'light');
    expect(TindifyColors.palette, same(TindifyPalette.light));
    expect(scaffoldColor(tester), TindifyPalette.light.background);
    await h.db.close();
  });
}
