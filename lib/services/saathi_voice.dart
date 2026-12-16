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

  /// Speak [text] out loud in the chosen language (no-op without backend).
  Future<void> speak(String text) async {
    if (!Backend.i.ready || text.trim().isEmpty) return;
    await _voice.stopSpeaking();
    _voice.lang = AppLang.current.code;
    mode.value = OrbMode.speaking;
    try {
      await _voice.speak(text);
    } finally {
      mode.value = OrbMode.idle;
    }
  }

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

  void thinking() => mode.value = OrbMode.thinking;

  Future<void> stop() async {
    await _voice.stopListening();
    await _voice.stopSpeaking();
    mode.value = OrbMode.idle;
  }
}
