import 'package:flutter/foundation.dart';

import '../core/config.dart';
import '../widgets/ai_orb.dart';
import 'backend.dart';
import 'voice_service.dart';

/// One voice for the whole app, so only one thing speaks at a time and the
/// centre mic, the policy speaker buttons and the bill report share the orb.
class SaathiVoice {
  SaathiVoice._();
  static final SaathiVoice i = SaathiVoice._();

  final _voice = VoiceService();
  final mode = ValueNotifier<OrbMode>(OrbMode.idle);
  ValueListenable<double> get level => _voice.soundLevel;
  bool _inited = false;

  void init() {
    if (_inited) return;
    _inited = true;
    _voice.init();
  }

  bool get busy => mode.value != OrbMode.idle;

  /// What is speaking now (e.g. 'plan:family', 'reply'), so a speaker button
  /// knows it is the one playing: tap to speak, tap again to stop.
  final speakingKey = ValueNotifier<String?>(null);

  /// Tap on a speaker button: stop if this one is playing, else speak it.
  Future<void> toggle(String key, String text) async {
    if (speakingKey.value == key) {
      await stop();
    } else {
      await speak(text, key: key);
    }
  }

  /// Speak [text] out loud in the chosen language (no-op without backend).
  Future<void> speak(String text, {String key = 'reply'}) async {
    if (!Backend.i.ready || text.trim().isEmpty) return;
    final g = ++_gen;
    speakingKey.value = key;
    mode.value = OrbMode.speaking;
    await _voice.stopSpeaking();
    if (g != _gen) return; // something newer already took over
    _voice.lang = AppLang.current.code;
    try {
      await _voice.speak(text);
    } finally {
      // Only the line still in charge may reset the orb. Before, an old line
      // finishing flipped "listening" back to idle while the user was talking,
      // so their next tap started a new recording instead of sending.
      if (g == _gen) {
        speakingKey.value = null;
        if (mode.value == OrbMode.speaking) mode.value = OrbMode.idle;
      }
    }
  }

  /// Bumped whenever voice changes owner (speak, listen, stop).
  int _gen = 0;

  bool get speaking => mode.value == OrbMode.speaking;

  /// Listen for one utterance. Returns '' if nothing was heard.
  Future<String> listen({void Function(String partial)? onPartial}) async {
    if (!Backend.i.ready) return '';
    await _voice.stopSpeaking();
    _voice.lang = AppLang.current.code;
    mode.value = OrbMode.listening;
    try {
      return await _voice.listenOnce(onPartial: onPartial);
    } finally {
      mode.value = OrbMode.idle;
    }
  }

  bool get recording => mode.value == OrbMode.listening;

  /// First tap: start recording. Returns false if the mic is not allowed.
  Future<bool> startListening({required void Function() onAutoStop}) async {
    if (!Backend.i.ready) return false;
    _gen++;
    speakingKey.value = null;
    await _voice.stopSpeaking();
    _voice.lang = AppLang.current.code;
    final ok = await _voice.startRecording(onAutoStop: onAutoStop);
    mode.value = ok ? OrbMode.listening : OrbMode.idle;
    return ok;
  }

  /// Second tap: stop and turn the recording into text.
  /// Language detected in the last turn (null = keep the current one).
  String? get detectedLanguage => _voice.detected;

  Future<String> finishListening() async {
    mode.value = OrbMode.thinking;
    try {
      return await _voice.stopAndTranscribe();
    } catch (e) {
      debugPrint('👂 finishListening failed: $e');
      return '';
    }
  }

  void thinking() {
    _gen++;
    speakingKey.value = null;
    mode.value = OrbMode.thinking;
  }

  Future<void> stop() async {
    _gen++;
    speakingKey.value = null;
    await _voice.cancelRecording();
    await _voice.stopListening();
    await _voice.stopSpeaking();
    mode.value = OrbMode.idle;
  }
}
