import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../core/config.dart';
import 'backend.dart';

/// 👂🗣️ Voice via Sarvam (Indian languages) — fully hands-free, like a real call.
///  • Ears: record the caller and auto-detect when they stop talking.
///  • Mouth: get audio from the `tts` edge function and play it.
///
/// Turn-taking uses silence detection, but hardened for real devices:
///   1. The mic throws a garbage spike the instant it opens → we DISCARD the
///      first ~600ms entirely (no detection during warm-up).
///   2. The room's noise floor is learned from the QUIETEST samples (min), so a
///      one-off spike can't poison the threshold like a max-based approach.
///   3. echoCancel + noiseSuppress + the voiceRecognition source keep the level
///      steady and stop the AI's own voice from being picked up.
///   4. A hard cap guarantees a turn can NEVER hang the way the old code did.
class VoiceService {
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _player = AudioPlayer();

  /// Live mic amplitude (0..1) while listening — drives the orb.
  final ValueNotifier<double> soundLevel = ValueNotifier(0);

  /// Last language Sarvam detected — so replies stay in the caller's language.
  String lang = 'en-IN';

  bool _ready = false;

  // ── TTS cache ──
  // Text→audio is cacheable because the SAME line recurs across calls (greeting,
  // reprompts, goodbye, and any repeated AI phrase). We synthesise once, store
  // the WAV on disk keyed by a stable hash of (version|lang|text), and replay it
  // for free forever after. Bump [_ttsVersion] to invalidate everything (e.g.
  // if the Sarvam voice changes). Note: STT is NOT cacheable — every caller's
  // audio is unique, so it would never hit.
  static const String _ttsVersion = 'v1';
  static const int _maxCacheFiles = 60;
  // Dedupes concurrent synths of the same text (e.g. the ringing prefetch and
  // the first speak() racing) so we never pay for the same audio twice.
  final Map<String, Future<String?>> _inflight = {};

  Future<bool> init() async {
    _ready = await _recorder.hasPermission();
    return _ready;
  }

  bool get ready => _ready;

  /// Stable (across restarts) key for a line. FNV-1a over version|lang|text.
  String _cacheKey(String text) {
    final data = utf8.encode('$_ttsVersion|$lang|${text.trim()}');
    var hash = 0xcbf29ce484222325;
    for (final b in data) {
      hash = (hash ^ b) * 0x100000001b3 & 0xFFFFFFFFFFFFFFFF;
    }
    return hash.toRadixString(16);
  }

  Future<Directory> _cacheDir() async {
    final base = await getTemporaryDirectory();
    final d = Directory('${base.path}/tts_cache');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  /// Local WAV path for [text] — from the cache if we've said it before, else
  /// synthesised via Sarvam and cached. Returns null if TTS produced nothing.
  Future<String?> _audioFor(String text) async {
    final key = _cacheKey(text);
    final dir = await _cacheDir();
    final f = File('${dir.path}/$key.wav');
    if (await f.exists()) {
      try {
        await f.setLastModified(DateTime.now()); // LRU touch
      } catch (_) {}
      return f.path;
    }
    final existing = _inflight[key];
    if (existing != null) return existing; // a synth for this text is in flight

    final future = () async {
      try {
        final b64 = await Backend.i.tts(text, lang);
        if (b64 == null || b64.isEmpty) return null;
        await f.writeAsBytes(base64Decode(b64));
        unawaited(_pruneCache(dir));
        return f.path;
      } finally {
        _inflight.remove(key);
      }
    }();
    _inflight[key] = future;
    return future;
  }

  /// Keep the cache bounded — delete the oldest files past [_maxCacheFiles].
  Future<void> _pruneCache(Directory dir) async {
    try {
      final files = dir.listSync().whereType<File>().toList();
      if (files.length <= _maxCacheFiles) return;
      files.sort((a, b) =>
          a.statSync().modified.compareTo(b.statSync().modified));
      for (final f in files.take(files.length - _maxCacheFiles)) {
        try {
          await f.delete();
        } catch (_) {}
      }
    } catch (_) {}
  }

  /// Synthesise [text] ahead of time (into the cache) so a later speak([text])
  /// plays instantly. Used to generate the greeting during the 'ringing' phase.
  Future<void> prefetch(String text) async {
    if (text.trim().isEmpty) return;
    try {
      await _audioFor(text);
    } catch (e) {
      debugPrint('🔊 prefetch error: $e');
    }
  }

  /// Speak [text] out loud (Sarvam Bulbul) and return once finished. Cached
  /// lines play with no network wait. Any TTS failure is swallowed — the reply
  /// is always shown as text too, so a silent hiccup never looks like a broken
  /// call.
  ///
  /// Pipelined ("streaming") TTS: a two-sentence reply is split into head + tail
  /// and BOTH are synthesised concurrently. We start playing the head the moment
  /// it's ready (sooner than the whole reply would be), and by the time it
  /// finishes the tail is already synthesised — so the tail's synth time is
  /// hidden behind the head's playback. The seam lands on the natural pause
  /// between sentences, so it sounds seamless.
  Future<void> speak(String text) async {
    if (text.trim().isEmpty) return;
    final gen = ++_speakGen;
    try {
      final parts = _splitHeadTail(text);

      // Kick off ALL parts' synthesis up front so they overlap.
      final futures = [for (final p in parts) _audioFor(p)];

      for (final fut in futures) {
        final path = await fut;
        // Stopped (user tapped the mic) or replaced by a newer line: never
        // play the rest of an old answer over the user.
        if (gen != _speakGen) return;
        if (path == null) {
          debugPrint('🔊 TTS: no audio returned for a segment');
          continue;
        }
        await _playPath(path);
        if (gen != _speakGen) return;
      }
    } catch (e) {
      debugPrint('🔊 TTS ERROR: $e');
    }
  }

  /// Bumped by every speak() and stopSpeaking(); an older speak() stops early.
  int _speakGen = 0;

  /// Completes when the current clip ends OR when it is stopped. Waiting only
  /// for onPlayerComplete hung for 30 s after a stop (stop() never fires it),
  /// which left the mic dead after the first answer.
  Completer<void>? _clipDone;

  /// Play one local audio file and return only once it has finished, so the mic
  /// doesn't start recording (and pick up the AI's own voice) mid-sentence.
  Future<void> _playPath(String path) async {
    await _player.stop();
    final done = Completer<void>();
    _clipDone = done;
    final sub = _player.onPlayerComplete.listen((_) {
      if (!done.isCompleted) done.complete();
    });
    try {
      await _player.setVolume(1.0);
      await _player.play(DeviceFileSource(path));
      await done.future.timeout(const Duration(seconds: 45));
    } catch (_) {
      // Timeout or a player error: move on, never hang the turn.
    } finally {
      await sub.cancel();
      if (identical(_clipDone, done)) _clipDone = null;
    }
  }

  /// Split a reply into [head, tail] at the FIRST real sentence boundary, so the
  /// two halves can be synthesised in parallel and played back-to-back. Returns
  /// a single element when there's no clean boundary (short replies just play as
  /// one clip). Guards against abbreviations ("Dr.", "Mr.") and tiny fragments
  /// so we never introduce an awkward mid-phrase pause.
  List<String> _splitHeadTail(String text) {
    final t = text.trim();
    const abbr = {'dr', 'mr', 'mrs', 'ms', 'no', 'vs', 'sr', 'jr', 'st'};
    for (final m in RegExp(r'[.!?]\s').allMatches(t)) {
      final cut = m.start + 1; // just after the punctuation
      final head = t.substring(0, cut).trim();
      final tail = t.substring(cut).trim();
      final lastWord =
          head.split(RegExp(r'\s+')).last.replaceAll(RegExp(r'[.!?]'), '');
      if (abbr.contains(lastWord.toLowerCase())) continue; // "Dr." isn't an end
      if (head.length >= 8 && tail.length >= 8) return [head, tail];
    }
    return [t];
  }

  Future<void> stopSpeaking() async {
    _speakGen++;
    final c = _clipDone;
    _clipDone = null;
    if (c != null && !c.isCompleted) c.complete();
    try {
      await _player.stop();
    } catch (_) {}
  }

  /// Listen for one utterance and return its transcript.
  ///
  /// Prefers the STREAMING path (direct Sarvam realtime WebSocket): server-side
  /// VAD + live partials mean the transcript is ready the instant the caller
  /// stops — no silence tail, no upload round-trip. If no Sarvam key is shipped,
  /// or the socket errors for any reason, it falls back to the REST path so the
  /// call never breaks.
  Future<String> listenOnce({
    void Function()? onStart,
    void Function(String partial)? onPartial,
  }) async {
    if (!_ready) return '';
    if (AppConfig.sarvamKey.isNotEmpty) {
      try {
        return await _listenStreaming(onStart: onStart, onPartial: onPartial);
      } catch (e) {
        debugPrint('🎙️ streaming STT failed ($e) → REST fallback');
        await stopListening();
      }
    }
    return _listenRest(onStart: onStart, onPartial: onPartial);
  }

  // ── Streaming path: direct WebSocket to Sarvam realtime STT ──
  Future<String> _listenStreaming({
    void Function()? onStart,
    void Function(String partial)? onPartial,
  }) async {
    final uri = Uri.parse(
      'wss://api.sarvam.ai/speech-to-text-realtime/ws'
      '?model=saaras:v3-realtime' // proven working on this key; v4 may be gated
      '&language_code=$lang'
      '&encoding=linear16'
      '&sample_rate=16000'
      // Turn-taking: wait a comfortable beat before deciding the caller has
      // finished (so a mid-sentence pause doesn't cut them off), and require a
      // real utterance so the "your turn" click cue / room noise can't be
      // mistaken for speech and end the turn before they've said anything.
      '&silence_duration_ms=900'
      '&min_speech_duration_ms=350'
      '&threshold=0.3', // Sarvam default; higher = fewer false triggers
    );

    final ws = await WebSocket.connect(
      uri.toString(),
      headers: {'api-subscription-key': AppConfig.sarvamKey},
    ).timeout(const Duration(seconds: 4));

    final done = Completer<String>();
    var finalText = '';
    var partialText = '';
    var startedCue = false;
    var sawSpeech = false;
    var gotAnySignal = false; // did the server ever behave like a live STT?
    StreamSubscription? micSub;
    Timer? hardCap;
    Timer? noSpeech;

    Future<void> cleanup() async {
      hardCap?.cancel();
      noSpeech?.cancel();
      await micSub?.cancel();
      try {
        await _recorder.stop();
      } catch (_) {}
      soundLevel.value = 0;
      try {
        await ws.close();
      } catch (_) {}
    }

    // Normal end — return whatever transcript we have (may be '').
    Future<void> finish(String text) async {
      if (done.isCompleted) return;
      await cleanup();
      done.complete(text.trim());
    }

    // Abnormal end (socket died / errored before producing anything) — throw so
    // the dispatcher falls back to the REST path instead of pretending the
    // caller was silent (which caused the sorry→sorry→goodbye loop).
    Future<void> fail(Object e) async {
      if (done.isCompleted) return;
      await cleanup();
      done.completeError(e);
    }

    // Absolute ceiling — a turn can never hang.
    hardCap = Timer(const Duration(seconds: 12), () {
      finish(finalText.isNotEmpty ? finalText : partialText);
    });
    // Said nothing at all → give up early so the caller isn't left hanging.
    noSpeech = Timer(const Duration(seconds: 6), () {
      if (!sawSpeech) finish('');
    });

    ws.listen(
      (msg) {
        try {
          final m = jsonDecode(msg as String) as Map<String, dynamic>;
          final event = m['event'];
          if (event != null) gotAnySignal = true;
          switch (event) {
            case 'session.begin':
              break;
            case 'vad.speech_start':
              sawSpeech = true;
              break;
            case 'transcript.partial':
              partialText = (m['text'] ?? '').toString();
              onPartial?.call(partialText);
              break;
            case 'transcript.final':
              final t = (m['text'] ?? '').toString().trim();
              if (t.isNotEmpty) {
                finalText = finalText.isEmpty ? t : '$finalText $t';
              }
              break;
            case 'vad.speech_end':
              // Caller stopped — the turn is over. Give the final a beat to
              // arrive, otherwise use what we have.
              Future.delayed(const Duration(milliseconds: 250), () {
                finish(finalText.isNotEmpty ? finalText : partialText);
              });
              break;
            case 'error':
              debugPrint('🎙️ sarvam ws error: ${m['message']} (fatal=${m['is_fatal']})');
              if (m['is_fatal'] == true) {
                // A config/auth error is not "silence" — fall back to REST.
                fail('sarvam error: ${m['message']}');
              }
              break;
          }
        } catch (_) {/* ignore non-JSON frames */}
      },
      onDone: () {
        debugPrint('🎙️ ws closed (code=${ws.closeCode} reason=${ws.closeReason} '
            'sawSpeech=$sawSpeech signal=$gotAnySignal)');
        if (sawSpeech || finalText.isNotEmpty || partialText.isNotEmpty) {
          finish(finalText.isNotEmpty ? finalText : partialText);
        } else {
          // Closed before any real transcription → treat as a streaming failure
          // so we fall back to REST rather than looping on empty.
          fail('ws closed before any transcript');
        }
      },
      onError: (e) => fail(e),
      cancelOnError: true,
    );

    // Start the mic as a raw PCM16 stream and pump chunks up the socket.
    final micStream = await _recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
        echoCancel: true,
        noiseSuppress: true,
        androidConfig: AndroidRecordConfig(audioSource: AndroidAudioSource.voiceRecognition),
      ),
    );
    onStart?.call();
    micSub = micStream.listen((chunk) {
      if (ws.readyState != WebSocket.open) return;
      if (!startedCue) startedCue = true;
      soundLevel.value = _pcmLevel(chunk);
      ws.add(jsonEncode({'event': 'audio_input', 'audio': base64Encode(chunk)}));
    });

    final sw = Stopwatch()..start();
    final result = await done.future;
    debugPrint('🎙️ stream listen: ${sw.elapsedMilliseconds}ms → "$result"');
    return result;
  }

  /// Rough 0..1 loudness of a PCM16 chunk, to keep the orb animated while the
  /// mic streams (startStream gives raw bytes, not amplitude events).
  double _pcmLevel(Uint8List bytes) {
    if (bytes.length < 2) return 0;
    final samples = bytes.buffer.asInt16List(0, bytes.length ~/ 2);
    var sum = 0.0;
    for (final s in samples) {
      sum += s * s;
    }
    final rms = sum / samples.length;
    // rms is 0..(32768^2); map to a lively 0..1 with a sqrt curve.
    return (rms > 0 ? (math.sqrt(rms) / 32768) * 6 : 0.0).clamp(0.0, 1.0);
  }

  // ── REST fallback path (records a clip, uploads to the `stt` edge fn) ──
  Future<String> _listenRest({
    void Function()? onStart,
    void Function(String partial)? onPartial, // no live partials on REST
  }) async {
    if (!_ready) return '';
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/saathi_in.wav';

    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 16000,
        numChannels: 1,
      ),
      path: path,
    );
    onStart?.call();

    // ── Voice activity detection (hardened) ──
    const stepMs = 150;
    const warmupMs = 600; // ignore the mic's opening spike entirely
    const minSpeechMs = 250; // need real speech before a pause can end the turn
    const silenceMs = 550; // end the turn after this much quiet (trimmed for latency)
    const noSpeechMs = 6000; // said nothing → give up
    const hardCapMs = 10000; // absolute ceiling — can NEVER hang

    var totalMs = 0;
    var spokenMs = 0;
    var silentMs = 0;
    var floor = 999.0; // quietest settled sample = the true room floor
    var stopReason = 'cap';

    final sw = Stopwatch()..start();
    final amps = _recorder.onAmplitudeChanged(const Duration(milliseconds: stepMs));
    await for (final amp in amps) {
      final db = amp.current; // dBFS, negative (≈ -45 quiet, 0 loud)
      soundLevel.value = ((db + 45) / 45).clamp(0.0, 1.0);
      totalMs += stepMs;

      // 1) Warm-up: the mic pipeline is settling; these readings are garbage.
      if (totalMs <= warmupMs) continue;

      // 2) Track the true floor from the quietest sample seen so far, then set
      //    the speech cutoff a margin above it (self-correcting during pauses).
      if (db < floor) floor = db;
      // Speech = clearly above the room floor. +5 dB matched the level that
      // transcribed cleanly on the very first run; clamp keeps it sane.
      final threshold = (floor + 5).clamp(-45.0, -30.0);

      final loud = db > threshold;
      if (loud) {
        spokenMs += stepMs;
        silentMs = 0;
      } else if (spokenMs >= minSpeechMs) {
        silentMs += stepMs;
      }

      if (spokenMs >= minSpeechMs && silentMs >= silenceMs) {
        stopReason = 'silence';
        break;
      }
      if (spokenMs < minSpeechMs && totalMs >= noSpeechMs) {
        stopReason = 'no-speech';
        break;
      }
      if (totalMs >= hardCapMs) break;
    }

    await _recorder.stop();
    soundLevel.value = 0;
    debugPrint('🎙️ listen: ${sw.elapsedMilliseconds}ms, spokenMs=$spokenMs, '
        'reason=$stopReason, floor=${floor == 999.0 ? "n/a" : floor.toStringAsFixed(1)}');
    if (spokenMs < minSpeechMs) return '';

    final bytes = await File(path).readAsBytes();
    final swS = Stopwatch()..start();
    // Transcribe in the language the caller CHOSE (not auto-detect). Locking one
    // language keeps names reliable — no more "Shashank" → "Vashank" from a
    // stray Hindi/Telugu detection on an English utterance.
    final res = await Backend.i.stt(base64Encode(bytes), lang);
    debugPrint('⏱ STT total: ${swS.elapsedMilliseconds}ms → "${res.transcript}" ($lang)');
    return res.transcript.trim();
  }

  // ── Tap to talk, tap to send (the main path) ──
  // The family decides when they are done: no guessing from room noise.
  String? _tapPath;
  StreamSubscription<Amplitude>? _ampSub;
  Timer? _autoStop;
  final Stopwatch _tapClock = Stopwatch();

  /// Starts recording. [onAutoStop] fires if they talk past [maxSeconds].
  Future<bool> startRecording({
    required void Function() onAutoStop,
    int maxSeconds = 20,
  }) async {
    _ready = await _recorder.hasPermission(); // asks again if it was denied
    if (!_ready) return false;
    final dir = await getTemporaryDirectory();
    _tapPath = '${dir.path}/saathi_tap.wav';
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 16000,
        numChannels: 1,
        echoCancel: true,
        noiseSuppress: true,
      ),
      path: _tapPath!,
    );
    _tapClock
      ..reset()
      ..start();
    _ampSub = _recorder
        .onAmplitudeChanged(const Duration(milliseconds: 120))
        .listen((a) => soundLevel.value = ((a.current + 45) / 45).clamp(0.0, 1.0));
    _autoStop = Timer(Duration(seconds: maxSeconds), onAutoStop);
    return true;
  }

  /// Language Sarvam detected in the last tap-to-talk turn (null if the turn
  /// was too short to trust detection, see below).
  String? detected;

  /// Stops recording and returns what they said ('' if too short or unheard).
  /// Proper sentences are auto-detected ("unknown"), so the family can just
  /// speak Telugu, Hindi, Kannada… One-word replies (< ~2 s) are transcribed
  /// in the current language: tested, "అవును" alone was detected as Kannada.
  Future<String> stopAndTranscribe() async {
    detected = null;
    _autoStop?.cancel();
    await _ampSub?.cancel();
    _ampSub = null;
    soundLevel.value = 0;
    _tapClock.stop();
    final path = await _recorder.stop() ?? _tapPath;
    if (path == null || _tapClock.elapsedMilliseconds < 500) return '';
    final bytes = await File(path).readAsBytes();
    final sw = Stopwatch()..start();
    final auto = _tapClock.elapsedMilliseconds >= 1800;
    final res = await Backend.i.stt(base64Encode(bytes), auto ? 'unknown' : lang);
    if (auto) detected = res.language;
    debugPrint('⏱ STT ${sw.elapsedMilliseconds}ms, '
        '${_tapClock.elapsedMilliseconds}ms audio → "${res.transcript}" '
        '(${auto ? 'detected ${res.language}' : lang})');
    return res.transcript.trim();
  }

  Future<void> cancelRecording() async {
    _autoStop?.cancel();
    await _ampSub?.cancel();
    _ampSub = null;
    soundLevel.value = 0;
    try {
      if (await _recorder.isRecording()) await _recorder.stop();
    } catch (_) {}
  }

  Future<void> stopListening() async {
    try {
      if (await _recorder.isRecording()) await _recorder.stop();
    } catch (_) {}
    soundLevel.value = 0;
  }

  void dispose() {
    _recorder.dispose();
    _player.dispose();
    soundLevel.dispose();
  }
}
