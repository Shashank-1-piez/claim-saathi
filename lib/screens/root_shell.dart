import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../services/saathi_voice.dart';
import '../widgets/ai_orb.dart';
import 'bill_check_screen.dart';
import 'policies_screen.dart';
import 'voice_screen.dart';

/// Bottom bar:  Policies  ·  [ Saathi mic ]  ·  Bill check
class RootShell extends StatefulWidget {
  const RootShell({super.key});
  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  final _voiceKey = GlobalKey<VoiceScreenState>();
  int _tab = 0; // 0 policies, 1 voice, 2 bill check

  @override
  void initState() {
    super.initState();
    SaathiVoice.i.init();
  }

  void _go(int i) => setState(() => _tab = i);

  void _mic() {
    if (_tab != 1) _go(1);
    _voiceKey.currentState?.micPressed();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.i,
      builder: (context, _) => Scaffold(
        body: IndexedStack(
          index: _tab,
          children: [
            PoliciesScreen(onAskSaathi: () => _go(1)),
            VoiceScreen(key: _voiceKey, onOpenBill: () => _go(2)),
            const BillCheckScreen(),
          ],
        ),
        bottomNavigationBar: _BottomBar(tab: _tab, onTab: _go, onMic: _mic),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.tab, required this.onTab, required this.onMic});
  final int tab;
  final ValueChanged<int> onTab;
  final VoidCallback onMic;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Palette.surface,
        border: Border(top: BorderSide(color: Palette.hairline)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 72,
          child: Row(
            children: [
              _item(0, Icons.shield_outlined, T.tabPolicies),
              Expanded(
                child: Center(
                  child: Semantics(
                    button: true,
                    label: 'Talk to Saathi',
                    child: GestureDetector(
                      onTap: onMic,
                      child: ValueListenableBuilder<OrbMode>(
                        valueListenable: SaathiVoice.i.mode,
                        builder: (_, m, _) => Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              center: const Alignment(-0.3, -0.4),
                              colors: m == OrbMode.idle
                                  ? Palette.orb
                                  : [Palette.heading, Palette.heading],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Palette.primary.withValues(alpha: 0.35),
                                blurRadius: 18,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Icon(
                            m == OrbMode.idle ? Icons.mic_rounded : Icons.stop_rounded,
                            color: Palette.onPrimary,
                            size: 30,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              _item(2, Icons.receipt_long_outlined, T.tabBill),
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(int i, IconData icon, String label) {
    final sel = i == tab;
    final c = sel ? Palette.primary : Palette.inkDim;
    return Expanded(
      child: InkWell(
        onTap: () => onTab(i),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: c, size: 24),
            const SizedBox(height: 4),
            Text(label,
                style: AppTheme.body(12, w: sel ? FontWeight.w800 : FontWeight.w600, color: c)),
          ],
        ),
      ),
    );
  }
}
