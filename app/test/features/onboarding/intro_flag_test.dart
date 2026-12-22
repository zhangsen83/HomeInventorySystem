import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpan/features/onboarding/data/intro_flag.dart';

void main() {
  test('intro is not seen on a fresh install', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await const IntroFlag().seen(), isFalse);
  });

  test('markSeen persists so seen() is true afterwards', () async {
    SharedPreferences.setMockInitialValues({});
    const flag = IntroFlag();
    await flag.markSeen();
    expect(await flag.seen(), isTrue);
  });

  test('a stored intro_seen=true is read as seen', () async {
    SharedPreferences.setMockInitialValues({'intro_seen': true});
    expect(await const IntroFlag().seen(), isTrue);
  });
}
