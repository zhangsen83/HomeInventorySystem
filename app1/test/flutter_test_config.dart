import 'dart:async';

import 'package:google_fonts/google_fonts.dart';

// Tests must never fetch fonts from the network; text falls back to the default test font.
// Note: google_fonts still prints a harmless "unable to load font" line per family.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  await testMain();
}
