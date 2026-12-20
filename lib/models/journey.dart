/// Where the family is in the claim journey. Saathi's home screen changes
/// with it: no policy → plans; in hospital → step guide; filed → status.
library;

/// Hospital mode: one step at a time (0-based index into [HospitalStep]).
enum HospitalStep { ecard, keepBills, discharge, showBill, submit }

/// A submitted claim. INSURER SIDE IS SIMULATED for the prototype:
/// stages advance on a timer so the demo can show the whole loop.
enum ClaimStage { submitted, received, query, approved, paid }

class SubmittedClaim {
  SubmittedClaim({
    required this.number,
    required this.amount,
    required this.planName,
    required this.submittedAt,
    required this.needsPharmacy,
    this.hadQuery = false,
    this.stage = ClaimStage.submitted,
  });

  final String number;
  final num amount; // likely payable from the bill check
  final String planName;
  final DateTime submittedAt;

  /// Insurer will ask for pharmacy bills if they weren't sent (simulated).
  bool needsPharmacy;
  bool hadQuery;
  ClaimStage stage;

  Map<String, dynamic> toJson() => {
        'number': number,
        'amount': amount,
        'planName': planName,
        'submittedAt': submittedAt.toIso8601String(),
        'needsPharmacy': needsPharmacy,
        'hadQuery': hadQuery,
        'stage': stage.name,
      };

  factory SubmittedClaim.fromJson(Map<String, dynamic> j) => SubmittedClaim(
        number: (j['number'] ?? 'CLM-SAMPLE-0001').toString(),
        amount: (j['amount'] as num?) ?? 0,
        planName: (j['planName'] ?? '').toString(),
        submittedAt: DateTime.tryParse((j['submittedAt'] ?? '').toString()) ?? DateTime.now(),
        needsPharmacy: j['needsPharmacy'] == true,
        hadQuery: j['hadQuery'] == true,
        stage: ClaimStage.values.firstWhere(
          (s) => s.name == j['stage'],
          orElse: () => ClaimStage.submitted,
        ),
      );
}
