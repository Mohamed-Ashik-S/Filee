// Getting a clean picture of the form: Google's document scanner shows the page borders live,
// takes the photo, and straightens and crops it. If it is not available, the normal camera is used.
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

/// Most pages one scan can take (the scanner shows its own "add page" button)
const maxPages = 5;

/// Returns the JPEG of the scanned form, or null if the person cancelled. A form of several pages
/// comes back as one tall picture, the pages one under another, so it is read and filled as one.
Future<Uint8List?> scanForm({required bool fromGallery}) async {
  if (!fromGallery) {
    final scanner = DocumentScanner(options: DocumentScannerOptions(mode: ScannerMode.full, pageLimit: maxPages));
    try {
      final result = await scanner.scanDocument();
      final paths = result.images ?? const <String>[];
      if (paths.isEmpty) return null;
      final pages = [
        for (final path in paths) await File(path.startsWith('file:') ? Uri.parse(path).toFilePath() : path).readAsBytes(),
      ];
      return pages.length == 1 ? await compute(_shrink, pages.first) : await compute(stackPages, pages);
    } on PlatformException catch (e) {
      if ('${e.message}'.toLowerCase().contains('cancel')) return null;
      debugPrint('Filly scanner unavailable: ${e.code} ${e.message}'); // fall back to the camera
    } finally {
      scanner.close();
    }
  }
  final pick = await ImagePicker().pickImage(source: fromGallery ? ImageSource.gallery : ImageSource.camera, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
  return pick == null ? null : await pick.readAsBytes();
}

/// Pages one under another on white, each 1200 px wide, as one JPEG
Uint8List stackPages(List<Uint8List> pages) {
  const width = 1200;
  final decoded = [
    for (final p in pages)
      if (img.decodeImage(p) case final d?) d.width == width ? d : img.copyResize(d, width: width),
  ];
  if (decoded.isEmpty) return pages.first;
  final out = img.Image(width: width, height: decoded.fold(0, (h, d) => h + d.height));
  img.fill(out, color: img.ColorRgb8(255, 255, 255));
  var y = 0;
  for (final d in decoded) {
    img.compositeImage(out, d, dstY: y);
    y += d.height;
  }
  return img.encodeJpg(out, quality: 85);
}

/// At most 1600 px on the long side: enough to read, quick to send
Uint8List _shrink(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return bytes;
  final long = decoded.width > decoded.height ? decoded.width : decoded.height;
  if (long <= 1600) return bytes;
  final small = decoded.width >= decoded.height ? img.copyResize(decoded, width: 1600) : img.copyResize(decoded, height: 1600);
  return img.encodeJpg(small, quality: 88);
}
