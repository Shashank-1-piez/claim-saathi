import 'package:flutter_test/flutter_test.dart';
import 'package:claim_saathi/core/theme.dart';
import 'package:claim_saathi/models/claim_report.dart';

void main() {
  test('rupees formats Indian grouping', () {
    expect(rupees(86400), '₹86,400');
    expect(rupees(300000), '₹3,00,000');
    expect(rupees(950), '₹950');
  });

  test('sample report parses and adds up', () {
    final r = ClaimReport.sample();
    expect(r.risks, isNotEmpty);
    expect(r.atRisk, r.claimed - r.likelyPayable);
  });
}
