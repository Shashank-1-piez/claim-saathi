/// The conversation with Saathi, kept on the phone so the family can look
/// back (hospital steps, which papers, the bill result) after closing the app,
/// and so Saathi still remembers what was said.
///
/// Saved: what they said, what Saathi said, which card went with it, the bill
/// check result, and the AI's recent turns. NOT saved: the bill photos
/// themselves (only "📷 4 papers"), for privacy.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'claim_report.dart';

/// Which card was shown with Saathi's line.
/// papers = "upload your hospital papers" card (Saathi asked for them).
enum CardKind { none, bill, ecard, papers }

/// One exchange: what the family said (or showed) and Saathi's answer.
class Exchange {
  Exchange({
    this.you,
    this.photoCount = 0,
    this.photos = const [],
    this.reply,
    this.card = CardKind.none,
    this.report,
    DateTime? at,
  }) : at = at ?? DateTime.now();

  String? you;
  int photoCount;
  List<Uint8List> photos; // this session only, never saved
  String? reply;
  CardKind card;
  ClaimReport? report; // with CardKind.bill
  final DateTime at;

  Map<String, dynamic> toJson() => {
        'you': you,
        'photos': photoCount,
        'reply': reply,
        'card': card.name,
        if (report != null) 'report': report!.raw,
        'at': at.toIso8601String(),
      };

  factory Exchange.fromJson(Map<String, dynamic> j) {
    final r = j['report'];
    return Exchange(
      you: j['you'] as String?,
      photoCount: (j['photos'] as num?)?.toInt() ?? 0,
      reply: j['reply'] as String?,
      card: CardKind.values.firstWhere((k) => k.name == j['card'], orElse: () => CardKind.none),
      report: r is Map ? ClaimReport.fromJson(Map<String, dynamic>.from(r)) : null,
      at: DateTime.tryParse((j['at'] ?? '').toString()),
    );
  }
}

class ChatLog {
  ChatLog._();
  static final ChatLog i = ChatLog._();

  static const _maxExchanges = 60;
  static const _maxAiTurns = 20;

  final exchanges = <Exchange>[];

  /// Recent turns for the AI (role/content), so follow-ups keep context.
  final ai = <Map<String, String>>[];

  Future<File> _file() async =>
      File('${(await getApplicationDocumentsDirectory()).path}/saathi_chat.json');

  Future<void> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) return;
      final j = Map<String, dynamic>.from(jsonDecode(await f.readAsString()) as Map);
      exchanges
        ..clear()
        ..addAll([
          for (final e in (j['exchanges'] as List? ?? const []))
            Exchange.fromJson(Map<String, dynamic>.from(e as Map)),
        ]);
      ai
        ..clear()
        ..addAll([
          for (final t in (j['ai'] as List? ?? const []))
            {
              'role': ((t as Map)['role'] ?? '').toString(),
              'content': (t['content'] ?? '').toString(),
            },
        ]);
    } catch (e) {
      debugPrint('💾 load chat failed: $e');
    }
  }

  Future<void> save() async {
    if (exchanges.length > _maxExchanges) {
      exchanges.removeRange(0, exchanges.length - _maxExchanges);
    }
    if (ai.length > _maxAiTurns) ai.removeRange(0, ai.length - _maxAiTurns);
    try {
      final f = await _file();
      await f.writeAsString(jsonEncode({
        'exchanges': [for (final e in exchanges) e.toJson()],
        'ai': ai,
      }));
    } catch (e) {
      debugPrint('💾 save chat failed: $e');
    }
  }

  Future<void> clear() async {
    exchanges.clear();
    ai.clear();
    try {
      final f = await _file();
      if (await f.exists()) await f.delete();
    } catch (e) {
      debugPrint('💾 clear chat failed: $e');
    }
  }
}
