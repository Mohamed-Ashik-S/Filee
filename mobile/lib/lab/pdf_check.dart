// Lab check for PDF export: fills every form with sample answers and exports it, in English and Hindi, into the
// bench folder, so the computer can pull the files and look at them (FILEE_BENCH=pdf).

import 'dart:io';
import 'dart:ui' as ui;

import 'package:filee_engine/filee_engine.dart';
import 'package:flutter/foundation.dart';

import '../export/form_pdf.dart';
import 'agent_bench.dart' show resultsDir;

const _sample = {
  'name': 'SUNITA DEVI',
  'text': 'IMPHAL',
  'number': '25000',
  'date': '14/03/1958',
  'phone': '9840123456',
  'aadhaar': '234123412346',
  'pincode': '795001',
  'email': 'sunita@example.com',
  'ifsc': 'SBIN0001234',
  'pan': 'ABCDE1234F',
};

Future<void> runPdfCheck(List<FormSkill> forms, Map<String, ui.Image> images) async {
  final out = await resultsDir();
  for (final form in forms) {
    final values = <String, String>{
      for (final f in form.fields)
        if (f.type == 'choice' && f.options.isNotEmpty) f.id: f.options.first.en else if (_sample[f.type] != null) f.id: _sample[f.type]!,
    };
    for (final lang in Lang.values) {
      final t = Stopwatch()..start();
      final file = await exportFormPdf(
        form: form,
        image: images[form.id],
        values: values,
        later: form.fields.where((f) => !values.containsKey(f.id)).take(2).toList(),
        lang: lang,
      );
      final dest = '${out.path}/pdf-${form.id}-${lang.name}.pdf';
      await File(dest).writeAsBytes(await file.readAsBytes()); // a copy keeps private file modes; adb could not read it
      debugPrint('FILEE_PDF $dest ${(file.lengthSync() / 1024).round()} KB ${t.elapsedMilliseconds} ms');
    }
  }
  debugPrint('FILEE_PDF Done');
}
