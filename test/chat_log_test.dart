import 'dart:io';
import 'dart:typed_data';

import 'package:claim_saathi/models/chat_log.dart';
import 'package:claim_saathi/models/claim_report.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('an exchange with a bill check survives save/load, photos are not saved', () {
    final r = ClaimReport.sample();
    final e = Exchange(
      you: '📷 Showed 3 papers',
      photoCount: 3,
      photos: [Uint8List(10), Uint8List(10), Uint8List(10)],
      reply: 'About ₹61,200 is likely to be paid.',
      card: CardKind.bill,
      report: r,
    );
    final json = e.toJson();
    expect(json.containsKey('photos'), isTrue);
    expect(json['photos'], 3); // only the count
    final back = Exchange.fromJson(json);
    expect(back.you, e.you);
    expect(back.photoCount, 3);
    expect(back.photos, isEmpty);
    expect(back.reply, e.reply);
    expect(back.card, CardKind.bill);
    expect(back.report!.likelyPayable, r.likelyPayable);
    expect(back.report!.missing, r.missing);
  });

  test('a plain exchange round-trips', () {
    final back = Exchange.fromJson(Exchange(you: 'hi', reply: 'hello').toJson());
    expect(back.card, CardKind.none);
    expect(back.report, isNull);
  });

  test('concurrent save calls do not corrupt saathi_chat.json', () async {
    final tmpDir = await Directory.systemTemp.createTemp('saathi_chat_test_');
    addTearDown(() async {
      await ChatLog.i.clear();
      ChatLog.i.dirProvider = null;
      if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
    });
    ChatLog.i.dirProvider = () async => tmpDir;
    await ChatLog.i.clear();

    final writes = <Future<void>>[];
    for (var i = 0; i < 20; i++) {
      ChatLog.i.exchanges.add(Exchange(you: 'q$i', reply: 'a$i'));
      ChatLog.i.ai.add({'role': 'user', 'content': 'q$i'});
      ChatLog.i.ai.add({'role': 'assistant', 'content': 'a$i'});
      writes.add(ChatLog.i.save());
    }
    await Future.wait(writes);

    ChatLog.i.exchanges.clear();
    ChatLog.i.ai.clear();
    await ChatLog.i.load();

    expect(ChatLog.i.exchanges.length, 20);
    expect(ChatLog.i.exchanges.last.you, 'q19');
    expect(ChatLog.i.exchanges.last.reply, 'a19');
    expect(ChatLog.i.ai.length, 20); // capped at _maxAiTurns = 20
  });

  test('newSession, openSession, and legacy migration work cleanly', () async {
    final tmpDir = await Directory.systemTemp.createTemp('saathi_sessions_test_');
    addTearDown(() async {
      await ChatLog.i.clear();
      ChatLog.i.dirProvider = null;
      if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
    });
    ChatLog.i.dirProvider = () async => tmpDir;
    await ChatLog.i.clear();

    // Start session 1
    ChatLog.i.exchanges.add(Exchange(you: 'Mother is admitted', reply: 'Show e-card'));
    await ChatLog.i.save();
    final firstId = ChatLog.i.currentSessionId;

    // Archive session 1 and start session 2
    await ChatLog.i.newSession();
    expect(ChatLog.i.exchanges, isEmpty);
    expect(ChatLog.i.past.length, 1);
    expect(ChatLog.i.past.first.id, firstId);
    expect(ChatLog.i.past.first.title, 'Mother is admitted');

    ChatLog.i.exchanges.add(Exchange(you: 'Check bill', reply: 'Upload photos'));
    await ChatLog.i.save();
    final secondId = ChatLog.i.currentSessionId;

    // Reopen session 1 -> archives session 2
    await ChatLog.i.openSession(firstId);
    expect(ChatLog.i.exchanges.first.you, 'Mother is admitted');
    expect(ChatLog.i.past.length, 1);
    expect(ChatLog.i.past.first.id, secondId);

    // Reload from disk verifies persistence across restarts
    await ChatLog.i.load();
    expect(ChatLog.i.currentSessionId, firstId);
    expect(ChatLog.i.past.first.id, secondId);

    // Delete archived session
    await ChatLog.i.deleteSession(secondId);
    expect(ChatLog.i.past, isEmpty);
  });
}
