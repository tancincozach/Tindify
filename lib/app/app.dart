import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import 'localization/generated/app_localizations.dart';
import 'theme/app_theme.dart';

class TindifyApp extends StatelessWidget {
  const TindifyApp({super.key, required this.router});
  final GoRouter router;

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: AppTheme.light(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
    );
  }
}
