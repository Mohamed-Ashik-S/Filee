// Fillyyy: the assistant that helps you fill any form, by talking.
import 'package:flutter/material.dart';
import 'talk_screen.dart';

void main() => runApp(const FillyyyApp());

class FillyyyApp extends StatelessWidget {
  const FillyyyApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Fillyyy',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: indigo, primary: indigo),
          useMaterial3: true,
          filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(0, 50), textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
          outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50), textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
        ),
        home: const TalkScreen(),
      );
}
