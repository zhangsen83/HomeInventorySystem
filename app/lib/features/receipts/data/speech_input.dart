import 'package:speech_to_text/speech_to_text.dart';

/// Speech to text on the phone (no audio leaves the device). An interface so tests can script it.
abstract class SpeechInput {
  /// Asks for the microphone the first time; false if refused or unavailable.
  Future<bool> init();

  /// Listens until a pause or [stop]. [onWords] gets the words so far and whether they are final.
  /// [onDone] fires when the phone stops listening by itself, even with nothing heard or an error.
  Future<void> listen({
    required void Function(String words, bool done) onWords,
    required void Function(double level) onLevel,
    required void Function() onDone,
  });

  Future<void> stop();
}

class DeviceSpeechInput implements SpeechInput {
  final _stt = SpeechToText();
  String? _locale;
  void Function()? _onDone;
  bool _stopped = false;

  @override
  Future<bool> init() async {
    final ok = await _stt.initialize(
      onStatus: (s) {
        if (s == SpeechToText.doneStatus) _onDone?.call();
      },
      onError: (_) => _onDone?.call(),
    );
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
    required void Function() onDone,
  }) async {
    _onDone = onDone;
    _stopped = false;
    // Right after a session ends the iPhone is still closing it and silently refuses to start,
    // so try again for up to 2 s until it is really listening.
    for (var i = 0; i < 10 && !_stopped; i++) {
      try {
        await _start(onWords, onLevel);
      } on ListenFailedException {
        // still busy
      }
      if (_stt.isListening) return;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    onDone();
  }

  Future<void> _start(void Function(String, bool) onWords, void Function(double) onLevel) =>
      _stt.listen(
        onResult: (r) => onWords(r.recognizedWords, r.finalResult),
        onSoundLevelChange: onLevel,
        listenOptions: SpeechListenOptions(
          localeId: _locale,
          listenFor: const Duration(seconds: 60),
          // A backstop: the sheet decides when the user is done.
          pauseFor: const Duration(seconds: 5),
          partialResults: true,
          listenMode: ListenMode.dictation,
        ),
      );

  @override
  Future<void> stop() {
    _stopped = true;
    return _stt.stop();
  }
}
