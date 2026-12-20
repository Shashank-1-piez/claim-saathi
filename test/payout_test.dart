import 'package:flutter_test/flutter_test.dart';
import 'package:claim_saathi/models/payout.dart';
import 'package:claim_saathi/models/policy.dart';

Scenario _s(ScenarioId id) => Scenario.all.firstWhere((s) => s.id == id);

void main() {
  test('dengue on Family: only non-medical items are cut', () {
    final p = Payout.of(Plan.byId('family'), _s(ScenarioId.dengue));
    expect(p.bill, 80000);
    expect(p.planPays, 74000);
    expect(p.youPay, 6000);
  });

  test('dengue on Basic: room above ₹2,000 cuts linked charges', () {
    final p = Payout.of(Plan.byId('basic'), _s(ScenarioId.dengue));
    expect(p.cuts.first.kind, CutKind.room);
    expect(p.planPays, 59333);
  });

  test('heart stent: room ratio on Family, co-pay on Senior', () {
    expect(Payout.of(Plan.byId('family'), _s(ScenarioId.heart)).planPays, 204000);
    final senior = Payout.of(Plan.byId('senior'), _s(ScenarioId.heart));
    expect(senior.cuts.map((c) => c.kind), [CutKind.nonMedical, CutKind.coPay]);
    expect(senior.planPays, 256000);
  });

  test('cataract carries the waiting period', () {
    expect(Payout.of(Plan.byId('family'), _s(ScenarioId.cataract)).waitYears, 2);
    expect(Payout.of(Plan.byId('senior'), _s(ScenarioId.cataract)).waitYears, 1);
  });

  test('no-room-cap plan has zero room cut on heart stent', () {
    final nocap = Payout.of(Plan.byId('nocap'), _s(ScenarioId.heart));
    expect(nocap.cuts.map((c) => c.kind), [CutKind.nonMedical]);
    expect(nocap.planPays, 320000);
  });
}
