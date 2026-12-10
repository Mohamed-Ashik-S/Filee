import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'screens/fill_screen.dart';
import 'screens/home_screen.dart';
import 'voice.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(FileeApp(state: FileeState()..load()));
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
          if (s.session == null || s.turn == null) return HomeScreen(state: s);
          return FillScreen(state: s, voice: voice);
        },
      ),
    );
  }
}
