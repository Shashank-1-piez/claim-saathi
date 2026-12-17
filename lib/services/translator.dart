import 'dart:async';

import '../core/app_state.dart';
import 'backend.dart';

/// Screen words for languages without built-in text (Tamil, Kannada, …).
/// A missing line shows in English at once, is queued, and a moment later one
/// batch goes to the `translate` function (Sarvam LLM). Results are cached for
/// the session and the app redraws in the chosen language.
class Translator {
  Translator._();
  static final Translator i = Translator._();

  final _cache = <String, Map<String, String>>{}; // lang → english → translated
  final _pending = <String, Set<String>>{};
  final _failed = <String>{}; // "lang|text" not to retry this session
  Timer? _timer;

  String get(String lang, String en) {
    final hit = _cache[lang]?[en];
    if (hit != null) return hit;
    if (Backend.i.ready && !_failed.contains('$lang|$en')) {
      (_pending[lang] ??= <String>{}).add(en);
      _timer ??= Timer(const Duration(milliseconds: 250), _flush);
    }
    return en;
  }

  Future<void> _flush() async {
    _timer = null;
    final batches = Map.of(_pending);
    _pending.clear();
    var changed = false;
    for (final e in batches.entries) {
      final lang = e.key;
      final texts = e.value.where((t) => _cache[lang]?[t] == null).toList();
      if (texts.isEmpty) continue;
      try {
        final out = await Backend.i.translate(texts, lang);
        final m = _cache[lang] ??= <String, String>{};
        for (var k = 0; k < texts.length; k++) {
          m[texts[k]] = (k < out.length && out[k].trim().isNotEmpty) ? out[k] : texts[k];
        }
        changed = true;
      } catch (_) {
        for (final t in texts) {
          _failed.add('$lang|$t');
        }
      }
    }
    if (changed) AppState.i.refresh();
  }
}
