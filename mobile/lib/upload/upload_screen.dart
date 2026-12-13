import 'dart:async';
import 'dart:io';

import 'package:filee_engine/filee_engine.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../theme/aurora.dart';
import '../theme/logo.dart';
import '../ui_text.dart';
import 'photo_reader.dart';

/// A new form from a photo: the phone's document scanner takes the picture (finds the page edges, straightens and
/// crops it; or picks one from the gallery), then the form is read on the phone and the fields found are shown
/// before filling starts. Blank forms only: the photo stays on the phone.
class UploadScreen extends StatefulWidget {
  final FileeState state;
  const UploadScreen({super.key, required this.state});

  @override
  State<UploadScreen> createState() => _UploadScreenState();
}

enum _Step { intro, scanning, reading, found, failed, unsupported }

class _UploadScreenState extends State<UploadScreen> {
  _Step step = _Step.intro;
  String? photo;
  PhotoReading? reading;
  String? error;
  int seconds = 0;
  Timer? _timer;

  Lang get lang => widget.state.lang;
  String ui(String k) => UiText.get(k, lang);

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    if (!await canReadPhotos() && mounted) setState(() => step = _Step.unsupported);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      step = _Step.scanning;
      error = null;
    });
    try {
      final scanner = DocumentScanner(options: DocumentScannerOptions(mode: ScannerMode.full, pageLimit: 1, isGalleryImport: true));
      final result = await scanner.scanDocument();
      await scanner.close();
      final path = result.images?.firstOrNull;
      if (path == null) {
        if (mounted) Navigator.of(context).pop(); // the user backed out of the scanner
        return;
      }
      await _read(path);
    } catch (e) {
      // The scanner says "Operation cancelled" when the user backs out.
      if ('$e'.toLowerCase().contains('cancel')) {
        if (mounted) Navigator.of(context).pop();
        return;
      }
      _fail('$e');
    }
  }

  Future<void> _read(String path) async {
    setState(() {
      photo = path;
      step = _Step.reading;
      seconds = 0;
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() => seconds++));
    try {
      final r = await readFormPhoto(path);
      if (!mounted) return;
      setState(() {
        reading = r;
        photo = r.form.image; // from here on, the scan made from the photo is shown
        step = _Step.found;
      });
    } catch (e) {
      _fail('$e');
    } finally {
      _timer?.cancel();
    }
  }

  void _fail(String e) {
    debugPrint('FILEE_PHOTO failed: $e');
    if (!mounted) return;
    setState(() {
      error = e;
      step = _Step.failed;
    });
  }

  Future<void> _fill() async {
    final r = reading!;
    await widget.state.openPhotoForm(r.form, r.form.image, r.notOnPhoto);
    if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Row(children: [FillyLogo(size: 32), SizedBox(width: 10), Text('Filly')])),
      body: SafeArea(
        child: switch (step) {
          _Step.intro => _intro(),
          _Step.scanning => const Center(child: CircularProgressIndicator()),
          _Step.unsupported => _message(ui('photoUnsupported')),
          _Step.failed => ListView(padding: const EdgeInsets.all(16), children: [
              if (photo != null) _picture(),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: dangerSoft, borderRadius: BorderRadius.circular(20)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(ui('$error'.contains('genai_9') ? 'photoBusy' : 'photoFailed'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: danger)),
                  const SizedBox(height: 4),
                  Text(ui('photoTips'), style: const TextStyle(color: danger)),
                ]),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(onPressed: _start, icon: const Icon(Icons.photo_camera_outlined), label: Text(ui('photoAgain'))),
            ]),
          _Step.reading => ListView(padding: const EdgeInsets.all(16), children: [
              if (photo != null) Stack(children: [_picture(), const Positioned.fill(child: ScanLine())]),
              const SizedBox(height: 16),
              AuroraBorder(
                radius: BorderRadius.circular(24),
                padding: const EdgeInsets.all(16),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const SparkAvatar(),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(ui('readingTitle'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(ui('photoReading').replaceAll('{s}', '$seconds'), style: const TextStyle(fontSize: 14, color: muted)),
                      const SizedBox(height: 10),
                      const LinearProgressIndicator(),
                    ]),
                  ),
                ]),
              ),
            ]),
          _Step.found => _found(),
        },
      ),
    );
  }

  Widget _intro() => ListView(padding: const EdgeInsets.all(16), children: [
        BotBubble(child: Text(ui('photoAdd'))),
        const SizedBox(height: 6),
        Text(ui('showForm'), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
        const SizedBox(height: 14),
        for (final (i, tip) in ['tipFlat', 'tipLight', 'tipCorners', 'tipStill'].indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CircleAvatar(radius: 13, backgroundColor: lilac, child: Text('${i + 1}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: lilacInk))),
              const SizedBox(width: 10),
              Expanded(child: Text(ui(tip), style: const TextStyle(fontSize: 16, height: 1.3))),
            ]),
          ),
        const SizedBox(height: 14),
        FilledButton.icon(key: const Key('take-photo'), onPressed: _start, icon: const Icon(Icons.photo_camera_outlined), label: Text(ui('takePhoto'))),
      ]);

  Widget _message(String text) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(text, textAlign: TextAlign.center)));

  Widget _picture() => Container(
        constraints: const BoxConstraints(maxHeight: 300),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: mint, borderRadius: BorderRadius.circular(18)),
        child: Image.file(File(photo!), fit: BoxFit.contain),
      );

  Widget _found() {
    final r = reading!;
    return ListView(padding: const EdgeInsets.all(16), children: [
      _picture(),
      const SizedBox(height: 12),
      Text(r.form.title.get(lang), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
      Text(ui('photoFound').replaceAll('{n}', '${r.form.fields.length}'), style: const TextStyle(color: muted)),
      const SizedBox(height: 10),
      for (var i = 0; i < r.form.fields.length; i++)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(radius: 13, backgroundColor: lilac, child: Text('${i + 1}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: lilacInk))),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.form.fields[i].label.get(lang), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                if (r.notOnPhoto.contains(r.form.fields[i].id)) Text(ui('photoListOnly'), style: const TextStyle(fontSize: 13, color: peachInk)),
              ]),
            ),
          ]),
        ),
      const SizedBox(height: 8),
      Text(ui('photoCheck'), style: const TextStyle(fontSize: 13, color: muted)),
      const SizedBox(height: 16),
      FilledButton(onPressed: _fill, child: Text(ui('photoStart'))),
      const SizedBox(height: 8),
      OutlinedButton.icon(onPressed: _start, icon: const Icon(Icons.photo_camera_outlined), label: Text(ui('photoAgain'))),
    ]);
  }
}
