import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'lab/lab_screen.dart';
import 'lab/pdf_check.dart';
import 'lab/speech_lab.dart';
import 'screens/fill_screen.dart';
import 'screens/home_screen.dart';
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
      title: 'Filee',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3949AB), secondary: const Color(0xFF00897B)),
        useMaterial3: true,
      ),
      home: ListenableBuilder(
        listenable: widget.state,
        builder: (context, _) {
          final s = widget.state;
          // flutter run --dart-define=FILEE_BENCH=<model file name or "first">: open the lab and run the bench at once.
          // FILEE_BENCH=speech: the speech lab, running every engine on the saved recordings.
          if (_bench == 'speech') return const SpeechLabScreen(autoRun: true);
          if (_bench.isNotEmpty && _bench != 'pdf' && s.loaded) return LabScreen(forms: s.forms, autoRun: _bench);
          if (s.session == null || s.turn == null) return HomeScreen(state: s);
          return FillScreen(state: s, voice: voice);
        },
      ),
    );
  }
}
