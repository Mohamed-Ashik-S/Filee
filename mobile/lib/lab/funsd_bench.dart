// Form-reading bench on FUNSD (Jaume et al. 2019): real scanned forms with every label and answer boxed by hand.
// The written answers are painted white, so each scan becomes a blank form whose answer boxes we know; then the
// app's own reader (Gemini Nano + text recognition + placement) reads it and is scored like the library forms.
// The data is research-only and is not in the repo: the computer copies it to files/funsd (see handoff).

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:filee_engine/filee_engine.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../upload/photo_reader.dart';
import 'agent_bench.dart' show resultsDir;

Future<Directory> funsdDir() async => Directory('${(await getApplicationSupportDirectory()).path}/funsd');

class FunsdBench extends ChangeNotifier {
  bool running = false;
  String status = '';
  final rows = <Map<String, Object?>>[];

  Future<void> run() async {
    if (running) return;
    running = true;
    rows.clear();
    notifyListeners();
    final dir = await funsdDir();
    final files = dir.existsSync() ? (dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList()..sort((a, b) => a.path.compareTo(b.path))) : <File>[];
    final tmp = await getTemporaryDirectory();
    var total = 0, nanoFound = 0, nanoPlaced = 0, found = 0, placed = 0, extra = 0;
    final ms = <int>[];
    for (final f in files) {
      final m = jsonDecode(f.readAsStringSync()) as Map;
      final id = m['id'] as String;
      final png = File('${dir.path}/$id.png');
      final codec = await ui.instantiateImageCodec(png.readAsBytesSync());
      final img = (await codec.getNextFrame()).image;
      final w = img.width.toDouble(), h = img.height.toDouble();
      // Blank form: the written answers painted white.
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec)..drawImage(img, Offset.zero, Paint());
      for (final b in (m['white'] as List)) {
        final [l, t, r, bo] = [for (final n in b as List) (n as num).toDouble()];
        canvas.drawRect(Rect.fromLTRB(l - 2, t - 2, r + 2, bo + 2), Paint()..color = Colors.white);
      }
      final blank = await rec.endRecording().toImage(img.width, img.height);
      final bytes = (await blank.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      final path = '${tmp.path}/blank-$id.png';
      File(path).writeAsBytesSync(bytes);
      var i = 0;
      final truth = FormSkill(id: id, title: const Bilingual('FUNSD'), image: path, fields: [
        for (final fl in (m['fields'] as List))
          () {
            final [l, t, r, bo] = [for (final n in fl['box'] as List) (n as num).toDouble()];
            final label = '${fl['label']}';
            return SkillField(id: 'f${i++}', type: 'text', label: Bilingual(label, label), box: FormBox(l / w, t / h, (r - l) / w, (bo - t) / h));
          }(),
      ]);
      status = '${rows.length + 1}/${files.length}: $id';
      notifyListeners();
      final t = Stopwatch()..start();
      try {
        final parts = await readPhotoParts(path, retries: 4, retryWait: const Duration(seconds: 60));
        final (read, place, notOnPhoto) = (parts.read, parts.placed, parts.notOnPhoto);
        final a = scoreFormRead(truth, read), b = scoreFormRead(truth, place);
        ms.add(t.elapsedMilliseconds);
        total += b.total;
        nanoFound += a.found;
        nanoPlaced += a.placed;
        found += b.found;
        placed += b.placed;
        extra += b.extra;
        rows.add({'id': id, 'ms': t.elapsedMilliseconds, 'nano': a.toJson(), 'placed': b.toJson(), 'not_on_photo': notOnPhoto.length,
          'read': [for (final x in place.fields) {'label': x.label.en, 'type': x.type, 'box': [x.box.x, x.box.y, x.box.w, x.box.h]}]});
        debugPrint('FILEE_FUNSD $id ${t.elapsedMilliseconds}ms nano: $a | placed: $b');
      } catch (e) {
        total += truth.fields.length;
        rows.add({'id': id, 'ms': t.elapsedMilliseconds, 'error': '$e', 'total': truth.fields.length});
        debugPrint('FILEE_FUNSD $id failed: $e');
      }
      notifyListeners();
      await Future<void>.delayed(const Duration(seconds: 20)); // stay under AICore's usage quota
    }
    ms.sort();
    final summary = {
      'forms': files.length,
      'fields': total,
      'nano_found': nanoFound,
      'nano_placed': nanoPlaced,
      'found': found,
      'placed': placed,
      'extra': extra,
      'median_ms': ms.isEmpty ? 0 : ms[ms.length ~/ 2],
      'failed': rows.where((r) => r['error'] != null).length,
    };
    final out = File('${(await resultsDir()).path}/funsd-${DateTime.now().millisecondsSinceEpoch}.json');
    await out.writeAsString(const JsonEncoder.withIndent('  ').convert({'summary': summary, 'forms': rows}));
    status = 'Fields found $found/$total, placed $placed/$total (Nano alone placed $nanoPlaced), extra $extra, median ${summary['median_ms']} ms';
    debugPrint('FILEE_FUNSD Done $status ${out.path}');
    running = false;
    notifyListeners();
  }
}
