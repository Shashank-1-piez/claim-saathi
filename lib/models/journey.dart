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
  });

  final String number;
  final num amount; // likely payable from the bill check
  final String planName;
  final DateTime submittedAt;

  /// Insurer will ask for pharmacy bills if they weren't sent (simulated).
  bool needsPharmacy;
  bool hadQuery = false;
  ClaimStage stage = ClaimStage.submitted;
}
