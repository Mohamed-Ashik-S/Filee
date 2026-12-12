// Getting a clean picture of the form: Google's document scanner shows the page borders live,
// takes the photo, and straightens and crops it. If it is not available, the normal camera is used.
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

/// Returns the JPEG of the scanned form, or null if the person cancelled.
Future<Uint8List?> scanForm({required bool fromGallery}) async {
  if (!fromGallery) {
    final scanner = DocumentScanner(options: DocumentScannerOptions(mode: ScannerMode.full, pageLimit: 1));
    try {
      final result = await scanner.scanDocument();
      final path = result.images?.firstOrNull;
      if (path == null) return null;
      final file = File(path.startsWith('file:') ? Uri.parse(path).toFilePath() : path);
      return await compute(_shrink, await file.readAsBytes());
    } on PlatformException catch (e) {
      if ('${e.message}'.toLowerCase().contains('cancel')) return null;
      debugPrint('Fillyyy scanner unavailable: ${e.code} ${e.message}'); // fall back to the camera
    } finally {
      scanner.close();
    }
  }
  final pick = await ImagePicker().pickImage(source: fromGallery ? ImageSource.gallery : ImageSource.camera, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
  return pick == null ? null : await pick.readAsBytes();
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
