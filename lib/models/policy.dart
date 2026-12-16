/// Sample health plans shown on the Policies tab, and the one the family holds.
/// Prototype: FICTIONAL plans and insurers; buying is simulated (no payment).
/// Keep in sync with supabase/functions/policy-chat (PLANS).
library;

class Plan {
  const Plan({
    required this.id,
    required this.name,
    required this.insurer,
    required this.forWhom,
    required this.sumInsured,
    required this.premiumPerYear,
    required this.roomRentPerDay,
    required this.coPayPct,
    required this.waiting,
    required this.notCovered,
  });

  final String id;
  final String name;
  final String insurer;
  final String forWhom; // "4 members", "age 60+"
  final num sumInsured;
  final num premiumPerYear;
  final num roomRentPerDay;
  final int coPayPct;
  final List<(String, String)> waiting; // (what, how long)
  final List<String> notCovered;

  static const _waiting = [
    ('Any illness', '30 days'),
    ('Cataract, hernia, kidney stones', '2 years'),
    ('Illness you already had', '3 years'),
  ];
  static const _notCovered = [
    'OPD doctor visits',
    'Cosmetic treatment',
    'Gloves, kits, admission charges',
  ];

  static const all = [
    Plan(
      id: 'family',
      name: 'Saathi Family',
      insurer: 'Sample Insurer A',
      forWhom: '4 members',
      sumInsured: 300000,
      premiumPerYear: 9800,
      roomRentPerDay: 3000,
      coPayPct: 0,
      waiting: _waiting,
      notCovered: _notCovered,
    ),
    Plan(
      id: 'basic',
      name: 'Saathi Basic',
      insurer: 'Sample Insurer A',
      forWhom: '1 person',
      sumInsured: 200000,
      premiumPerYear: 5400,
      roomRentPerDay: 2000,
      coPayPct: 0,
      waiting: _waiting,
      notCovered: _notCovered,
    ),
    Plan(
      id: 'senior',
      name: 'Saathi Senior',
      insurer: 'Sample Insurer B',
      forWhom: 'age 60+',
      sumInsured: 500000,
      premiumPerYear: 18500,
      roomRentPerDay: 5000,
      coPayPct: 20,
      waiting: [
        ('Any illness', '30 days'),
        ('Cataract, joint replacement', '1 year'),
        ('Illness you already had', '2 years'),
      ],
      notCovered: _notCovered,
    ),
  ];

  static Plan byId(String id) => all.firstWhere((p) => p.id == id, orElse: () => all.first);
}

class Policy {
  const Policy({required this.plan, required this.number, required this.since});

  final Plan plan;
  final String number;
  final DateTime since;
}
