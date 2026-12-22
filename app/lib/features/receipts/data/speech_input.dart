import 'package:speech_to_text/speech_to_text.dart';

/// Speech to text on the phone (no audio leaves the device). An interface so tests can script it.
abstract class SpeechInput {
  /// Asks for the microphone the first time; false if refused or unavailable.
  Future<bool> init();

  /// Listens until a pause or [stop]. [onWords] gets the words so far and whether they are final.
  Future<void> listen({
    required void Function(String words, bool done) onWords,
    required void Function(double level) onLevel,
  });

  Future<void> stop();
}

class DeviceSpeechInput implements SpeechInput {
  final _stt = SpeechToText();
  String? _locale;

  @override
  Future<bool> init() async {
    final ok = await _stt.initialize();
    if (!ok) return false;
    // English only for now; prefer Malaysian, then any English the phone has.
    final ids = (await _stt.locales()).map((l) => l.localeId).toList();
    _locale = ids.firstWhere(
      (id) => id.replaceAll('-', '_') == 'en_MY',
      orElse: () => ids.firstWhere((id) => id.startsWith('en'), orElse: () => ''),
    );
    if (_locale!.isEmpty) _locale = null;
    return true;
  }

  @override
  Future<void> listen({
    required void Function(String words, bool done) onWords,
    required void Function(double level) onLevel,
  }) => _stt.listen(
    onResult: (r) => onWords(r.recognizedWords, r.finalResult),
    onSoundLevelChange: onLevel,
    listenOptions: SpeechListenOptions(
      localeId: _locale,
      listenFor: const Duration(seconds: 60),
      pauseFor: const Duration(seconds: 3), // stops by itself after a short silence
      partialResults: true,
      listenMode: ListenMode.dictation,
    ),
  );

  @override
  Future<void> stop() => _stt.stop();
}
