import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../models/policy.dart';
import '../services/backend.dart';
import '../services/saathi_voice.dart';
import '../widgets/lang_switch.dart';

/// Tab 1: sample health policies as big simple cards. The speaker on each card
/// has Saathi explain that plan in the family's language (AI, by voice).
class PoliciesScreen extends StatelessWidget {
  const PoliciesScreen({super.key, required this.onAskSaathi});
  final VoidCallback onAskSaathi;

  @override
  Widget build(BuildContext context) {
    final owned = AppState.i.policy?.plan;
    final plans = [
      ?owned,
      ...Plan.all.where((p) => p.id != owned?.id),
    ];
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(T.policiesTitle, style: AppTheme.h(26)),
                    const SizedBox(height: 4),
                    Text(T.policiesSub, style: AppTheme.body(13, color: Palette.inkDim)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const LangSwitch(),
            ],
          ),
          const SizedBox(height: 18),
          for (final p in plans) ...[
            _PlanCard(plan: p, owned: p.id == owned?.id),
            const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }
}

class _PlanCard extends StatefulWidget {
  const _PlanCard({required this.plan, required this.owned});
  final Plan plan;
  final bool owned;
  @override
  State<_PlanCard> createState() => _PlanCardState();
}

class _PlanCardState extends State<_PlanCard> {
  bool _open = false;
  bool _explaining = false;

  /// AI explains the plan (Sarvam LLM grounded in the plan text), then speaks.
  /// Without a backend, falls back to a fixed sentence.
  Future<void> _explain() async {
    final p = widget.plan;
    final fallback = T.planExplain(
        p.name, rupees(p.sumInsured), rupees(p.premiumPerYear), rupees(p.roomRentPerDay));
    setState(() => _explaining = true);
    String text = fallback;
    if (Backend.i.ready) {
      SaathiVoice.i.thinking();
      try {
        final say = await Backend.i.policyChat(const [], T.explainAsk(p.name), AppLang.current.code);
        if (say.trim().isNotEmpty) text = say;
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() => _explaining = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 8)));
    await SaathiVoice.i.speak(text);
  }

  Future<void> _buy() async {
    final p = widget.plan;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(p.name, style: AppTheme.h(24)),
              const SizedBox(height: 6),
              Text('${rupees(p.premiumPerYear)} ${T.perYearLabel.toLowerCase()} · ${T.cover} ${rupees(p.sumInsured)}',
                  style: AppTheme.body(15, color: Palette.ink)),
              const SizedBox(height: 10),
              Text(T.buyBody, style: AppTheme.body(14, color: Palette.inkDim)),
              const SizedBox(height: 20),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(T.confirm)),
            ],
          ),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    AppState.i.buy(p);
    SaathiVoice.i.speak(T.bought);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.plan;
    return Container(
      decoration: BoxDecoration(
        color: Palette.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: widget.owned ? Palette.primary : Palette.hairline,
            width: widget.owned ? 2 : 1),
        boxShadow: [BoxShadow(color: Palette.shadow, blurRadius: 16, offset: const Offset(0, 6))],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.owned) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                            color: Palette.okBg, borderRadius: BorderRadius.circular(6)),
                        child: Text(T.yourPolicy,
                            style: AppTheme.body(11, w: FontWeight.w800, color: Palette.ok)),
                      ),
                      const SizedBox(height: 6),
                    ],
                    Text(p.name, style: AppTheme.h(20)),
                    const SizedBox(height: 2),
                    Text('${p.insurer} · ${p.forWhom}',
                        style: AppTheme.body(12, color: Palette.inkDim)),
                  ],
                ),
              ),
              IconButton.filledTonal(
                tooltip: T.listen,
                onPressed: _explaining ? null : _explain,
                style: IconButton.styleFrom(
                  backgroundColor: Palette.primarySoft,
                  foregroundColor: Palette.primary,
                  minimumSize: const Size(48, 48),
                ),
                icon: _explaining
                    ? const SizedBox(
                        width: 20, height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: Palette.primary))
                    : const Icon(Icons.volume_up_rounded),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _stat(T.cover, rupees(p.sumInsured)),
              _stat(T.perYearLabel, rupees(p.premiumPerYear)),
              p.coPayPct > 0
                  ? _stat(T.coPay, '${p.coPayPct}%')
                  : _stat(T.roomRent, '${rupees(p.roomRentPerDay)}${T.perDay}'),
            ],
          ),
          if (_open) ...[
            const SizedBox(height: 14),
            const Divider(color: Palette.hairline, height: 1),
            const SizedBox(height: 12),
            Text(T.waitingPeriods, style: AppTheme.body(13, w: FontWeight.w800, color: Palette.heading)),
            for (final w in p.waiting)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(children: [
                  Expanded(child: Text(w.$1, style: AppTheme.body(13, color: Palette.inkDim))),
                  Text(w.$2, style: AppTheme.body(13, w: FontWeight.w700, color: Palette.ink)),
                ]),
              ),
            const SizedBox(height: 10),
            Text(T.notCovered, style: AppTheme.body(13, w: FontWeight.w800, color: Palette.heading)),
            const SizedBox(height: 2),
            Text(p.notCovered.join(' · '), style: AppTheme.body(13, color: Palette.inkDim)),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              TextButton.icon(
                onPressed: () => setState(() => _open = !_open),
                icon: Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded),
                label: Text(_open ? T.less : T.details),
              ),
              const Spacer(),
              if (!widget.owned)
                FilledButton(
                  onPressed: _buy,
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                  child: Text(T.buySim),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stat(String label, String value) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: AppTheme.body(11, color: Palette.inkDim)),
            const SizedBox(height: 2),
            Text(value, style: AppTheme.money(15, color: Palette.heading)),
          ],
        ),
      );
}
