import 'dart:convert';
import 'dart:io';

import 'package:filee_engine/filee_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// What reading a form photo gave.
class PhotoReading {
  final FormSkill form;
  final Set<String> notOnPhoto; // fields whose printed label was not found: asked, listed, not drawn
  final int ms;
  const PhotoReading(this.form, this.notOnPhoto, this.ms);
}

/// Reads a photo of a blank form on the phone. On-device text recognition says where the labels are printed, the
/// ruled lines in the pixels say where the writing goes, and Gemini Nano (AICore), looking at the picture, says what
/// the fields are; code puts them together ([placeFields]). A small slip on a big sheet is cut out first.
Future<PhotoReading> readFormPhoto(String path) async {
  final t = Stopwatch()..start();
  final parts = await readPhotoParts(path);
  final placed = parts.placed;
  final form = FormSkill(
    id: 'photo-${DateTime.now().millisecondsSinceEpoch}',
    title: placed.title,
    image: parts.image,
    fields: placed.fields,
    handSteps: placed.handSteps,
  );
  final problems = Skills.problems(form);
  debugPrint('FILEE_PHOTO ${form.fields.length} fields, not on photo ${parts.notOnPhoto.toList()}, ${t.elapsedMilliseconds} ms'
      '${problems.isEmpty ? '' : ', problems: $problems'}');
  if (problems.isNotEmpty) throw FormatException(problems.join(', '));
  if (kDebugMode) await keepCapture(path, parts);
  return PhotoReading(form, parts.notOnPhoto, t.elapsedMilliseconds);
}

/// Everything one reading produced, for the app, the benches and the debug capture.
class PhotoParts {
  final String image; // the picture that was read (cut out of the photo when the form was small on it)
  final String raw; // Nano's answer
  final Map<String, Object?> ocr;
  final ({Uint8List pixels, int width, int height}) gray;
  final FormSkill read; // Nano's reading, with its own boxes
  final FormSkill placed;
  final Set<String> notOnPhoto;
  const PhotoParts(this.image, this.raw, this.ocr, this.gray, this.read, this.placed, this.notOnPhoto);
}

const _channel = MethodChannel('filee/ocr');

Future<(Map<String, Object?>, ({Uint8List pixels, int width, int height}))> _look(String path) async {
  final ocr = (await _channel.invokeMapMethod<String, Object?>('recognize', {'path': path}))!;
  final g = (await _channel.invokeMapMethod<String, Object?>('gray', {'path': path}))!;
  return (ocr, (pixels: g['pixels'] as Uint8List, width: g['width'] as int, height: g['height'] as int));
}

typedef Scanned = ({
  String image,
  Map<String, Object?> ocr,
  ({Uint8List pixels, int width, int height}) gray,
  OcrPage page,
  PageRules rules
});

/// The photo made into a scan, whatever the scanner screen handed back: a small form cut out of a big sheet, a slanted
/// one straightened, the paper whitened and the empty border trimmed. Nothing here uses the AI model.
Future<Scanned> scanPhoto(String path) async {
  var image = path;
  var (ocr, gray) = await _look(image);
  var page = OcrPage.fromJson(ocr);
  var rules = findRules(gray.pixels, gray.width, gray.height);

  Future<void> become(String next) async {
    if (next == image) return;
    image = next;
    (ocr, gray) = await _look(image);
    page = OcrPage.fromJson(ocr);
    rules = findRules(gray.pixels, gray.width, gray.height);
  }

  Future<void> cut(double mostOfPage) async {
    final box = contentCrop(page, rules, mostOfPage);
    if (box != null) await become((await _channel.invokeMethod<String>('crop', {'path': image, 'box': [box.x, box.y, box.w, box.h]}))!);
  }

  await cut(0.7);
  // cleaned before straightening: the white corners a warp adds would mislead the paper estimate
  await become((await _channel.invokeMethod<String>('clean', {'path': image}))!);
  final level = straighten(gray.pixels, gray.width, gray.height);
  if (level != null) {
    await become((await _channel.invokeMethod<String>(
        'warp', {'path': image, 'corners': level.corners, 'width': level.width, 'height': level.height}))!);
  }
  await cut(0.98); // the table around the page
  debugPrint('FILEE_PHOTO scan: ${gray.width} x ${gray.height}${level == null ? '' : ', straightened'}');
  return (image: image, ocr: ocr, gray: gray, page: page, rules: rules);
}

/// The steps of [readFormPhoto]. [grounded]: Nano is also given the printed text the recognizer read. Off: on the
/// phone (3 slips) it found the branch line both times it was read, against 1 of 3 from the picture alone.
Future<PhotoParts> readPhotoParts(String path,
    {int retries = 1, Duration retryWait = const Duration(seconds: 15), bool grounded = true}) async {
  final scanned = await scanPhoto(path);
  final image = scanned.image, ocr = scanned.ocr, gray = scanned.gray, page = scanned.page, rules = scanned.rules;
  final printed = page.lines.map((l) => l.text).where((t) => t.trim().length > 2).join('\n');
  final prompt = !grounded
      ? readerPrompt
      : '$readerPrompt\n\nThe text printed on this form, read by a text reader (it may contain small mistakes). Take each '
          'field\'s label from it, list only fields that have a label printed here, and list each only once:\n'
          '${printed.length > 2500 ? printed.substring(0, 2500) : printed}';
  Future<Map<String, Object?>?> ask() => const MethodChannel('filee/aicore').invokeMapMethod<String, Object?>('generate', {
        'stage': 'stable',
        'system': 'You read paper forms carefully.',
        'user': prompt,
        'image': image,
        'temperature': 0.0,
        'topK': 1,
        'maxTokens': 4096,
      });
  Map<String, Object?>? nano;
  for (var attempt = 1;; attempt++) {
    try {
      nano = await ask();
      break;
    } on PlatformException catch (e) {
      // AICore limits how often an app may ask (error 9, "out of usage quota"): wait and ask again.
      if (e.code != 'genai_9' || attempt >= retries + 1) rethrow;
      debugPrint('FILEE_PHOTO AICore busy, waiting ${retryWait.inSeconds} s');
      await Future<void>.delayed(retryWait);
    }
  }
  final raw = '${nano?['text'] ?? ''}';
  final FormSkill read;
  try {
    read = formFromReader(parseReaderJson(raw), image: image);
  } on FormatException {
    if (kDebugMode) debugPrint('FILEE_PHOTO unusable answer ${jsonEncode(raw.length > 1500 ? raw.substring(0, 1500) : raw)}');
    rethrow;
  }
  if (kDebugMode) debugPrint('FILEE_PHOTO raw ${jsonEncode(raw.length > 400 ? raw.substring(0, 400) : raw)}');
  final (placed, notOnPhoto) = placeFields(read, page, rules);
  return PhotoParts(image, raw, ocr, gray, read, placed, notOnPhoto);
}

/// Debug builds only: keeps each capture (the photo, what was read, the pixels and the placed boxes) on the phone
/// under Android/data/app.filee.offline/files/capture/, so a bad reading can be looked at on the computer.
Future<void> keepCapture(String photo, PhotoParts parts, {String? folder}) async {
  try {
    final base = await getExternalStorageDirectory();
    if (base == null) return;
    final dir = Directory('${base.path}/${folder ?? 'capture/${DateTime.now().millisecondsSinceEpoch}'}')..createSync(recursive: true);
    await File('${dir.path}/scan.jpg').writeAsBytes(await File(photo).readAsBytes());
    await File('${dir.path}/read.jpg').writeAsBytes(await File(parts.image).readAsBytes());
    await File('${dir.path}/nano.txt').writeAsString(parts.raw);
    await File('${dir.path}/ocr.json').writeAsString(jsonEncode(parts.ocr));
    await File('${dir.path}/gray.pgm').writeAsBytes(
        [...ascii.encode('P5\n${parts.gray.width} ${parts.gray.height}\n255\n'), ...parts.gray.pixels]);
    await File('${dir.path}/placed.json').writeAsString(jsonEncode({
      'fields': [
        for (final f in parts.placed.fields)
          {
            'id': f.id,
            'label': f.label.en,
            'label_hi': f.label.hi,
            'type': f.type,
            'question': f.question.en,
            'asked': f.derive == null,
            'cells': f.cells,
            'drawn': !parts.notOnPhoto.contains(f.id),
            'box': [f.box.x, f.box.y, f.box.w, f.box.h]
          }
      ],
      'by_hand': [for (final h in parts.placed.handSteps) h.label.en],
    }));
    debugPrint('FILEE_PHOTO kept ${dir.path}');
  } catch (e) {
    debugPrint('FILEE_PHOTO keep failed: $e');
  }
}

/// Whether this phone can read a form photo (Gemini Nano through AICore).
Future<bool> canReadPhotos() async {
  if (defaultTargetPlatform != TargetPlatform.android) return false;
  try {
    final s = await const MethodChannel('filee/aicore').invokeMapMethod<String, Object?>('status', {'stage': 'stable'});
    return s?['status'] == 'available';
  } catch (_) {
    return false;
  }
}
