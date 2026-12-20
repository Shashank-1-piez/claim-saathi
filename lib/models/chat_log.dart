/// The conversation with Saathi, kept on the phone in sessions (like ChatGPT /
/// Gemini) so the family can look back at earlier visits or hospital advice
/// after closing the app, while starting fresh sessions cleanly.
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

/// One saved conversation thread with Saathi.
class ChatSession {
  ChatSession({
    String? id,
    this.title = '',
    DateTime? updatedAt,
    List<Exchange>? exchanges,
    List<Map<String, String>>? ai,
  })  : id = id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        updatedAt = updatedAt ?? DateTime.now(),
        exchanges = exchanges ?? <Exchange>[],
        ai = ai ?? <Map<String, String>>[];

  final String id;
  String title;
  DateTime updatedAt;
  final List<Exchange> exchanges;
  final List<Map<String, String>> ai;

  /// Latest bill report inside this session, if any.
  ClaimReport? get latestReport {
    for (final e in exchanges.reversed) {
      if (e.report != null) return e.report;
    }
    return null;
  }

  String deriveTitle() {
    for (final e in exchanges) {
      final y = (e.you ?? '').trim();
      if (y.isNotEmpty) {
        return y.length <= 44 ? y : '${y.substring(0, 44).trimRight()}…';
      }
    }
    for (final e in exchanges) {
      final r = (e.reply ?? '').trim();
      if (r.isNotEmpty) {
        return r.length <= 44 ? r : '${r.substring(0, 44).trimRight()}…';
      }
    }
    return 'Claim Saathi';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title.isNotEmpty ? title : deriveTitle(),
        'updatedAt': updatedAt.toIso8601String(),
        'exchanges': [for (final e in exchanges) e.toJson()],
        'ai': [for (final t in ai) Map<String, String>.from(t)],
      };

  factory ChatSession.fromJson(Map<String, dynamic> j) => ChatSession(
        id: (j['id'] ?? '').toString().isNotEmpty ? j['id'].toString() : null,
        title: (j['title'] ?? '').toString(),
        updatedAt: DateTime.tryParse((j['updatedAt'] ?? '').toString()),
        exchanges: [
          for (final e in (j['exchanges'] as List? ?? const []))
            Exchange.fromJson(Map<String, dynamic>.from(e as Map)),
        ],
        ai: [
          for (final t in (j['ai'] as List? ?? const []))
            {
              'role': ((t as Map)['role'] ?? '').toString(),
              'content': (t['content'] ?? '').toString(),
            },
        ],
      );
}

class ChatLog {
  ChatLog._();
  static final ChatLog i = ChatLog._();

  static const _maxExchanges = 60;
  static const _maxAiTurns = 20;
  static const _maxSessions = 20;

  ChatSession _current = ChatSession();
  final past = <ChatSession>[];

  List<Exchange> get exchanges => _current.exchanges;

  /// Recent turns for the AI (role/content), so follow-ups keep context.
  List<Map<String, String>> get ai => _current.ai;

  String get currentSessionId => _current.id;

  Future<void> _io = Future.value();

  @visibleForTesting
  Future<Directory> Function()? dirProvider;

  Future<File> _file() async {
    final dir = await (dirProvider ?? getApplicationDocumentsDirectory)();
    return File('${dir.path}/saathi_chat.json');
  }

  Future<void> load() async {
    await _io;
    try {
      final f = await _file();
      if (!await f.exists()) return;
      final j = Map<String, dynamic>.from(jsonDecode(await f.readAsString()) as Map);
      past.clear();
      if (j.containsKey('current')) {
        final cur = j['current'];
        _current = cur is Map
            ? ChatSession.fromJson(Map<String, dynamic>.from(cur))
            : ChatSession();
        for (final s in (j['past'] as List? ?? const [])) {
          if (s is Map) past.add(ChatSession.fromJson(Map<String, dynamic>.from(s)));
        }
      } else {
        // Migrate older single-thread format seamlessly.
        _current = ChatSession.fromJson(j);
      }
    } catch (e) {
      debugPrint('💾 load chat failed: $e');
    }
  }

  Future<void> save() {
    if (exchanges.length > _maxExchanges) {
      exchanges.removeRange(0, exchanges.length - _maxExchanges);
    }
    if (ai.length > _maxAiTurns) ai.removeRange(0, ai.length - _maxAiTurns);
    _current.updatedAt = DateTime.now();
    if (_current.title.isEmpty && exchanges.isNotEmpty) {
      _current.title = _current.deriveTitle();
    }
    final payload = jsonEncode({
      'current': _current.toJson(),
      'past': [for (final s in past) s.toJson()],
    });
    return _enqueue(() async {
      try {
        final f = await _file();
        final tmp = File('${f.path}.tmp');
        await tmp.writeAsString(payload, flush: true);
        await tmp.rename(f.path);
      } catch (e) {
        debugPrint('💾 save chat failed: $e');
      }
    });
  }

  /// Archives the active conversation into [past] and starts a clean session.
  Future<void> newSession() {
    if (_current.exchanges.isNotEmpty) {
      _archive(_current);
    }
    _current = ChatSession();
    return save();
  }

  /// Switches to a past session from [past], archiving the current one first.
  Future<void> openSession(String id) {
    final idx = past.indexWhere((s) => s.id == id);
    if (idx < 0) return Future.value();
    final target = past.removeAt(idx);
    if (_current.exchanges.isNotEmpty && _current.id != target.id) {
      _archive(_current);
    }
    _current = target;
    return save();
  }

  /// Deletes a single archived session from [past].
  Future<void> deleteSession(String id) {
    past.removeWhere((s) => s.id == id);
    return save();
  }

  void _archive(ChatSession s) {
    if (s.title.isEmpty) s.title = s.deriveTitle();
    past.removeWhere((x) => x.id == s.id);
    past.insert(0, s);
    if (past.length > _maxSessions) {
      past.removeRange(_maxSessions, past.length);
    }
  }

  Future<void> clear() {
    _current = ChatSession();
    past.clear();
    return _enqueue(() async {
      try {
        final f = await _file();
        final tmp = File('${f.path}.tmp');
        if (await tmp.exists()) await tmp.delete();
        if (await f.exists()) await f.delete();
      } catch (e) {
        debugPrint('💾 clear chat failed: $e');
      }
    });
  }

  Future<void> _enqueue(Future<void> Function() op) {
    final next = _io.then((_) => op());
    _io = next.catchError((_) {});
    return next;
  }
}
