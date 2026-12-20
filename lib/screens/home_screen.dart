import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_state.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../models/chat_log.dart';
import '../models/claim_report.dart';
import '../models/journey.dart';
import '../models/policy.dart';
import '../services/backend.dart';
import '../services/saathi_voice.dart';
import '../widgets/ai_orb.dart';
import '../widgets/cards.dart';
import '../widgets/lang_switch.dart';
import '../widgets/pick_photo.dart';
import '../widgets/plans_view.dart';
import 'profile_screen.dart';
import 'result_screen.dart';

/// Saathi is a companion, not a chatbot. One screen, top to bottom:
///   • the family's status (no cover yet / your cover / bill check / claim);
///   • Saathi, big, with its answer as a caption (tap the mic, speak, tap);
///   • what it brought (plans, bill result) and next steps, always visible;
///   • earlier exchanges folded away. Settings live behind the profile button.
/// No pop-up sheets: choices are buttons on the cards themselves.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

enum _View { home, plans }

class _HomeScreenState extends State<HomeScreen> {
  ChatLog get _log => ChatLog.i; // the saved conversation
  List<Map<String, String>> get _history => _log.ai; // recent turns for the AI
  final _scroll = ScrollController();
  final _text = TextEditingController();
  final _plansKey = GlobalKey();
  bool _busy = false;
  ClaimStage? _lastStage;

  // What is on screen now.
  _View _view = _View.home;
  String? _thinkingText; // e.g. "Reading your papers…"
  Widget Function()? _extra; // a one-off button under the latest line (consent)
  String? _suggestId; // plan Saathi suggests
  String _suggestWhy = '';

  /// Something to continue once the family picks their policy on the
  /// Insurances view (e.g. the bill check they asked for).
  VoidCallback? _afterPolicy;

  AppState get _s => AppState.i;

  @override
  void initState() {
    super.initState();
    _lastStage = _s.claim?.stage;
    SaathiVoice.i.init();
    _s.addListener(_onState);
    if (_log.exchanges.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    }
  }

  @override
  void dispose() {
    _s.removeListener(_onState);
    _scroll.dispose();
    _text.dispose();
    super.dispose();
  }

  /// Redraw on any change; speak when the (simulated) insurer moves the claim.
  void _onState() {
    if (!mounted) return;
    final c = _s.claim;
    if (c != null && c.stage != _lastStage) {
      final first = _lastStage == null;
      _lastStage = c.stage;
      final isCurrentRoute = ModalRoute.of(context)?.isCurrent ?? true;
      if (!first && c.stage != ClaimStage.received && isCurrentRoute && !SaathiVoice.i.busy) {
        SaathiVoice.i.speak(ClaimStatusCard.sentence(c));
      }
    }
    if (c == null) _lastStage = null;
    setState(() {});
  }

  /// Newest message at the bottom, like any chat: follow it.
  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
        }
      });

  /// Saathi speaks: the line shows at once and the voice plays without
  /// blocking, so the family can tap the mic to interrupt or follow up.
  /// [remember]=false keeps app-side lines (errors) out of the AI history.
  Future<void> _say(String text,
      {CardKind card = CardKind.none,
      ClaimReport? report,
      Widget Function()? extra,
      bool remember = true}) async {
    final last = _log.exchanges.isEmpty ? null : _log.exchanges.last;
    setState(() {
      if (last != null && last.you != null && last.reply == null) {
        last
          ..reply = text
          ..card = card
          ..report = report;
      } else {
        _log.exchanges.add(Exchange(reply: text, card: card, report: report));
      }
      _extra = extra;
    });
    _toBottom();
    if (remember) _history.add({'role': 'assistant', 'content': text});
    unawaited(_log.save());
    unawaited(SaathiVoice.i.speak(text));
  }

  /// A new exchange starts: what they said (or the papers they showed).
  void _heard(String text, {List<Uint8List> photos = const []}) {
    setState(() {
      _log.exchanges.add(Exchange(you: text, photoCount: photos.length, photos: photos));
      _extra = null;
    });
    _toBottom();
    unawaited(_log.save());
  }

  Future<void> _clearHistory() async {
    await SaathiVoice.i.stop();
    await _log.clear();
    _s.clearBillCheck(); // the bill result is health data too
    _consent = false;
    if (!mounted) return;
    setState(() {
      _extra = null;
    });
  }

  // ── Profile actions (language is set there directly) ─────────────────────
  /// Insurance on = Arogya Parivar (id 'family'), active 2 years (claim demo, no waiting
  /// period surprise). Off = no cover (selling demo).
  Future<void> _setInsurance(bool on) async {
    await SaathiVoice.i.stop();
    if (on) {
      final now = DateTime.now();
      _s.addExisting(Plan.byId('family'), DateTime(now.year - 2, now.month, now.day));
    } else {
      _s.resetClaim();
      _s.removePolicy();
    }
    _resetView();
  }

  /// Clean screen for the next demo run.
  Future<void> _freshStart() async {
    await _clearHistory();
    _s.resetClaim();
    _consent = false;
    _resetView();
  }

  void _resetView() {
    if (!mounted) return;
    setState(() {
      _view = _View.home;
      _suggestId = null;
      _suggestWhy = '';
      _afterPolicy = null;
    });
  }

  Future<void> _openProfile() async {
    await SaathiVoice.i.stop();
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ProfileScreen(
        onClearChat: _clearHistory,
        onFreshStart: _freshStart,
        onShowPlans: () => _open(_View.plans),
        onInsurance: _setInsurance,
        onNewChat: _startNewChat,
        onOpenSession: _openSession,
      ),
    ));
    if (mounted) setState(() {});
  }

  Future<void> _startNewChat() async {
    await SaathiVoice.i.stop();
    await _log.newSession();
    _consent = false;
    _afterPolicy = null;
    if (!mounted) return;
    setState(() {
      _extra = null;
      _view = _View.home;
      _suggestId = null;
      _suggestWhy = '';
    });
  }

  Future<void> _openSession(String id) async {
    await SaathiVoice.i.stop();
    await _log.openSession(id);
    if (_s.claim == null && _s.policy != null) {
      final latest = _log.exchanges.reversed
          .map((e) => e.report)
          .firstWhere((r) => r != null, orElse: () => null);
      _s.restoreReport(latest);
    }
    if (!mounted) return;
    setState(() {
      _extra = null;
      _view = _View.home;
    });
    _toBottom();
  }

  void _open(_View v) {
    if (_view == v) return;
    setState(() => _view = v);
    if (v == _View.plans) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _plansKey.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            alignment: 0.0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    } else {
      _toBottom();
    }
  }

  // ── Mic: tap to talk, tap again to send ──────────────────────────────────
  void _mic() {
    switch (SaathiVoice.i.mode.value) {
      case OrbMode.listening:
        _send();
      case OrbMode.thinking:
        return; // the answer is on its way
      case OrbMode.speaking:
      case OrbMode.idle:
        _listen(); // tapping while Saathi talks interrupts her
    }
  }

  Future<void> _listen() async {
    if (_busy) return;
    if (!Backend.i.ready) {
      _say(T.notSetUp, remember: false);
      return;
    }
    HapticFeedback.mediumImpact();
    final ok = await SaathiVoice.i.startListening(onAutoStop: _send);
    if (!ok) _say(T.micPermission, remember: false);
  }

  bool _sending = false;
  Future<void> _send() async {
    if (_sending || !SaathiVoice.i.recording) return;
    _sending = true;
    _busy = true;
    try {
      HapticFeedback.lightImpact();
      final heard = await SaathiVoice.i.finishListening();
      if (!mounted) return;
      if (heard.isEmpty) {
        SaathiVoice.i.mode.value = OrbMode.idle;
        await _say(T.didntCatch, remember: false);
        return;
      }
      // Spoke another language? Switch: screen, Saathi's answer and voice.
      final lang = AppLang.fromSpeech(SaathiVoice.i.detectedLanguage, heard);
      if (lang != null) _s.setLang(lang);
      _heard(heard);
      await _handle(heard);
    } finally {
      _sending = false;
      _busy = false; // always: a stuck flag was a dead mic
      if (SaathiVoice.i.mode.value == OrbMode.thinking) {
        SaathiVoice.i.mode.value = OrbMode.idle;
      }
    }
  }

  /// A tapped suggestion or typed text: same path as speech.
  Future<void> _ask(String text) async {
    if (_busy || text.trim().isEmpty) return;
    _busy = true;
    try {
      _heard(text.trim());
      await _handle(text.trim());
    } finally {
      _busy = false;
      if (SaathiVoice.i.mode.value == OrbMode.thinking) {
        SaathiVoice.i.mode.value = OrbMode.idle;
      }
    }
  }

  // ── Understanding: the AI decides, a few sure shortcuts skip it ─────────
  static final _reStatus = RegExp(r'status|where.*claim|claim.*where|స్టేటస్|క్లెయిమ్ ఎక్కడ|स्टेटस|क्लेम कहाँ');
  static final _reBillCheck = RegExp(r'check.*bill|bill.*check|బిల్.*చెక్|चेक.*बिल|बिल.*(चेक|जाँच)');
  // "What if…" is about plans, never a real bill or policy.
  static final _reWhatIf = RegExp(r'\bif\b|\bsuppose\b|అయితే|అనుకుంటే|अगर|मान लो|हुए तो|हो तो');

  // A lone "ok / hmm / yes" isn't a question: don't spend an AI turn on it
  // (it came back as a generic "I am here to help…"). If Saathi had just
  // asked something, it IS an answer, so it goes to the AI.
  static final _reFiller = RegExp(
      r'^\s*(ok|okay|hmm+|hm|yes|yeah|ya|haan|ha|accha|achha|theek hai|thik hai|ఓకే|సరే|అవును|హా|हाँ|हां|ठीक है|अच्छा|ओके)\s*[.!?।]*\s*$');

  Future<void> _handle(String text) async {
    _afterPolicy = null;
    final t = text.toLowerCase();
    if (_reFiller.hasMatch(t)) {
      final ex = _log.exchanges;
      final prev = ex.length >= 2 ? ex[ex.length - 2].reply ?? '' : '';
      if (!prev.trim().endsWith('?')) return _say(T.whatNext, remember: false);
    }
    if (_s.claim != null && _reStatus.hasMatch(t)) {
      return _say(ClaimStatusCard.sentence(_s.claim!));
    }
    if (_s.report == null && _reBillCheck.hasMatch(t)) return _showPapers();

    if (!Backend.i.ready) return _say(T.notSetUp, remember: false);
    SaathiVoice.i.thinking();
    final ChatReply reply;
    try {
      reply = await _chat(text);
    } catch (e) {
      debugPrint('🧠 policy-chat failed: $e');
      if (mounted) await _say(T.brainError, remember: false);
      return;
    }
    if (!mounted) return;
    _history.add({'role': 'user', 'content': text});

    // Saathi suggested a plan: mark it on the Insurances view.
    if (reply.suggest != null) {
      setState(() {
        _suggestId = reply.suggest;
        _suggestWhy = reply.suggestWhy;
      });
    }
    final say = reply.say.trim().isEmpty ? T.didntCatch : reply.say;
    final whatIf = _reWhatIf.hasMatch(t);
    // Saathi asks for the papers: an upload card goes under its reply.
    final askPapers = _s.policy != null &&
        !whatIf &&
        (reply.action == 'show_bill' || reply.action == 'ask_papers');
    await _say(say, card: askPapers ? CardKind.papers : CardKind.none);

    switch (reply.action) {
      case 'show_plans':
        _open(_View.plans);
      case 'add_policy' when !whatIf:
        if (_s.policy == null) _open(_View.plans);
      case 'show_bill' || 'ask_papers' when !whatIf:
        if (_s.policy == null) {
          _afterPolicy = () => _showPapers(keepTalking: true);
          _open(_View.plans);
        }
      default:
        // Talking about plans before they have one: show them.
        if (reply.suggest != null ||
            (reply.plans.isNotEmpty && _s.policy == null && _s.report == null)) {
          _open(_View.plans);
        }
    }
  }

  /// One AI turn, retried once (cold starts / a busy moment).
  Future<ChatReply> _chat(String text) async {
    Future<ChatReply> once() => Backend.i
        .policyChat(_history, text, AppLang.current.code, context: _context())
        .timeout(const Duration(seconds: 20));
    try {
      return await once();
    } catch (e) {
      debugPrint('🧠 policy-chat failed once ($e), retrying');
      return once();
    }
  }

  String _context() => [
        _s.aiContext(),
        if (_view == _View.plans) 'SCREEN: the Insurances view with all plans is open.',
        if (_suggestId != null) 'ALREADY SUGGESTED: ${Plan.byId(_suggestId!).name}.',
      ].join('\n');

  // ── Plans (Insurances view callbacks) ────────────────────────────────────
  void _buy(Plan p) {
    _afterPolicy = null;
    setState(() {
      _suggestId = null;
      _suggestWhy = '';
    });
    _s.buy(p);
    _open(_View.home);
    _say(T.bought(p.name), card: CardKind.ecard);
  }

  void _have(Plan p, DateTime since) {
    final next = _afterPolicy;
    _afterPolicy = null;
    setState(() {
      _suggestId = null;
      _suggestWhy = '';
    });
    _s.addExisting(p, since);
    _open(_View.home);
    if (next != null) {
      next();
    } else {
      _say(T.policySaved(p.name));
    }
  }

  /// No policy yet: show the plans so they pick theirs (or buy), then go on.
  void _needPolicy(VoidCallback then) {
    _afterPolicy = then;
    _say(T.whichPolicy, remember: false);
    _open(_View.plans);
  }

  // ── Policy e-card ────────────────────────────────────────────────────────
  /// The e-card, shown with Saathi's line (no dialog).
  void _ecard() {
    final p = _s.policy;
    if (p == null) return;
    _open(_View.home);
    _say(T.eCardBody, remember: false, card: CardKind.ecard);
  }

  Widget _ecardCard(Policy p) => SCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${p.plan.name} · ${T.eCard}', style: AppTheme.label(color: Palette.inkDim)),
            const SizedBox(height: 8),
            Text(T.policyNo, style: AppTheme.body(12, color: Palette.inkDim)),
            Text(p.number, style: AppTheme.money(22)),
            const SizedBox(height: 8),
            Text('${p.plan.insurer} · ${p.plan.forWhom}', style: AppTheme.body(14)),
            Text('${T.cover} ${rupees(p.plan.sumInsured)} · ${T.since(_date(p.since))}',
                style: AppTheme.body(14)),
          ],
        ),
      );

  // ── Papers → check before submitting ─────────────────────────────────
  bool _consent = false; // asked once per app session (DPDP)

  /// One button: pick ALL papers at once, any order. The AI works out which
  /// is the bill / discharge summary / pharmacy bill, checks them against the
  /// family's plan, and Saathi says what it found, what is missing and how
  /// much is likely paid, here on the main screen. More papers later
  /// re-check everything together.
  Future<void> _showPapers({bool keepTalking = false}) async {
    if (_s.policy == null) return _needPolicy(() => _showPapers(keepTalking: true));
    // First time: the upload card says what to pick and asks consent (DPDP).
    if (!_consent) {
      final last = _log.exchanges.isEmpty ? null : _log.exchanges.last;
      if (last?.card == CardKind.papers) {
        _toBottom();
        unawaited(SaathiVoice.i.speak(T.uploadAsk));
      } else {
        await _say(T.uploadAsk, remember: false, card: CardKind.papers);
      }
      return;
    }
    if (!keepTalking) await SaathiVoice.i.stop();
    if (!mounted) return;
    final photos = await pickPapers(context);
    if (photos.isEmpty || !mounted) return;
    final candidate = [..._s.papers, ...photos];
    if (candidate.length > 8) candidate.removeRange(0, candidate.length - 8);
    _heard(T.showedN(photos.length), photos: photos);
    _open(_View.home);
    final wasBusy = _busy;
    _busy = true;
    setState(() => _thinkingText = T.readingPapers);
    SaathiVoice.i.thinking();
    try {
      final p = _s.policy!;
      final res = await Backend.i
          .checkClaim(
            photos: candidate,
            planId: p.plan.id,
            policyStart: p.sinceIso,
            language: AppLang.current.code,
            customPlan: p.plan.id == 'custom' ? p.plan : null,
          )
          .timeout(const Duration(seconds: 90));
      if (!mounted) return;
      final r = res.report;
      if (r == null) {
        await _say(res.error == 'no_bill' ? T.noBillFound : T.couldNotCheck, remember: false);
        return;
      }
      _s.addPapers(photos);
      _s.setReport(r);
      _history.add({
        'role': 'user',
        'content': '(I showed ${_s.papers.length} photos of my hospital papers for checking.)',
      });
      await _say(r.spokenSummary, card: CardKind.bill, report: r);
    } catch (e) {
      debugPrint('📄 check-claim failed: $e');
      if (mounted) await _say(T.couldNotCheck, remember: false);
    } finally {
      _busy = wasBusy;
      if (mounted) setState(() => _thinkingText = null);
      if (SaathiVoice.i.mode.value == OrbMode.thinking) SaathiVoice.i.mode.value = OrbMode.idle;
    }
  }

  Future<void> _openResult(ClaimReport r) async {
    await SaathiVoice.i.stop();
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ResultScreen(report: r)));
  }

  /// Submit to the insurer (confirmed on the result card itself).
  void _submit() {
    _s.submitClaim();
    final c = _s.claim;
    if (c != null) _say(ClaimStatusCard.sentence(c));
  }

  /// The (simulated) insurer asked for pharmacy bills: show them, same way.
  Future<void> _answerQuery() async {
    final photos = await pickPapers(context);
    if (photos.isEmpty || !mounted) return;
    _s.answerQuery(photos);
    _say(T.stageReceived);
  }

  static String _date(DateTime d) => '${d.day}/${d.month}/${d.year}';

  // ── UI: a chat thread, like ChatGPT / Claude ─────────────────────────────
  /// Next steps: under the latest answer, changing with where the family is.
  List<(IconData, String, VoidCallback)> get _nextSteps {
    final p = _s.policy, r = _s.report;
    if (_s.claim != null) {
      return [(Icons.track_changes_rounded, T.sugStatus, () => _ask(T.sugStatus))];
    }
    if (p == null) {
      return [
        (Icons.shield_outlined, T.sugPlan, () => _ask(T.sugPlan)),
        (Icons.verified_user_outlined, T.sugHave, () => _needPolicy(() {})),
        (Icons.help_outline_rounded, T.sugFather, () => _ask(T.sugFather)),
      ];
    }
    if (r != null) {
      return [
        (Icons.help_outline_rounded, T.sugWhyLess, () => _ask(T.sugWhyLess)),
        (Icons.add_photo_alternate_outlined, T.sugMorePapers, _showPapers),
      ];
    }
    return [
      (Icons.local_hospital_outlined, T.sugMotherAdmitted, () => _ask(T.sugMotherAdmitted)),
      (Icons.receipt_long_rounded, T.sugBill, _showPapers),
      (Icons.description_outlined, T.sugMine, () => _ask(T.sugMine)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final all = _log.exchanges;
    final claim = _s.claim;
    return Scaffold(
      backgroundColor: Palette.bg,
      body: SafeArea(
        child: Column(
          children: [
            _header(),
            // Developer-only: an app built without .env can't reach Saathi.
            if (kDebugMode && !Backend.i.ready)
              Container(
                width: double.infinity,
                color: Palette.high,
                padding: const EdgeInsets.all(10),
                child: Text(
                  'DEV: built without .env. Use Run ▶ in VS Code, or: flutter run --dart-define-from-file=.env',
                  style: AppTheme.body(13, w: FontWeight.w700, color: Colors.white),
                ),
              ),
            _statusStrip(),
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                children: [
                  if (all.isEmpty) _welcome(),
                  for (var i = 0; i < all.length; i++) _message(all[i], live: i == all.length - 1),
                  if (_extra != null) ...[const SizedBox(height: 10), _extra!()],
                  if (claim != null) ...[
                    const SizedBox(height: 12),
                    ClaimStatusCard(claim: claim, onShowPharmacy: _answerQuery),
                  ],
                  if (_view == _View.plans) ...[
                    const SizedBox(height: 12),
                    PlansView(
                      key: _plansKey,
                      suggestId: _suggestId,
                      suggestWhy: _suggestWhy,
                      onClose: () {
                        _afterPolicy = null;
                        _open(_View.home);
                      },
                      onBuy: _buy,
                      onHave: _have,
                    ),
                  ],
                  if (all.isNotEmpty && _view == _View.home) ...[
                    const SizedBox(height: 14),
                    _nextStepChips(),
                  ],
                ],
              ),
            ),
            _inputBar(),
          ],
        ),
      ),
    );
  }

  Widget _header() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 12, 6),
        child: Row(
          children: [
            // The brand mark (same as the app icon and splash).
            Image.asset('assets/brand/logo.png', width: 34, height: 34),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                AppInfo.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.h(18.5),
              ),
            ),
            const SizedBox(width: 6),
            const LangSwitch(),
            const SizedBox(width: 6),
            Semantics(
              button: true,
              label: T.profile,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _openProfile,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: const BoxDecoration(gradient: Palette.hero, shape: BoxShape.circle),
                      child: const Icon(Icons.person_rounded, color: Colors.white, size: 20),
                    ),
                    if (_s.policy != null)
                      Positioned(
                        right: -1,
                        bottom: -1,
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: Palette.ok,
                            shape: BoxShape.circle,
                            border: Border.all(color: Palette.bg, width: 2.5),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );

  /// One slim line under the header: their cover (or none yet) and, when
  /// there is one, the bill check / claim in a second line.
  Widget _statusStrip() {
    final p = _s.policy, r = _s.report, c = _s.claim;
    final second = c != null
        ? ClaimStatusCard.sentence(c)
        : r != null
            ? T.billLine(rupees(r.likelyPayable), rupees(r.claimed))
            : null;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 2, 16, 0),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(gradient: Palette.hero, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          Icon(p == null ? Icons.shield_outlined : Icons.verified_user_rounded,
              color: Palette.gold, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  p == null
                      ? T.noCoverYet
                      : '${p.plan.name} · ${T.cover} ${rupees(p.plan.sumInsured)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(14, w: FontWeight.w800, color: Colors.white),
                ),
                if (second != null)
                  Text(second,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(12, w: FontWeight.w600, color: Palette.onDeepDim)),
              ],
            ),
          ),
          TextButton(
            onPressed: p == null ? () => _open(_View.plans) : _ecard,
            style: TextButton.styleFrom(
              foregroundColor: Palette.gold,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: const Size(0, 36),
            ),
            child: Text(p == null ? T.seePlans : T.eCard,
                style: AppTheme.body(13, w: FontWeight.w800, color: Palette.gold)),
          ),
        ],
      ),
    );
  }

  /// Empty chat: a short greeting and what you can ask.
  Widget _welcome() => Padding(
        padding: const EdgeInsets.only(top: 36),
        child: Column(
          children: [
            ValueListenableBuilder<OrbMode>(
              valueListenable: SaathiVoice.i.mode,
              builder: (_, m, _) =>
                  AiOrb(colors: Palette.orb, mode: m, level: SaathiVoice.i.level, size: 84),
            ),
            const SizedBox(height: 16),
            Text(T.hello, textAlign: TextAlign.center, style: AppTheme.h(22)),
            const SizedBox(height: 6),
            Text(T.helloSub,
                textAlign: TextAlign.center, style: AppTheme.body(15, color: Palette.inkDim)),
            const SizedBox(height: 22),
            _nextStepChips(center: true),
          ],
        ),
      );

  /// One exchange: their message on the right, Saathi's answer on the left
  /// (plain text, no bubble), then the card that came with it.
  Widget _message(Exchange e, {required bool live}) {
    if (!live) return _messageBody(e, live: false, mode: OrbMode.idle);
    return ValueListenableBuilder<OrbMode>(
      valueListenable: SaathiVoice.i.mode,
      builder: (_, m, _) => _messageBody(e, live: true, mode: m),
    );
  }

  Widget _messageBody(Exchange e, {required bool live, required OrbMode mode}) {
    final thinking = live && e.reply == null && (mode == OrbMode.thinking || _thinkingText != null);
    final card = _cardFor(e);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (e.you != null) _userBubble(e),
        if (thinking || e.reply != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: live
                      ? AiOrb(colors: Palette.orb, mode: mode, level: SaathiVoice.i.level, size: 24)
                      : Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(colors: Palette.orb),
                          ),
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: thinking
                      ? Text(_thinkingText ?? T.thinking,
                          style: AppTheme.body(15, w: FontWeight.w600, color: Palette.inkDim))
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(e.reply!,
                                style: AppTheme.body(16, color: Palette.heading)
                                    .copyWith(height: 1.5)),
                            const SizedBox(height: 2),
                            SpeakerButton(
                              id: live ? 'reply' : 'ex:${e.at.microsecondsSinceEpoch}',
                              text: () => e.reply!,
                              size: 32,
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        if (card != null) Padding(padding: const EdgeInsets.only(top: 10), child: card),
        const SizedBox(height: 14),
      ],
    );
  }

  Widget _userBubble(Exchange e) => Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Palette.primarySoft,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18),
                bottomRight: Radius.circular(4),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (e.photos.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      alignment: WrapAlignment.end,
                      children: [
                        for (final ph in e.photos)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.memory(ph, width: 52, height: 52, fit: BoxFit.cover),
                          ),
                      ],
                    ),
                  ),
                Text(e.you!, style: AppTheme.body(15, w: FontWeight.w600, color: Palette.heading)),
              ],
            ),
          ),
        ),
      );

  Widget _nextStepChips({bool center = false}) {
    final steps = [
      ..._nextSteps,
      if (!center && _log.exchanges.isNotEmpty)
        (Icons.add_comment_outlined, T.newChat, () => _startNewChat()),
    ];
    return Wrap(
      alignment: center ? WrapAlignment.center : WrapAlignment.start,
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (icon, label, onTap) in steps)
          ActionChip(
            avatar: Icon(icon, size: 17, color: Palette.primary),
            label: Text(label),
            labelStyle: AppTheme.body(13, w: FontWeight.w700, color: Palette.heading),
            backgroundColor: Palette.surface,
            side: const BorderSide(color: Palette.primarySoft2),
            shape: const StadiumBorder(),
            onPressed: onTap,
          ),
      ],
    );
  }

  /// The newest bill check is the one that can still be submitted.
  Exchange? get _lastBill {
    for (final e in _log.exchanges.reversed) {
      if (e.card == CardKind.bill && e.report != null) return e;
    }
    return null;
  }

  Widget? _cardFor(Exchange e) {
    switch (e.card) {
      case CardKind.bill:
        final r = e.report;
        if (r == null) return null;
        final canSubmit = _s.report != null && identical(e.report, _s.report) && identical(e, _lastBill);
        return BillResultCard(
          report: r,
          onOpen: () => _openResult(r),
          onSubmit: canSubmit ? _submit : null,
        );
      case CardKind.ecard:
        final p = _s.policy;
        return p == null ? null : _ecardCard(p);
      case CardKind.papers:
        return _papersCard(e);
      case CardKind.none:
        return null;
    }
  }

  /// Saathi asked for the papers: what to photograph, and one button that
  /// picks them all at once. Tapping it is the consent (DPDP), said on it.
  Widget _papersCard(Exchange e) {
    final idx = _log.exchanges.indexOf(e);
    final checked = idx >= 0 &&
        _log.exchanges.skip(idx + 1).any((x) => x.card == CardKind.bill && x.report != null);
    Widget row(IconData icon, String t) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: Palette.primarySoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: Palette.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(t, style: AppTheme.body(14, w: FontWeight.w700, color: Palette.heading)),
              ),
            ],
          ),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        color: Palette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Palette.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(T.papersTitle.toUpperCase(), style: AppTheme.label(color: Palette.inkDim)),
              const Spacer(),
              if (checked)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.check_circle_rounded, size: 16, color: Palette.ok),
                    const SizedBox(width: 4),
                    Text(T.papersChecked,
                        style: AppTheme.body(12, w: FontWeight.w800, color: Palette.ok)),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 8),
          row(Icons.receipt_long_rounded, T.paperBillLine),
          row(Icons.assignment_turned_in_outlined, T.paperDischargeLine),
          row(Icons.medication_outlined, T.paperPharmacyLine),
          const SizedBox(height: 8),
          Text(T.papersPickAll, style: AppTheme.body(13, color: Palette.inkDim)),
          const SizedBox(height: 12),
          checked
              ? OutlinedButton.icon(
                  onPressed: _uploadFromCard,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: Text(T.uploadMore),
                )
              : FilledButton.icon(
                  onPressed: _uploadFromCard,
                  icon: const Icon(Icons.upload_rounded),
                  label: Text(T.uploadPhotos),
                ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.lock_outline_rounded, size: 14, color: Palette.ok),
              const SizedBox(width: 6),
              Expanded(
                child: Text(T.papersPrivacy, style: AppTheme.body(12, color: Palette.inkDim)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _uploadFromCard() {
    _consent = true;
    _showPapers();
  }

  /// ChatGPT-style bar: ➕ papers · text box · mic (send arrow once typing).
  Widget _inputBar() => Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        decoration: BoxDecoration(
          color: Palette.bg,
          border: const Border(top: BorderSide(color: Palette.hairline)),
        ),
        child: ValueListenableBuilder<OrbMode>(
          valueListenable: SaathiVoice.i.mode,
          builder: (_, m, _) {
            final listening = m == OrbMode.listening;
            return Container(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
              decoration: BoxDecoration(
                color: Palette.surface,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: listening ? Palette.high : Palette.hairline, width: 1.2),
                boxShadow: [BoxShadow(color: Palette.shadow, blurRadius: 12, offset: const Offset(0, 4))],
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: T.show,
                    onPressed: listening ? null : _showPapers,
                    icon: const Icon(Icons.add_rounded, color: Palette.primary),
                  ),
                  Expanded(
                    child: listening
                        ? Row(
                            children: [
                              const Icon(Icons.graphic_eq_rounded, color: Palette.high, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(T.listening,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.body(15, w: FontWeight.w700, color: Palette.high)),
                              ),
                            ],
                          )
                        : TextField(
                            controller: _text,
                            minLines: 1,
                            maxLines: 4,
                            textInputAction: TextInputAction.send,
                            onChanged: (_) => setState(() {}),
                            onSubmitted: (_) => _sendText(),
                            style: AppTheme.body(15, color: Palette.heading),
                            decoration: InputDecoration(
                              hintText: m == OrbMode.thinking ? T.thinking : T.askSaathi,
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(vertical: 10),
                            ),
                          ),
                  ),
                  const SizedBox(width: 4),
                  _text.text.trim().isNotEmpty && !listening
                      ? IconButton.filled(
                          tooltip: T.type,
                          onPressed: _sendText,
                          style: IconButton.styleFrom(backgroundColor: Palette.primary),
                          icon: const Icon(Icons.arrow_upward_rounded),
                        )
                      : Semantics(
                          button: true,
                          label: T.tapToTalk,
                          child: GestureDetector(
                            onTap: _mic,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: listening ? Palette.high : null,
                                gradient: listening ? null : Palette.hero,
                              ),
                              child: Icon(
                                switch (m) {
                                  OrbMode.listening => Icons.stop_rounded,
                                  OrbMode.thinking => Icons.more_horiz_rounded,
                                  _ => Icons.mic_rounded,
                                },
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                ],
              ),
            );
          },
        ),
      );

  void _sendText() {
    final v = _text.text;
    _text.clear();
    FocusScope.of(context).unfocus();
    setState(() {});
    _ask(v);
  }
}
