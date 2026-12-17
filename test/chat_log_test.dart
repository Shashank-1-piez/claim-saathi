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
}
