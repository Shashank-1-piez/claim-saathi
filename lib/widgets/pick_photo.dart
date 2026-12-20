import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/config.dart';
import '../core/theme.dart';

final _picker = ImagePicker();
const _maxPapers = 8;

/// Pick claim papers from either the camera (supports snapping multiple papers
/// in one go) or the photo gallery (multi-select). Empty if cancelled.
/// Photos are shrunk so up to 8 fit in one check.
Future<List<Uint8List>> pickPapers(BuildContext context) async {
  final result = await showModalBottomSheet<List<Uint8List>>(
    context: context,
    backgroundColor: Palette.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const _PickPapersSheet(),
  );
  return result ?? const [];
}

class _PickPapersSheet extends StatefulWidget {
  const _PickPapersSheet();

  @override
  State<_PickPapersSheet> createState() => _PickPapersSheetState();
}

class _PickPapersSheetState extends State<_PickPapersSheet> {
  final _captured = <Uint8List>[];
  bool _picking = false;

  Future<void> _fromCamera() async {
    if (_picking || _captured.length >= _maxPapers) return;
    setState(() => _picking = true);
    try {
      final f = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        imageQuality: 75,
      );
      if (f != null) {
        final bytes = await f.readAsBytes();
        if (!mounted) return;
        setState(() => _captured.add(bytes));
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _fromGallery() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final remaining = _maxPapers - _captured.length;
      if (remaining <= 0) return;
      final files = await _picker.pickMultiImage(
        maxWidth: 1600,
        imageQuality: 75,
        limit: remaining,
      );
      final list = [for (final f in files.take(remaining)) await f.readAsBytes()];
      if (!mounted) return;
      if (list.isNotEmpty) {
        Navigator.of(context).pop([..._captured, ...list]);
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Palette.hairline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(T.papersTitle, style: AppTheme.h(20)),
            const SizedBox(height: 4),
            Text(T.papersPickAll, style: AppTheme.body(13, color: Palette.inkDim)),
            if (_captured.isNotEmpty) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < _captured.length; i++)
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.memory(_captured[i], width: 64, height: 64, fit: BoxFit.cover),
                        ),
                        Positioned(
                          right: -6,
                          top: -6,
                          child: GestureDetector(
                            onTap: () => setState(() => _captured.removeAt(i)),
                            child: Container(
                              width: 22,
                              height: 22,
                              decoration: const BoxDecoration(
                                color: Palette.heading,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.close_rounded, color: Colors.white, size: 14),
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (_captured.length < _maxPapers) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _picking ? null : _fromCamera,
                        icon: const Icon(Icons.photo_camera_rounded),
                        label: Text(T.addAnotherPhoto),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _picking ? null : () => Navigator.of(context).pop(_captured),
                      icon: const Icon(Icons.check_rounded),
                      label: Text('${T.done} (${_captured.length})'),
                    ),
                  ),
                ],
              ),
            ] else ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _picking ? null : _fromCamera,
                icon: const Icon(Icons.photo_camera_rounded),
                label: Text(T.takePhoto),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _picking ? null : _fromGallery,
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(T.fromGallery),
              ),
            ],
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(const <Uint8List>[]),
              child: Text(T.cancel),
            ),
          ],
        ),
      ),
    );
  }
}
