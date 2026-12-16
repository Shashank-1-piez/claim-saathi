import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../services/backend.dart';
import '../services/saathi_voice.dart';
import '../widgets/ai_orb.dart';
import '../widgets/lang_switch.dart';

/// Middle of the bottom bar: talk to Saathi. Speech → text (Saarika) →
/// a quick shortcut (hospital / bill) or the AI (Sarvam LLM, grounded in the
/// sample policies) → spoken reply (Bulbul).
class VoiceScreen extends StatefulWidget {
  const VoiceScreen({super.key, required this.onOpenBill});
  final VoidCallback onOpenBill;
  @override
  State<VoiceScreen> createState() => VoiceScreenState();
}

class _Msg {
  _Msg(this.text, {required this.fromUser, this.action});
  String text;
  final bool fromUser;
  final ({String label, VoidCallback onTap})? action;
}

class VoiceScreenState extends State<VoiceScreen> {
  final _msgs = <_Msg>[];
  final _history = <Map<String, String>>[];
  final _scroll = ScrollController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _msgs.add(_Msg(T.greet, fromUser: false));
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _add(_Msg m) {
    setState(() => _msgs.add(m));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _say(String text, {({String label, VoidCallback onTap})? action}) async {
    _add(_Msg(text, fromUser: false, action: action));
    _history.add({'role': 'assistant', 'content': text});
    await SaathiVoice.i.speak(text);
  }

  /// Centre mic: start listening, or stop if Saathi is already busy.
  void micPressed() {
    if (SaathiVoice.i.busy) {
      SaathiVoice.i.stop();
      return;
    }
    _listen();
  }

  Future<void> _listen() async {
    if (_busy) return;
    if (!Backend.i.ready) {
      _say(T.offline);
      return;
    }
    _busy = true;
    _Msg? live;
    final heard = await SaathiVoice.i.listen(onPartial: (p) {
      if (live == null) {
        live = _Msg(p, fromUser: true);
        _add(live!);
      } else {
        setState(() => live!.text = p);
      }
    });
    if (heard.isEmpty) {
      if (live != null) setState(() => _msgs.remove(live));
      _busy = false;
      _say(T.didntCatch);
      return;
    }
    if (live == null) {
      _add(_Msg(heard, fromUser: true));
    } else {
      setState(() => live!.text = heard);
    }
    await _handle(heard);
    _busy = false;
  }

  /// A tapped chip, same path as speech.
  Future<void> _chip(String text) async {
    if (_busy) return;
    _busy = true;
    _add(_Msg(text, fromUser: true));
    await _handle(text);
    _busy = false;
  }

  String? _intent(String t) {
    final s = t.toLowerCase();
    if (RegExp(r'hospital|admit|ఆసుపత్రి|హాస్పిటల్|అడ్మిట్|अस्पताल|हॉस्पिटल|भर्ती').hasMatch(s)) {
      return 'hospital';
    }
    if (RegExp(r'bill|check|claim|బిల్|క్లెయిమ్|बिल|क्लेम|जाँच').hasMatch(s)) return 'bill';
    if (RegExp(r'my policy|నా పాలసీ|मेरी पॉलिसी').hasMatch(s)) return 'mine';
    return null;
  }

  Future<void> _handle(String text) async {
    switch (_intent(text)) {
      case 'hospital':
        await _say(T.hospitalSteps, action: (label: T.openBill, onTap: widget.onOpenBill));
        return;
      case 'bill':
        widget.onOpenBill();
        return;
      case 'mine':
        final p = AppState.i.policy?.plan;
        if (p == null) {
          await _say(T.noPolicyYet);
          return;
        }
        text = T.explainAsk(p.name);
    }
    if (!Backend.i.ready) {
      await _say(T.offline);
      return;
    }
    SaathiVoice.i.thinking();
    try {
      final owned = AppState.i.policy?.plan.name;
      final say = await Backend.i.policyChat(
        _history,
        owned == null ? text : '$text\n(The family holds: $owned)',
        AppLang.current.code,
      );
      _history.add({'role': 'user', 'content': text});
      await _say(say);
    } catch (_) {
      SaathiVoice.i.stop();
      await _say(T.offline);
    }
  }

  String _status(OrbMode m) => switch (m) {
        OrbMode.listening => T.listening,
        OrbMode.thinking => T.thinking,
        OrbMode.speaking => T.speaking,
        OrbMode.idle => T.tapToSpeak,
      };

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(T.voiceTitle, style: AppTheme.h(26)),
                      const SizedBox(height: 4),
                      Text(T.voiceSub, style: AppTheme.body(13, color: Palette.inkDim)),
                    ],
                  ),
                ),
                const LangSwitch(),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              itemCount: _msgs.length,
              itemBuilder: (_, i) => _Bubble(
                // The greeting follows the language switch.
                msg: i == 0 ? _Msg(T.greet, fromUser: false) : _msgs[i],
              ),
            ),
          ),
          ValueListenableBuilder<OrbMode>(
            valueListenable: SaathiVoice.i.mode,
            builder: (_, m, _) => Column(
              children: [
                GestureDetector(
                  onTap: micPressed,
                  child: AiOrb(
                    colors: Palette.orb,
                    mode: m,
                    level: SaathiVoice.i.level,
                    size: 110,
                  ),
                ),
                const SizedBox(height: 6),
                Text(_status(m),
                    style: AppTheme.body(14, w: FontWeight.w700, color: Palette.primary)),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in [T.chipExplain, T.chipHospital, T.chipBill])
                  ActionChip(
                    label: Text(c),
                    onPressed: () => _chip(c),
                    backgroundColor: Palette.surface,
                    side: const BorderSide(color: Palette.hairline),
                    labelStyle: AppTheme.body(13, w: FontWeight.w600, color: Palette.ink),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.msg});
  final _Msg msg;

  @override
  Widget build(BuildContext context) {
    final me = msg.fromUser;
    return Align(
      alignment: me ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: me ? Palette.primarySoft2 : Palette.surface,
          border: me ? null : Border.all(color: Palette.hairline),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(me ? 18 : 4),
            bottomRight: Radius.circular(me ? 4 : 18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(msg.text, style: AppTheme.body(15, color: Palette.heading)),
            if (msg.action != null) ...[
              const SizedBox(height: 10),
              FilledButton.tonal(
                onPressed: msg.action!.onTap,
                style: FilledButton.styleFrom(
                  backgroundColor: Palette.primarySoft,
                  foregroundColor: Palette.primary,
                  minimumSize: const Size(0, 40),
                ),
                child: Text(msg.action!.label),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
