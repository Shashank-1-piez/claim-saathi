import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config.dart';
import '../models/claim_report.dart';

/// The app's one door to Supabase edge functions.
///   stt          → Sarvam Saarika (speech to text)
///   tts          → Sarvam Bulbul (text to speech)
///   policy-chat  → answers questions about the policy, in the user's language
///   check-claim  → reads document photos + checks them against policy rules
/// No AI keys live in the app; they are Supabase secrets.
class Backend {
  Backend._();
  static final Backend i = Backend._();

  bool get ready => AppConfig.backendConfigured;
  SupabaseClient get _sb => Supabase.instance.client;

  /// Boot the edge functions so the first real turn skips the cold start.
  void warmup() {
    if (!ready) return;
    for (final fn in const ['stt', 'tts', 'policy-chat']) {
      _sb.functions.invoke(fn, body: const {'warmup': true}).then(
            (_) => debugPrint('🔥 warm: $fn'),
            onError: (e) => debugPrint('🔥 warm $fn failed: $e'),
          );
    }
  }

  /// 🗣️ Text → speech. Returns base64 WAV.
  Future<String?> tts(String text, String language) async {
    if (!ready) return null;
    try {
      final res = await _sb.functions
          .invoke('tts', body: {'text': text, 'language': language});
      return (res.data as Map)['audio'] as String?;
    } catch (e) {
      debugPrint('🔊 tts ERROR: $e');
      return null;
    }
  }

  /// 👂 Speech → text.
  Future<({String transcript, String language})> stt(
      String audioB64, String language) async {
    if (!ready) return (transcript: '', language: language);
    try {
      final res = await _sb.functions.invoke('stt',
          body: {'audio': audioB64, 'language': language, 'mime': 'audio/wav'});
      final d = res.data as Map;
      return (
        transcript: (d['transcript'] ?? '').toString(),
        language: (d['language'] ?? language).toString(),
      );
    } catch (_) {
      return (transcript: '', language: language);
    }
  }

  /// 🧠 One question about the policy → a short spoken answer.
  Future<String> policyChat(
      List<Map<String, String>> history, String userText, String language) async {
    if (!ready) throw StateError('backend not configured');
    final res = await _sb.functions.invoke('policy-chat', body: {
      'history': history,
      'userText': userText,
      'language': language,
    });
    return ((res.data as Map)['say'] ?? '').toString();
  }

  /// 📄 Document photos → claim report (extraction + rule check + explanation).
  Future<ClaimReport> checkClaim({
    required Map<String, Uint8List> images, // slot id → JPEG bytes
    required String planId, // which sample policy to check against
    required String language,
  }) async {
    if (!ready) throw StateError('backend not configured');
    final res = await _sb.functions.invoke('check-claim', body: {
      'language': language,
      'plan_id': planId,
      'documents': {
        for (final e in images.entries) e.key: base64Encode(e.value),
      },
    });
    return ClaimReport.fromJson(Map<String, dynamic>.from(res.data as Map));
  }
}
