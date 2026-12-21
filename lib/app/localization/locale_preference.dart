import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The owner's language choice. A UI preference, not business data, so it
/// lives in SharedPreferences (like the intro flag) and is not backed up.
/// Absent means "follow the phone".
abstract final class LocalePreference {
  static const key = 'app.locale';

  static Future<String?> read() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(key);
  }

  static Future<void> write(String? code) async {
    final prefs = await SharedPreferences.getInstance();
    if (code == null) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, code);
    }
  }
}

/// Saved language code read at start-up (`en`, `fil` or null), so the first
/// frame is already in the right language.
final initialLocaleCodeProvider = Provider<String?>((ref) => null);

class LocaleController extends Notifier<Locale?> {
  @override
  Locale? build() {
    final code = ref.watch(initialLocaleCodeProvider);
    return code == null ? null : Locale(code);
  }

  /// Null follows the phone's language.
  Future<void> set(String? code) async {
    state = code == null ? null : Locale(code);
    await LocalePreference.write(code);
  }
}

final localeProvider = NotifierProvider<LocaleController, Locale?>(
  LocaleController.new,
);
