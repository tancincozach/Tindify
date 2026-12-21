import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Light, dark or follow the phone. A UI preference like the language, so it
/// lives in SharedPreferences and is not part of a backup. Absent means
/// "follow the phone".
abstract final class ThemePreference {
  static const key = 'app.theme';

  static Future<String?> read() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(key);
  }

  static Future<void> write(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    switch (mode) {
      case ThemeMode.system:
        await prefs.remove(key);
      case ThemeMode.light || ThemeMode.dark:
        await prefs.setString(key, mode.name);
    }
  }

  static ThemeMode parse(String? value) => switch (value) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
}

/// Saved theme read at start-up, so the first frame already has it.
final initialThemeCodeProvider = Provider<String?>((ref) => null);

class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() =>
      ThemePreference.parse(ref.watch(initialThemeCodeProvider));

  Future<void> set(ThemeMode mode) async {
    state = mode;
    await ThemePreference.write(mode);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);
