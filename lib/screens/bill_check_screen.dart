import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/app_state.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../models/claim_report.dart';
import '../models/policy.dart';
import '../services/backend.dart';
import 'report_screen.dart';

/// Tab 2 (the core): photograph the hospital papers, AI checks them against
/// the chosen policy and shows what may get cut — before submitting.
class BillCheckScreen extends StatefulWidget {
  const BillCheckScreen({super.key});
  @override
  State<BillCheckScreen> createState() => _BillCheckScreenState();
}

class _BillCheckScreenState extends State<BillCheckScreen> {
  final _picker = ImagePicker();
  final _images = <String, Uint8List>{};
  String? _planId; // null = the policy they hold, else Saathi Family
  bool _consent = false;
  bool _checking = false;

  Plan get _plan => Plan.byId(_planId ?? AppState.i.policy?.plan.id ?? 'family');

  Future<void> _pick(String slot) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded),
              title: Text(T.takePhoto),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: Text(T.fromGallery),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    final f = await _picker.pickImage(source: source, maxWidth: 2000, imageQuality: 85);
    if (f == null) return;
    final bytes = await f.readAsBytes();
    setState(() => _images[slot] = bytes);
  }

  Future<void> _pickPlan() async {
    final id = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final p in Plan.all)
              ListTile(
                title: Text(p.name),
                subtitle: Text('${p.insurer} · ${T.cover} ${rupees(p.sumInsured)}'),
                trailing: p.id == _plan.id
                    ? const Icon(Icons.check_rounded, color: Palette.primary)
                    : null,
                onTap: () => Navigator.pop(ctx, p.id),
              ),
          ],
        ),
      ),
    );
    if (id != null) setState(() => _planId = id);
  }

  Future<void> _check() async {
    setState(() => _checking = true);
    try {
      final r = await Backend.i.checkClaim(
        images: _images,
        planId: _plan.id,
        language: AppLang.current.code,
      );
      if (mounted) _open(r);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(T.couldNotCheck)));
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  void _open(ClaimReport r) {
    AppState.i.setReport(r);
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReportScreen(report: r)));
  }

  @override
  Widget build(BuildContext context) {
    final canCheck = _images.containsKey('bill') && _consent && !_checking;
    final last = AppState.i.report;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          Text(T.billTitle, style: AppTheme.h(26)),
          const SizedBox(height: 4),
          Text(T.billSub, style: AppTheme.body(13, color: Palette.inkDim)),
          const SizedBox(height: 18),
          SCard(
            color: Palette.primarySoft,
            onTap: _pickPlan,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(T.checkingAgainst, style: AppTheme.body(12, color: Palette.inkDim)),
                      Text('${_plan.name} · ${rupees(_plan.sumInsured)}',
                          style: AppTheme.body(15, w: FontWeight.w800, color: Palette.heading)),
                    ],
                  ),
                ),
                const Icon(Icons.unfold_more_rounded, color: Palette.primary),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(T.addPhotos, style: AppTheme.label(color: Palette.inkDim)),
          const SizedBox(height: 10),
          _Slot(title: T.slotBill, image: _images['bill'], onTap: () => _pick('bill')),
          const SizedBox(height: 10),
          _Slot(title: T.slotDischarge, image: _images['discharge'], onTap: () => _pick('discharge')),
          const SizedBox(height: 10),
          _Slot(
            title: T.slotPharmacy,
            hint: '${T.optional} · ${T.tapToAdd}',
            image: _images['pharmacy'],
            onTap: () => _pick('pharmacy'),
          ),
          const SizedBox(height: 14),
          CheckboxListTile(
            value: _consent,
            onChanged: (v) => setState(() => _consent = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text(T.consent, style: AppTheme.body(13, color: Palette.inkDim)),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: canCheck ? _check : null,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            child: _checking
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                          width: 18, height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2.5, color: Palette.onPrimary)),
                      const SizedBox(width: 10),
                      Text(T.checking),
                    ],
                  )
                : Text(T.checkBill),
          ),
          const SizedBox(height: 6),
          Center(
            child: TextButton(
              onPressed: () => _open(ClaimReport.sample()),
              child: Text(T.trySample),
            ),
          ),
          if (last != null)
            Center(
              child: TextButton.icon(
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => ReportScreen(report: last))),
                icon: const Icon(Icons.history_rounded),
                label: Text(T.lastCheck),
              ),
            ),
        ],
      ),
    );
  }
}

class _Slot extends StatelessWidget {
  const _Slot({required this.title, required this.image, required this.onTap, this.hint});
  final String title;
  final String? hint;
  final Uint8List? image;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final done = image != null;
    return SCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: 52,
              height: 52,
              color: done ? Palette.okBg : Palette.primarySoft,
              child: done
                  ? Image.memory(image!, fit: BoxFit.cover)
                  : const Icon(Icons.photo_camera_outlined, color: Palette.primary),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTheme.body(15, w: FontWeight.w800, color: Palette.heading)),
                Text(done ? T.added(1) : (hint ?? T.tapToAdd),
                    style: AppTheme.body(12, color: done ? Palette.ok : Palette.inkDim)),
              ],
            ),
          ),
          Icon(done ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded,
              color: done ? Palette.ok : Palette.primary),
        ],
      ),
    );
  }
}
