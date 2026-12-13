import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'lab/lab_screen.dart';
import 'lab/ocr_dump.dart';
import 'lab/pdf_check.dart';
import 'lab/hindi_bench.dart';
import 'lab/reread_bench.dart';
import 'lab/scan_bench.dart';
import 'lab/speech_lab.dart';
import 'screens/fill_screen.dart';
import 'screens/home_screen.dart';
import 'theme/aurora.dart';
import 'theme/splash.dart';
import 'voice.dart';

const _bench = String.fromEnvironment('FILEE_BENCH');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final state = FileeState()..load();
  state.findAgent(); // Gemini Nano through AICore if this phone has it; the guided flow works meanwhile
  if (_bench == 'pdf') {
    // FILEE_BENCH=pdf: export every form with sample answers once the pictures are in (lab check)
    Future<void>.delayed(const Duration(seconds: 3), () => runPdfCheck(state.forms, state.images));
  }
  // FILEE_BENCH=ocrdump: run the phone's text reader over files/ocrtest (lab comparison of OCR readers)
  // FILEE_BENCH=reread: read the kept captures again with the current code, and draw sample answers on them
  if (_bench == 'reread') Future<void>.delayed(const Duration(seconds: 2), runReread);
  // FILEE_BENCH=hindi: how well Nano writes English answers in Hindi
  if (_bench == 'hindi') Future<void>.delayed(const Duration(seconds: 2), runHindiBench);
  // FILEE_BENCH=scan: clean up the kept captures into scans (no AI model)
  if (_bench == 'scan') Future<void>.delayed(const Duration(seconds: 2), runScanCheck);
  if (_bench == 'ocrdump') Future<void>.delayed(const Duration(seconds: 2), runOcrDump);
  runApp(FileeApp(state: state));
}

class FileeApp extends StatefulWidget {
  final FileeState state;
  final Voice? voice;
  const FileeApp({super.key, required this.state, this.voice});

  @override
  State<FileeApp> createState() => _FileeAppState();
}

class _FileeAppState extends State<FileeApp> {
  late final Voice voice = widget.voice ?? Voice();

  @override
  void dispose() {
    voice.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Filly',
      debugShowCheckedModeBanner: false,
      theme: auroraTheme(),
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(value: SystemUiOverlayStyle.dark, child: child!),
      home: _opening(ListenableBuilder(
        listenable: widget.state,
        builder: (context, _) {
          final s = widget.state;
          // flutter run --dart-define=FILEE_BENCH=<model file name or "first">: open the lab and run the bench at once.
          // FILEE_BENCH=speech: the speech lab, running every engine on the saved recordings.
          if (_bench == 'speech') return const SpeechLabScreen(autoRun: true);
          if (_bench.isNotEmpty && _bench != 'pdf' && _bench != 'ocrdump' && _bench != 'reread' && _bench != 'hindi' && _bench != 'scan' && s.loaded) return LabScreen(forms: s.forms, autoRun: _bench);
          if (s.session == null || s.turn == null) return HomeScreen(state: s);
          return FillScreen(state: s, voice: voice);
        },
      )),
    );
  }

  /// The logo draws itself, then the app fades in. Lab benches start at once.
  Widget _opening(Widget app) => _bench.isEmpty ? Splash(next: app) : app;
}
