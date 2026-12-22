import 'package:simpan/features/receipts/data/speech_input.dart';

/// Says [words] as soon as listening starts, then finishes, like a short pause would.
class FakeSpeech implements SpeechInput {
  FakeSpeech(this.words, {this.allowed = true});
  String words;
  final bool allowed;
  int listens = 0;

  @override
  Future<bool> init() async => allowed;

  @override
  Future<void> listen({
    required void Function(String words, bool done) onWords,
    required void Function(double level) onLevel,
  }) async {
    listens++;
    onLevel(6);
    onWords(words, true);
  }

  @override
  Future<void> stop() async {}
}
