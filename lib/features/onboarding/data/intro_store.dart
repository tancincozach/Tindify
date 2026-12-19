import 'package:shared_preferences/shared_preferences.dart';

/// Remembers whether the first-launch introduction was completed. This is a
/// UI preference, not business data, so it lives in SharedPreferences rather
/// than the database (and is not part of backups).
abstract class IntroStore {
  Future<bool> isCompleted();
  Future<void> markCompleted();
}

class SharedPrefsIntroStore implements IntroStore {
  const SharedPrefsIntroStore();

  static const key = 'onboarding.intro_completed';

  @override
  Future<bool> isCompleted() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(key) ?? false;
  }

  @override
  Future<void> markCompleted() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, true);
  }
}

/// For tests.
class InMemoryIntroStore implements IntroStore {
  InMemoryIntroStore({this.completed = false});

  bool completed;

  @override
  Future<bool> isCompleted() async => completed;

  @override
  Future<void> markCompleted() async => completed = true;
}
