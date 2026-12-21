import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import 'localization/generated/app_localizations.dart';
import 'localization/locale_preference.dart';
import 'theme/app_theme.dart';
import 'theme/theme_preference.dart';
import 'theme/tindify_tokens.dart';

class TindifyApp extends ConsumerWidget {
  const TindifyApp({super.key, required this.router});
  final GoRouter router;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      locale: ref.watch(localeProvider),
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(themeModeProvider),
      // Switch in one step: widgets read the palette directly, so a
      // cross-fade would mix the two.
      themeAnimationDuration: Duration.zero,
      builder: (context, child) => _PaletteScope(child: child!),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
    );
  }
}

/// Points [TindifyColors] at the palette for the active theme before the
/// screens build. When the brightness flips, every element is marked dirty
/// once, so widgets that read [TindifyColors] without depending on [Theme]
/// repaint too.
class _PaletteScope extends StatefulWidget {
  const _PaletteScope({required this.child});
  final Widget child;

  @override
  State<_PaletteScope> createState() => _PaletteScopeState();
}

class _PaletteScopeState extends State<_PaletteScope> {
  Brightness? _last;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    TindifyColors.use(brightness);
    if (_last != null && _last != brightness) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        void dirty(Element e) {
          e.markNeedsBuild();
          e.visitChildren(dirty);
        }

        (context as Element).visitChildren(dirty);
      });
    }
    _last = brightness;
    return widget.child;
  }
}
