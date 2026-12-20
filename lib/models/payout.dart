/// "What it would pay": example hospital stays run through the SAME rules as
/// the `check-claim` function (room-rent ratio, non-medical items, waiting
/// periods, co-pay, sum-insured cap), so a family sees a plan pay in rupees
/// before they buy. Fixed rules, no AI: the numbers never come from a model.
library;

import 'policy.dart';

enum ScenarioId { dengue, heart, cataract }

class Scenario {
  const Scenario({
    required this.id,
    required this.days,
    required this.roomPerDay,
    required this.doctor,
    required this.nursing,
    required this.tests,
    required this.procedure,
    required this.medicine,
    required this.nonMedical,
    this.waitingListed = false,
  });

  final ScenarioId id;
  final int days;
  final num roomPerDay;
  final num doctor, nursing, tests, procedure, medicine, nonMedical;

  /// Illness with a specific waiting period (cataract, hernia, joints…).
  final bool waitingListed;

  num get room => roomPerDay * days;
  num get bill => room + doctor + nursing + tests + procedure + medicine + nonMedical;

  static const all = [
    // 4 days, general ward-ish room. Bill ₹80,000.
    Scenario(
      id: ScenarioId.dengue, days: 4, roomPerDay: 3000,
      doctor: 10000, nursing: 6000, tests: 16000, procedure: 0,
      medicine: 30000, nonMedical: 6000,
    ),
    // 5 days, private room ₹5,000/day, stent. Bill ₹3,30,000.
    Scenario(
      id: ScenarioId.heart, days: 5, roomPerDay: 5000,
      doctor: 30000, nursing: 15000, tests: 40000, procedure: 180000,
      medicine: 30000, nonMedical: 10000,
    ),
    // Day care, one eye. Bill ₹48,000. Has a waiting period.
    Scenario(
      id: ScenarioId.cataract, days: 1, roomPerDay: 2000,
      doctor: 6000, nursing: 2000, tests: 3000, procedure: 30000,
      medicine: 4000, nonMedical: 1000, waitingListed: true,
    ),
  ];
}

/// One reason the family pays something themselves.
enum CutKind { room, nonMedical, coPay, cap }

class Cut {
  const Cut(this.kind, this.amount);
  final CutKind kind;
  final num amount;
}

class Payout {
  const Payout({
    required this.scenario,
    required this.plan,
    required this.planPays,
    required this.cuts,
    required this.waitYears,
  });

  final Scenario scenario;
  final Plan plan;
  final num planPays;
  final List<Cut> cuts;

  /// > 0 when this illness is paid only after a waiting period.
  final int waitYears;

  num get bill => scenario.bill;
  num get youPay => bill - planPays;

  /// Same rules as supabase/functions/check-claim `check()`.
  factory Payout.of(Plan plan, Scenario s) {
    final cuts = <Cut>[];
    num cut = 0;
    if (plan.hasRoomLimit && s.roomPerDay > plan.roomRentPerDay) {
      final ratio = plan.roomRentPerDay / s.roomPerDay;
      final linked = s.room + s.doctor + s.nursing + s.tests + s.procedure;
      final amt = (linked * (1 - ratio)).round();
      cuts.add(Cut(CutKind.room, amt));
      cut += amt;
    }
    if (s.nonMedical > 0) {
      cuts.add(Cut(CutKind.nonMedical, s.nonMedical));
      cut += s.nonMedical;
    }
    num pays = (s.bill - cut).clamp(0, double.infinity);
    if (plan.coPayPct > 0 && pays > 0) {
      final cp = (pays * plan.coPayPct / 100).round();
      cuts.add(Cut(CutKind.coPay, cp));
      pays -= cp;
    }
    if (pays > plan.sumInsured) {
      cuts.add(Cut(CutKind.cap, pays - plan.sumInsured));
      pays = plan.sumInsured;
    }
    return Payout(
      scenario: s,
      plan: plan,
      planPays: pays.round(),
      cuts: cuts,
      waitYears: s.waitingListed ? plan.waitYearsListed : 0,
    );
  }
}
