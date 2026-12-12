// Filly: the assistant that helps you fill any form, by talking.
import 'package:flutter/material.dart';
import 'talk_screen.dart';
import 'splash.dart';
import 'theme.dart';

void main() => runApp(const FillyyyApp());

class FillyyyApp extends StatelessWidget {
  const FillyyyApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Filly',
        debugShowCheckedModeBanner: false,
        theme: fillyTheme(),
        home: const Splash(next: TalkScreen()),
      );
}
