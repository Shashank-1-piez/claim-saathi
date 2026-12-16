import 'package:flutter/material.dart';

import '../core/config.dart';
import '../core/theme.dart';
import '../models/claim_report.dart';
import '../services/saathi_voice.dart';

/// Pre-filled claim + pending documents checklist + spoken summary.
class ClaimSummaryScreen extends StatefulWidget {
  const ClaimSummaryScreen({super.key, required this.report});
  final ClaimReport report;
  @override
  State<ClaimSummaryScreen> createState() => _ClaimSummaryScreenState();
}

class _ClaimSummaryScreenState extends State<ClaimSummaryScreen> {


  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final left = r.pendingDocs.where((d) => !d.done).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Your claim')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Text('PRE-FILLED CLAIM FORM', style: AppTheme.label()),
            const SizedBox(height: 8),
            SCard(
              child: Column(
                children: [
                  for (final f in r.fields)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 110,
                            child: Text(f.label, style: AppTheme.body(14, color: Palette.inkDim)),
                          ),
                          Expanded(
                            child: Text(f.value,
                                style: AppTheme.body(14, w: FontWeight.w700, color: Palette.heading)),
                          ),
                        ],
                      ),
                    ),
                  const Divider(height: 20),
                  Row(
                    children: [
                      Text('Amount claimed', style: AppTheme.body(14, color: Palette.inkDim)),
                      const Spacer(),
                      Text(rupees(r.claimed), style: AppTheme.money(18)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Text('DOCUMENTS STILL NEEDED', style: AppTheme.label()),
                const Spacer(),
                Text('$left left',
                    style: AppTheme.body(13,
                        w: FontWeight.w800, color: left == 0 ? Palette.ok : Palette.high)),
              ],
            ),
            const SizedBox(height: 8),
            SCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  for (final d in r.pendingDocs)
                    CheckboxListTile(
                      value: d.done,
                      onChanged: (v) => setState(() => d.done = v ?? false),
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(
                        d.name,
                        style: AppTheme.body(15,
                            w: FontWeight.w600,
                            color: d.done ? Palette.inkFaint : Palette.heading),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: () {
                SaathiVoice.i.speak(r.spokenSummary);
              },
              icon: const Icon(Icons.volume_up_rounded),
              label: Text('${T.listen} — what to do next'),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: left == 0
                  ? () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Simulated: claim packet sent to the sample insurer.')))
                  : null,
              icon: const Icon(Icons.send_rounded),
              label: Text(left == 0 ? 'Send to insurer (simulated)' : 'Collect all documents first'),
            ),
          ],
        ),
      ),
    );
  }
}
