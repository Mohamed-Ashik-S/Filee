// Reread (lab): reads the captures kept on the phone again with the current code, with and without the printed text
// given to Nano, and draws sample answers on each result, so a change can be judged on the same scans.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:filee_engine/filee_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';

import '../upload/photo_reader.dart';
import '../widgets/form_preview.dart';

const _sample = {'name': 'MOHAMED ASHIK', 'text': 'IMPHAL', 'number': '25000', 'date': '12/12/2026', 'phone': '9840123456'};

/// Captures to read again (all when empty): --dart-define=FILEE_ONLY=ID,ID. Nano allows only a few reads in a row.
const _only = String.fromEnvironment('FILEE_ONLY');

Future<void> runReread() async {
  final base = (await getExternalStorageDirectory())!;
  final captures = Directory('${base.path}/capture').listSync().whereType<Directory>().toList()..sort((a, b) => a.path.compareTo(b.path));
  final tmp = await getTemporaryDirectory();
  for (final c in captures) {
    final id = c.path.split('/').last;
    if (_only.isNotEmpty && !_only.split(',').contains(id)) continue;
    for (final grounded in [true]) {
      final name = '$id-${grounded ? 'text' : 'image'}';
      try {
        final photo = File('${tmp.path}/$name.jpg')..writeAsBytesSync(File('${c.path}/scan.jpg').readAsBytesSync());
        final t = Stopwatch()..start();
        final parts = await readPhotoParts(photo.path, grounded: grounded, retries: 4, retryWait: const Duration(seconds: 45));
        final ms = t.elapsedMilliseconds;
        await keepCapture(photo.path, parts, folder: 'reread/$name');
        final values = <String, String>{};
        for (final f in parts.placed.fields) {
          final d = f.derive;
          final v = d == null
              ? (f.label.en.toLowerCase().contains('account') ? '1239448229358' : _sample[f.type])
              : (d.kind == 'today' ? todayDdMmYyyy(DateTime.now()) : amountInWords('25000', bare: d.bare, rupees: d.rupees));
          if (v != null && !parts.notOnPhoto.contains(f.id)) values[f.id] = v;
        }
        final codec = await ui.instantiateImageCodec(await File(parts.image).readAsBytes());
        final img = (await codec.getNextFrame()).image;
        final rec = ui.PictureRecorder();
        final size = Size(img.width.toDouble(), img.height.toDouble());
        FormPainter(img, layoutAnswers(parts.placed, values), null).paint(Canvas(rec), size);
        final png = await (await rec.endRecording().toImage(img.width, img.height)).toByteData(format: ui.ImageByteFormat.png);
        await File('${base.path}/reread/$name/filled.png').writeAsBytes(png!.buffer.asUint8List());
        debugPrint('FILEE_REREAD $name ${ms}ms asked ${parts.placed.askable.map((f) => f.id).toList()}');
      } catch (e) {
        debugPrint('FILEE_REREAD $name failed: $e');
      }
    }
  }
  debugPrint('FILEE_REREAD done');
}
