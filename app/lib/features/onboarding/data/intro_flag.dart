import 'package:shared_preferences/shared_preferences.dart';

/// Remembers on this device whether the user has seen an intro (the onboarding screens by default).
class IntroFlag {
  const IntroFlag([this._key = 'intro_seen']);

  final String _key;

  Future<bool> seen() async =>
      (await SharedPreferences.getInstance()).getBool(_key) ?? false;

  Future<void> markSeen() async =>
      (await SharedPreferences.getInstance()).setBool(_key, true);
}
