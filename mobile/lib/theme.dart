// The look: Soft Bento (white screens, pastel tiles, teal buttons) with the Aurora gradient on the
// AI parts only (the mic, Filly's bubbles and avatar, the input and panel edges).
import 'package:flutter/material.dart';

const teal = Color(0xFF2F7D70);
const ink = Color(0xFF1E1E24);
const muted = Color(0xFF62626C);
const line = Color(0xFFECE6E0);
const surface = Color(0xFFF6F3F0);
const mint = Color(0xFFE3F2EE);
const peach = Color(0xFFFCEBDD);
const lavender = Color(0xFFECE7F7);
const onAurora = Color(0xFF2A2440);
const amber = Color(0xFFF59E0B);
const green = teal;
const aurora = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFFFFE3E8), Color(0xFFE7D6FF), Color(0xFFC6CFFF), Color(0xFF8EB7FF)],
  stops: [0, 0.38, 0.68, 1],
);

ThemeData fillyTheme() {
  const button = TextStyle(fontFamily: 'Outfit', fontSize: 16.5, fontWeight: FontWeight.w700);
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Outfit',
    scaffoldBackgroundColor: Colors.white,
    colorScheme: ColorScheme.fromSeed(seedColor: teal, primary: teal, surface: Colors.white, onSurface: ink, secondaryContainer: lavender, onSecondaryContainer: ink),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(0, 52), shape: shape, textStyle: button)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52), shape: shape, textStyle: button, foregroundColor: ink, side: const BorderSide(color: line, width: 1.5))),
    popupMenuTheme: const PopupMenuThemeData(color: Colors.white, surfaceTintColor: Colors.transparent),
    dialogTheme: const DialogThemeData(backgroundColor: Colors.white, surfaceTintColor: Colors.transparent),
  );
}

/// A thin aurora edge around its child, for the parts where the AI is
class AuroraBorder extends StatelessWidget {
  final Widget child;
  final BorderRadius radius;
  final double width;
  const AuroraBorder({super.key, required this.child, required this.radius, this.width = 2});
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.all(width),
        decoration: BoxDecoration(gradient: aurora, borderRadius: radius),
        child: Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: radius.subtract(BorderRadius.circular(width)).resolve(TextDirection.ltr)),
          child: child,
        ),
      );
}
