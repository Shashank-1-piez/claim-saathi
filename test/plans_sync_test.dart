// The sample plans live in three places: the app (lib/models/policy.dart),
// check-claim (the rules that compute ₹) and policy-chat (what Saathi says).
// Edge functions are pasted into the Supabase dashboard one file each, so they
// can't import a shared file. This test fails if any number drifts, so the
// plan card, the spoken answer and the bill check never disagree on stage.
import 'dart:io';

import 'package:claim_saathi/core/theme.dart';
import 'package:claim_saathi/models/policy.dart';
import 'package:flutter_test/flutter_test.dart';

String _rs(num v) => 'Rs ${rupees(v).substring(1)}'; // ₹3,00,000 → Rs 3,00,000

void main() {
  final checkClaim = File('supabase/functions/check-claim/index.ts').readAsStringSync();
  final policyChat = File('supabase/functions/policy-chat/index.ts').readAsStringSync();

  for (final p in Plan.all) {
    test('${p.name}: check-claim rules match the app', () {
      final block = RegExp('${p.id}: \\{([\\s\\S]*?)\\n  \\},').firstMatch(checkClaim)?.group(1);
      expect(block, isNotNull, reason: 'plan "${p.id}" missing in check-claim PLANS');
      num field(String f) => num.parse(RegExp('$f: (\\d+)').firstMatch(block!)!.group(1)!);
      expect(block, contains('name: "${p.name}"'));
      expect(field('sumInsured'), p.sumInsured);
      expect(field('roomPerDay'), p.roomRentPerDay);
      expect(field('icuPerDay'), p.icuPerDay);
      expect(field('coPayPct'), p.coPayPct);
      expect(field('waitYears'), p.waitYearsListed);
    });

    test('${p.name}: policy-chat says the same numbers', () {
      final start = policyChat.indexOf(') ${p.name} (');
      expect(start, greaterThan(0), reason: '${p.name} missing in policy-chat POLICY');
      final end = policyChat.indexOf(RegExp(r'\n\s*\n|\n\d\) '), start);
      final block = policyChat.substring(start, end);
      expect(block, contains('Sum insured ${_rs(p.sumInsured)}'));
      expect(block, contains('Premium ${_rs(p.premiumPerYear)}'));
      expect(
          block,
          contains(p.hasRoomLimit
              ? 'Room rent up to ${_rs(p.roomRentPerDay)} per day'
              : 'No room-rent limit'));
      expect(block, contains(p.coPayPct == 0 ? 'No co-payment' : '${p.coPayPct}% co-payment'));
    });
  }
}
