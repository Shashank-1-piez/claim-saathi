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
    required this.icuPerDay,
    required this.coPayPct,
    required this.waiting,
    required this.notCovered,
    this.waitYearsListed = 2,
    this.preExistingYears = 3,
    this.waitIllnesses = _defaultWaitIllnesses,
  });

  final String id;
  final String name;
  final String insurer;
  final String forWhom; // "4 members", "age 60+"
  final num sumInsured;
  final num premiumPerYear;
  final num roomRentPerDay;
  final num icuPerDay;
  final int coPayPct;
  final List<(String, String)> waiting; // (what, how long)
  final List<String> notCovered;

  /// Years before listed illnesses (cataract, hernia, joints) are paid.
  /// Same as check-claim `waitYears`.
  final int waitYearsListed;
  final int preExistingYears;
  final List<String> waitIllnesses;

  bool get hasRoomLimit => roomRentPerDay > 0;
  bool get hasIcuLimit => icuPerDay > 0;

  static const _defaultWaitIllnesses = [
    'cataract',
    'hernia',
    'joint replacement',
    'knee replacement',
    'hip replacement',
    'kidney stone',
    'renal calculus',
  ];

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
      name: 'Arogya Parivar',
      insurer: 'Arogya Shield General',
      forWhom: '4 members',
      sumInsured: 300000,
      premiumPerYear: 9800,
      roomRentPerDay: 3000,
      icuPerDay: 6000,
      coPayPct: 0,
      waiting: _waiting,
      notCovered: _notCovered,
    ),
    Plan(
      id: 'basic',
      name: 'Jan Suraksha',
      insurer: 'Kiran Health Insurance',
      forWhom: '1 person',
      sumInsured: 200000,
      premiumPerYear: 5400,
      roomRentPerDay: 2000,
      icuPerDay: 4000,
      coPayPct: 0,
      waiting: _waiting,
      notCovered: _notCovered,
    ),
    Plan(
      id: 'senior',
      name: 'Ashirwad Senior',
      insurer: 'Bharosa Care General',
      forWhom: 'age 60+',
      sumInsured: 500000,
      premiumPerYear: 18500,
      roomRentPerDay: 5000,
      icuPerDay: 10000,
      coPayPct: 20,
      waiting: [
        ('Any illness', '30 days'),
        ('Cataract, joint replacement', '1 year'),
        ('Illness you already had', '2 years'),
      ],
      notCovered: _notCovered,
      waitYearsListed: 1,
      preExistingYears: 2,
      waitIllnesses: ['cataract', 'joint replacement', 'knee replacement', 'hip replacement'],
    ),
    Plan(
      id: 'nocap',
      name: 'Prime Care Plus',
      insurer: 'Bharosa Care General',
      forWhom: '4 members',
      sumInsured: 1000000,
      premiumPerYear: 16500,
      roomRentPerDay: 0,
      icuPerDay: 0,
      coPayPct: 0,
      waiting: _waiting,
      notCovered: _notCovered,
    ),
    Plan(
      id: 'micro',
      name: 'Gramin Bachat',
      insurer: 'Navjeevan Mutual Health',
      forWhom: '1 person (starter)',
      sumInsured: 100000,
      premiumPerYear: 2900,
      roomRentPerDay: 1500,
      icuPerDay: 3000,
      coPayPct: 0,
      waiting: _waiting,
      notCovered: _notCovered,
    ),
    Plan(
      id: 'joint',
      name: 'Sampoorna Parivar',
      insurer: 'Kiran Health Insurance',
      forWhom: 'up to 6 (incl. parents)',
      sumInsured: 1000000,
      premiumPerYear: 22000,
      roomRentPerDay: 5000,
      icuPerDay: 10000,
      coPayPct: 10,
      waiting: _waiting,
      notCovered: _notCovered,
    ),
  ];

  static Plan byId(String id) => all.firstWhere((p) => p.id == id, orElse: () => all.first);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'insurer': insurer,
        'for_whom': forWhom,
        'sum_insured': sumInsured,
        'premium_per_year': premiumPerYear,
        'room_rent_per_day': roomRentPerDay,
        'icu_per_day': icuPerDay,
        'co_pay_pct': coPayPct,
        'wait_years_listed': waitYearsListed,
        'pre_existing_years': preExistingYears,
        'wait_illnesses': waitIllnesses,
        'not_covered': notCovered,
      };

  factory Plan.fromJson(Map<String, dynamic> j) {
    final waitListed = (j['wait_years_listed'] as num?)?.toInt() ?? 2;
    final preEx = (j['pre_existing_years'] as num?)?.toInt() ?? 3;
    return Plan(
      id: (j['id'] ?? 'custom').toString(),
      name: (j['name'] ?? 'Uploaded Policy').toString(),
      insurer: (j['insurer'] ?? 'Your Insurer').toString(),
      forWhom: (j['for_whom'] ?? 'Policyholder').toString(),
      sumInsured: (j['sum_insured'] as num?) ?? 300000,
      premiumPerYear: (j['premium_per_year'] as num?) ?? 0,
      roomRentPerDay: (j['room_rent_per_day'] as num?) ?? 0,
      icuPerDay: (j['icu_per_day'] as num?) ?? 0,
      coPayPct: (j['co_pay_pct'] as num?)?.toInt() ?? 0,
      waitYearsListed: waitListed,
      preExistingYears: preEx,
      waitIllnesses: [
        for (final w in (j['wait_illnesses'] as List? ?? _defaultWaitIllnesses))
          w.toString().toLowerCase(),
      ],
      waiting: [
        ('Any illness', '30 days'),
        ('Specific illnesses', '$waitListed year${waitListed == 1 ? '' : 's'}'),
        ('Pre-existing conditions', '$preEx year${preEx == 1 ? '' : 's'}'),
      ],
      notCovered: [for (final x in (j['not_covered'] as List? ?? _notCovered)) x.toString()],
    );
  }
}

class Policy {
  const Policy({required this.plan, required this.number, required this.since});

  final Plan plan;
  final String number;
  final DateTime since;

  Map<String, dynamic> toJson() => {
        'plan': plan.id,
        if (plan.id == 'custom') 'custom_plan': plan.toJson(),
        'number': number,
        'since': since.toIso8601String(),
      };

  factory Policy.fromJson(Map<String, dynamic> j) {
    final custom = j['custom_plan'];
    return Policy(
      plan: custom is Map
          ? Plan.fromJson(Map<String, dynamic>.from(custom))
          : Plan.byId((j['plan'] ?? '').toString()),
      number: (j['number'] ?? '').toString(),
      since: DateTime.tryParse((j['since'] ?? '').toString()) ?? DateTime.now(),
    );
  }

  /// yyyy-mm-dd, what check-claim expects as policy_start.
  String get sinceIso => since.toIso8601String().substring(0, 10);
}
