/// The result of checking a claim's documents against the policy.
/// Produced by the `check-claim` edge function (AI extraction + rules).
library;

enum RiskLevel { high, medium, ok }

class ClaimRisk {
  const ClaimRisk({
    required this.level,
    required this.title,
    required this.reason,
    this.clause = '',
    this.fix = '',
    this.amountAtRisk = 0,
  });

  final RiskLevel level;
  final String title; // short: "Room rent above limit"
  final String reason; // plain-language why
  final String clause; // policy clause it comes from
  final String fix; // what the family can do now
  final num amountAtRisk; // ₹ that may not be paid

  factory ClaimRisk.fromJson(Map<String, dynamic> j) => ClaimRisk(
        level: switch ((j['level'] ?? '').toString()) {
          'high' => RiskLevel.high,
          'medium' => RiskLevel.medium,
          _ => RiskLevel.ok,
        },
        title: (j['title'] ?? '').toString(),
        reason: (j['reason'] ?? '').toString(),
        clause: (j['clause'] ?? '').toString(),
        fix: (j['fix'] ?? '').toString(),
        amountAtRisk: (j['amount_at_risk'] as num?) ?? 0,
      );
}

class ClaimField {
  const ClaimField(this.label, this.value);
  final String label;
  final String value;
}

class PendingDoc {
  PendingDoc(this.name, {this.done = false});
  final String name;
  bool done;
}

class ClaimReport {
  ClaimReport({
    required this.fields,
    required this.claimed,
    required this.likelyPayable,
    required this.risks,
    required this.pendingDocs,
    required this.spokenSummary,
    this.found = const [],
    this.missing = const [],
    this.otherPhotos = 0,
    this.raw = const {},
  });

  final List<ClaimField> fields; // pre-filled claim form
  final num claimed;
  final num likelyPayable;
  final List<ClaimRisk> risks;
  final List<PendingDoc> pendingDocs;
  final String spokenSummary; // in the user's language

  /// Papers the AI recognised / still needed: hospital_bill,
  /// discharge_summary, pharmacy_bill. otherPhotos = not hospital papers.
  final List<String> found;
  final List<String> missing;
  final int otherPhotos;

  /// The JSON it came from, so the result can be saved on the phone.
  final Map<String, dynamic> raw;

  num get atRisk => claimed - likelyPayable;

  factory ClaimReport.fromJson(Map<String, dynamic> j) => ClaimReport(
        fields: [
          for (final f in (j['fields'] as List? ?? const []))
            ClaimField((f['label'] ?? '').toString(), (f['value'] ?? '').toString()),
        ],
        claimed: (j['claimed'] as num?) ?? 0,
        likelyPayable: (j['likely_payable'] as num?) ?? 0,
        risks: [
          for (final r in (j['risks'] as List? ?? const []))
            ClaimRisk.fromJson(Map<String, dynamic>.from(r as Map)),
        ],
        pendingDocs: [
          for (final d in (j['pending_docs'] as List? ?? const []))
            PendingDoc(d.toString()),
        ],
        spokenSummary: (j['spoken_summary'] ?? '').toString(),
        found: [for (final f in (j['found'] as List? ?? const [])) f.toString()],
        missing: [for (final f in (j['missing'] as List? ?? const [])) f.toString()],
        otherPhotos: (j['other_photos'] as num?)?.toInt() ?? 0,
        raw: j,
      );

  /// A clearly-labelled DEMO case for UI work before the backend is live.
  /// Shown only when the user taps "Try sample case". Fictional data.
  factory ClaimReport.sample() => ClaimReport.fromJson({
        'fields': [
          {'label': 'Patient', 'value': 'Lakshmi R. (sample)'},
          {'label': 'Policy no.', 'value': 'SAMPLE-HLT-0001'},
          {'label': 'Hospital', 'value': 'Sample Multispeciality Hospital, Mancherial'},
          {'label': 'Admitted', 'value': '08 Dec 2026'},
          {'label': 'Discharged', 'value': '12 Dec 2026'},
          {'label': 'Diagnosis', 'value': 'Acute gastroenteritis'},
          {'label': 'Room', 'value': 'Single private, ₹4,500/day'},
        ],
        'claimed': 86400,
        'likely_payable': 61200,
        'risks': [
          {
            'level': 'high',
            'title': 'Room rent above limit',
            'reason': 'Policy allows ₹3,000/day (1% of ₹3 lakh). Room was ₹4,500/day, so other charges are cut in the same ratio.',
            'clause': 'Sample policy §4.2 — Room rent cap',
            'fix': 'Nothing to change now; know this cut before you submit.',
            'amount_at_risk': 21600,
          },
          {
            'level': 'high',
            'title': 'Discharge summary missing',
            'reason': 'Claims are not processed without the signed discharge summary.',
            'clause': 'Sample policy §7.1 — Documents',
            'fix': 'Ask the hospital billing desk for the signed copy before leaving.',
            'amount_at_risk': 0,
          },
          {
            'level': 'medium',
            'title': 'Non-medical items billed',
            'reason': 'Gloves, kit and admission charges are usually not paid.',
            'clause': 'Sample policy Annexure — Non-payable items',
            'fix': 'Expect to pay this part yourself.',
            'amount_at_risk': 3600,
          },
          {
            'level': 'ok',
            'title': 'Waiting period passed',
            'reason': 'Policy is 2 years old; the 30-day initial waiting period is over.',
            'clause': 'Sample policy §5.1',
          },
        ],
        'pending_docs': [
          'Signed discharge summary',
          'Pharmacy bills with prescriptions',
          'Original final hospital bill',
          'Cancelled cheque / bank details (give only to insurer)',
        ],
        'found': ['hospital_bill', 'pharmacy_bill'],
        'missing': ['discharge_summary'],
        'spoken_summary':
            'You claimed 86,400 rupees. About 61,200 is likely to be paid. Two big risks: the room rent was above your limit, and the discharge summary is missing. Collect it before you leave the hospital.',
      });
}
