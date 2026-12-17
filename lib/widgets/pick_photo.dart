import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

final _picker = ImagePicker();

/// One tap: pick ALL the papers at once from the phone's photos (any order;
/// the AI works out which is which). No chooser pop-up. Empty if cancelled.
/// Photos are shrunk so up to 8 fit in one check.
Future<List<Uint8List>> pickPapers() async {
  final files = await _picker.pickMultiImage(maxWidth: 1600, imageQuality: 75, limit: 8);
  return [for (final f in files.take(8)) await f.readAsBytes()];
}
