import 'package:simpan/features/receipts/data/speech_input.dart';

/// Says [words] once, then ends the session like a short pause on an iPhone would.
/// Later sessions hear silence until [stop]. Empty [words] is silence from the start.
class FakeSpeech implements SpeechInput {
  FakeSpeech(this.words, {this.allowed = true});
  String words;
  final bool allowed;
  int listens = 0;
  String? _said;
  void Function()? _onDone;

  @override
  Future<bool> init() async => allowed;

  @override
  Future<void> listen({
    required void Function(String words, bool done) onWords,
    required void Function(double level) onLevel,
    required void Function() onDone,
  }) async {
    listens++;
    _onDone = onDone;
    onLevel(6);
    if (words.isEmpty || words == _said) return;
    _said = words;
    onWords(words, true);
    onDone();
  }

  @override
  Future<void> stop() async {
    final done = _onDone;
    _onDone = null;
    done?.call();
  }
}
