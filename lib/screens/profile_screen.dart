import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../models/policy.dart';

/// Everything that isn't the conversation lives here: language, the family's
/// insurance (on/off for the demo), chat history, privacy, help.
/// A full page (not a pop-up); the home screen stays clean.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.onClearChat,
    required this.onFreshStart,
    required this.onShowPlans,
    required this.onInsurance,
  });

  final Future<void> Function() onClearChat;
  final Future<void> Function() onFreshStart;
  final VoidCallback onShowPlans; // pops back and opens the Insurances view
  final Future<void> Function(bool on) onInsurance;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _confirmClear = false;
  bool _showHelp = false;

  AppState get _s => AppState.i;

  void _redraw() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _s.addListener(_redraw);
  }

  @override
  void dispose() {
    _s.removeListener(_redraw);
    super.dispose();
  }

  static String _date(DateTime d) => '${d.day}/${d.month}/${d.year}';

  @override
  Widget build(BuildContext context) {
    final p = _s.policy;
    return Scaffold(
      appBar: AppBar(title: Text(T.profile)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: [
            _hero(p),
            _section(T.language),
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final l in AppLang.options)
                        ChoiceChip(
                          selected: l.code == AppLang.current.code,
                          showCheckmark: false,
                          selectedColor: Palette.primary,
                          labelStyle: AppTheme.body(14,
                              w: FontWeight.w700,
                              color: l.code == AppLang.current.code
                                  ? Palette.onPrimary
                                  : Palette.heading),
                          label: Text(l.label),
                          onSelected: (_) => _s.setLang(l),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(Icons.auto_awesome_rounded, size: 18, color: Palette.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(T.autoLangNote,
                            style: AppTheme.body(13, color: Palette.inkDim)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            _section(T.insurance),
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: p != null,
                    activeThumbColor: Palette.onPrimary,
                    activeTrackColor: Palette.ok,
                    title: Text(T.insuranceActive,
                        style: AppTheme.body(16, w: FontWeight.w800, color: Palette.heading)),
                    subtitle: Text(
                      p == null
                          ? T.noCoverYet
                          : '${p.plan.name} · ${T.cover} ${rupees(p.plan.sumInsured)} · '
                              '${T.since(_date(p.since))}',
                      style: AppTheme.body(13, color: Palette.inkDim),
                    ),
                    onChanged: widget.onInsurance,
                  ),
                  if (p != null) ...[
                    const Divider(color: Palette.hairline),
                    _row(Icons.badge_outlined, T.policyNo, p.number),
                    _row(Icons.bed_outlined, T.roomDay, rupees(p.plan.roomRentPerDay)),
                    _row(Icons.apartment_rounded, p.plan.insurer, p.plan.forWhom),
                  ],
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onShowPlans();
                      },
                      icon: const Icon(Icons.shield_outlined),
                      label: Text(p == null ? T.seePlans : T.otherPlan),
                    ),
                  ),
                ],
              ),
            ),
            _section(T.chatPrivacy),
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.lock_outline_rounded, size: 20, color: Palette.ok),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(T.photosNeverSaved,
                            style: AppTheme.body(14, color: Palette.ink)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (_confirmClear)
                    Row(
                      children: [
                        Expanded(
                          child: Text(T.clearConfirm,
                              style: AppTheme.body(14, w: FontWeight.w700, color: Palette.heading)),
                        ),
                        TextButton(
                          onPressed: () async {
                            await widget.onClearChat();
                            if (mounted) setState(() => _confirmClear = false);
                          },
                          child: Text(T.clearYes, style: const TextStyle(color: Palette.high)),
                        ),
                        TextButton(
                          onPressed: () => setState(() => _confirmClear = false),
                          child: Text(T.cancel),
                        ),
                      ],
                    )
                  else
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => setState(() => _confirmClear = true),
                        icon: const Icon(Icons.delete_outline_rounded),
                        label: Text(T.clearHistory),
                      ),
                    ),
                ],
              ),
            ),
            _section(T.help),
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                    onTap: () => setState(() => _showHelp = !_showHelp),
                    child: Row(
                      children: [
                        const Icon(Icons.support_agent_rounded, color: Palette.primary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(T.talkPerson,
                              style: AppTheme.body(15, w: FontWeight.w700, color: Palette.heading)),
                        ),
                        Icon(_showHelp ? Icons.expand_less_rounded : Icons.expand_more_rounded),
                      ],
                    ),
                  ),
                  if (_showHelp)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(T.personBody, style: AppTheme.body(14, color: Palette.inkDim)),
                    ),
                ],
              ),
            ),
            // Presenter: start the next demo run from a clean screen.
            _section('DEMO'),
            _card(
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () async {
                    await widget.onFreshStart();
                    if (context.mounted) Navigator.of(context).pop();
                  },
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: const Text('Fresh start (clear chat, bill, claim)'),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Center(
              child: Text(T.prototypeNote, style: AppTheme.body(12, color: Palette.inkDim)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hero(Policy? p) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(gradient: Palette.hero, borderRadius: BorderRadius.circular(24)),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(color: Palette.gold, shape: BoxShape.circle),
              child: const Icon(Icons.family_restroom_rounded, color: Palette.deep, size: 30),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(T.yourFamily, style: AppTheme.h(20).copyWith(color: Colors.white)),
                  const SizedBox(height: 2),
                  Text(
                    p == null ? T.noCoverYet : '${p.plan.name} · ${rupees(p.plan.sumInsured)}',
                    style: AppTheme.body(14, w: FontWeight.w600, color: Palette.onDeepDim),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(6, 22, 6, 8),
        child: Text(t.toUpperCase(), style: AppTheme.label(color: Palette.inkDim)),
      );

  // A Material (not a painted box) so the switch's tap ripple shows.
  Widget _card({required Widget child}) => Material(
        color: Palette.surface,
        elevation: 0,
        shadowColor: Palette.shadow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Palette.hairline),
        ),
        child: Padding(padding: const EdgeInsets.fromLTRB(16, 12, 12, 12), child: child),
      );

  Widget _row(IconData icon, String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Icon(icon, size: 18, color: Palette.inkDim),
            const SizedBox(width: 10),
            Expanded(child: Text(k, style: AppTheme.body(14, color: Palette.inkDim))),
            Text(v, style: AppTheme.body(14, w: FontWeight.w800, color: Palette.heading)),
          ],
        ),
      );
}
