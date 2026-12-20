import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config.dart';
import '../models/claim_report.dart';
import '../models/policy.dart';

/// policy-chat's answer.
///   action : none | show_plans | show_bill | start_hospital | add_policy
///   suggest: plan id Saathi suggests (null = none yet), suggestWhy: the reason
typedef ChatReply = ({
  String say,
  List<String> plans,
  String action,
  String? suggest,
  String suggestWhy,
});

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
    for (final fn in const ['stt', 'tts', 'policy-chat', 'scan-policy']) {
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
          .invoke('tts', body: {'text': text, 'language': language})
          .timeout(const Duration(seconds: 15));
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
      final res = await _sb.functions
          .invoke('stt',
              body: {'audio': audioB64, 'language': language, 'mime': 'audio/wav'})
          .timeout(const Duration(seconds: 20));
      final d = res.data as Map;
      return (
        transcript: (d['transcript'] ?? '').toString(),
        language: (d['language'] ?? language).toString(),
      );
    } catch (e) {
      debugPrint('👂 stt ERROR: $e');
      return (transcript: '', language: language);
    }
  }

  /// 🧠 One question → Saathi's spoken answer, the plans it talked about
  /// (ids, so cards show in every language) and what the app should do next.
  /// [context] is what Saathi knows now: the family's policy, hospital mode,
  /// the bill check result. Works with an older policy-chat that returns only
  /// {say}: plans is then empty and action 'none'.
  Future<ChatReply> policyChat(List<Map<String, String>> history, String userText,
      String language, {String context = ''}) async {
    if (!ready) throw StateError('backend not configured');
    final res = await _sb.functions.invoke('policy-chat', body: {
      'history': history,
      'userText': userText,
      'language': language,
      'context': context,
    });
    final d = res.data as Map;
    return (
      say: (d['say'] ?? '').toString(),
      plans: [for (final p in (d['plans'] as List? ?? const [])) p.toString()],
      action: (d['action'] ?? 'none').toString(),
      suggest: (d['suggest'] is Map && (d['suggest'] as Map)['plan'] != null)
          ? (d['suggest'] as Map)['plan'].toString()
          : null,
      suggestWhy: d['suggest'] is Map ? ((d['suggest'] as Map)['why'] ?? '').toString() : '',
    );
  }

  /// 🌐 Screen words → the chosen language (same order back).
  Future<List<String>> translate(List<String> texts, String language) async {
    if (!ready) throw StateError('backend not configured');
    final res = await _sb.functions
        .invoke('translate', body: {'texts': texts, 'language': language})
        .timeout(const Duration(seconds: 20));
    return [for (final t in ((res.data as Map)['texts'] as List)) t.toString()];
  }

  /// 📄 Read photos of a family's own policy / e-card and extract its rules.
  Future<({Policy? policy, String spokenSummary, String? error})> scanPolicy({
    required List<Uint8List> photos,
    required String language,
  }) async {
    if (!ready) throw StateError('backend not configured');
    final res = await _sb.functions
        .invoke('scan-policy', body: {
          'language': language,
          'photos': [for (final p in photos.take(6)) base64Encode(p)],
        })
        .timeout(const Duration(seconds: 60));
    final d = Map<String, dynamic>.from(res.data as Map);
    if (d['error'] != null) {
      return (policy: null, spokenSummary: '', error: d['error'].toString());
    }
    final pJson = Map<String, dynamic>.from(d['policy'] as Map);
    final planJson = Map<String, dynamic>.from(pJson['plan'] as Map);
    final policy = Policy(
      plan: Plan.fromJson(planJson),
      number: (pJson['number'] ?? 'UPLOADED-POLICY').toString(),
      since: DateTime.tryParse((pJson['since'] ?? '').toString()) ?? DateTime.now(),
    );
    return (
      policy: policy,
      spokenSummary: (d['spoken_summary'] ?? '').toString(),
      error: null,
    );
  }

  /// 📄 All the family's photos, unlabelled → the AI sorts them (bill /
  /// discharge summary / pharmacy) and the rules check them against the plan.
  /// error: null, 'unreadable' (no hospital papers) or 'no_bill'.
  Future<({ClaimReport? report, String? error})> checkClaim({
    required List<Uint8List> photos, // JPEG bytes, any order
    required String planId, // the family's plan
    required String policyStart, // yyyy-mm-dd: decides waiting periods
    required String language,
    Plan? customPlan,
  }) async {
    if (!ready) throw StateError('backend not configured');
    final res = await _sb.functions.invoke('check-claim', body: {
      'language': language,
      'plan_id': planId,
      'policy_start': policyStart,
      if (customPlan != null)
        'policy_rules': {
          'name': customPlan.name,
          'sum_insured': customPlan.sumInsured,
          'room_per_day': customPlan.roomRentPerDay,
          'icu_per_day': customPlan.icuPerDay,
          'co_pay_pct': customPlan.coPayPct,
          'wait_years': customPlan.waitYearsListed,
          'pre_existing_years': customPlan.preExistingYears,
          'wait_illnesses': customPlan.waitIllnesses,
        },
      'photos': [for (final p in photos) base64Encode(p)],
    });
    final d = Map<String, dynamic>.from(res.data as Map);
    if (d['error'] != null) return (report: null, error: d['error'].toString());
    return (report: ClaimReport.fromJson(d), error: null);
  }
}
