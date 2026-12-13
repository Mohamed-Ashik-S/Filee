// The look of the app: "soft bento tiles with an aurora gradient" (design I). Teal is for actions, the aurora
// gradient marks the assistant (its bubbles, the mic, the box it listens in).
import 'package:material_ui/material_ui.dart';

const teal = Color(0xFF2F7D70);
const ink = Color(0xFF1E1E24);
const muted = Color(0xFF62626C);
const line = Color(0xFFECE6E0);
const soft = Color(0xFFF6F3F0);
const mint = Color(0xFFE3F2EE);
const mintStrong = Color(0xFF7FBFB0);
const peach = Color(0xFFFCEBDD);
const peachInk = Color(0xFF9A4C20);
const lilac = Color(0xFFECE7F7);
const lilacInk = Color(0xFF6B55B8);
const danger = Color(0xFFB42318);
const dangerSoft = Color(0xFFFDECEA);
const auroraInk = Color(0xFF2A2440);

const aurora = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFFFFE3E8), Color(0xFFE7D6FF), Color(0xFFC6CFFF), Color(0xFF8EB7FF)],
  stops: [0, 0.38, 0.68, 1],
);

ThemeData auroraTheme() {
  const scheme = ColorScheme.light(
    primary: teal,
    onPrimary: Colors.white,
    primaryContainer: mint,
    onPrimaryContainer: ink,
    secondary: lilacInk,
    onSecondary: Colors.white,
    secondaryContainer: lilac,
    onSecondaryContainer: ink,
    error: danger,
    onError: Colors.white,
    surface: Colors.white,
    onSurface: ink,
    onSurfaceVariant: muted,
    outline: line,
    outlineVariant: line,
    surfaceContainerHighest: soft,
  );
  const rounded = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(16)));
  const buttonText = TextStyle(fontFamily: 'Outfit', fontSize: 17, fontWeight: FontWeight.w700);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: 'Outfit',
    scaffoldBackgroundColor: Colors.white,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      foregroundColor: ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: 0,
      shape: Border(bottom: BorderSide(color: line)),
      titleTextStyle: TextStyle(fontFamily: 'Outfit', fontSize: 21, fontWeight: FontWeight.w700, letterSpacing: -0.5, color: ink),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(64, 56), shape: rounded, textStyle: buttonText),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 56), shape: rounded, foregroundColor: ink, side: const BorderSide(color: line, width: 1.5), textStyle: buttonText),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: teal, textStyle: const TextStyle(fontFamily: 'Outfit', fontSize: 15, fontWeight: FontWeight.w600))),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: teal, linearTrackColor: line),
    dividerTheme: const DividerThemeData(color: line, space: 1),
  );
}

/// White box with the aurora gradient as its border.
class AuroraBorder extends StatelessWidget {
  final Widget child;
  final BorderRadius radius;
  final EdgeInsetsGeometry padding;
  final bool on; // off: a plain thin border
  const AuroraBorder({super.key, required this.child, this.radius = const BorderRadius.all(Radius.circular(20)), this.padding = EdgeInsets.zero, this.on = true});

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.all(on ? 2 : 1.5),
        decoration: BoxDecoration(borderRadius: radius, gradient: on ? aurora : null, color: on ? null : line),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(color: Colors.white, borderRadius: radius.subtract(const BorderRadius.all(Radius.circular(2))).resolve(TextDirection.ltr)),
          child: child,
        ),
      );
}

/// The small teal square with a page on it.
class FileeLogo extends StatelessWidget {
  final double size;
  const FileeLogo({super.key, this.size = 44});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: teal, borderRadius: BorderRadius.circular(size * 0.29)),
          child: Icon(Icons.description_outlined, color: Colors.white, size: size * 0.56),
        ),
      );
}

/// The assistant's round aurora avatar.
class SparkAvatar extends StatelessWidget {
  const SparkAvatar({super.key});

  @override
  Widget build(BuildContext context) => const ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(shape: BoxShape.circle, gradient: aurora),
          child: SizedBox(width: 30, height: 30, child: Icon(Icons.auto_awesome, size: 17, color: auroraInk)),
        ),
      );
}

/// What the assistant says.
class BotBubble extends StatelessWidget {
  final Widget child;
  const BotBubble({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12, right: 28),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          const SparkAvatar(),
          const SizedBox(width: 8),
          Flexible(
            child: AuroraBorder(
              radius: const BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(20), bottomRight: Radius.circular(20), bottomLeft: Radius.circular(6)),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: child,
            ),
          ),
        ]),
      );
}

/// What the person said or typed.
class UserBubble extends StatelessWidget {
  final String text;
  const UserBubble(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12, left: 56),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: const BoxDecoration(
            color: mint,
            borderRadius: BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(20), bottomLeft: Radius.circular(20), bottomRight: Radius.circular(6)),
          ),
          child: Text(text, style: const TextStyle(fontSize: 17)),
        ),
      );
}

/// A soft coloured tile.
class BentoTile extends StatelessWidget {
  final Color color;
  final Widget child;
  final VoidCallback? onTap;
  const BentoTile({super.key, required this.color, required this.child, this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: color,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.all(14), child: child)),
      );
}

/// Sound bars. They move only while [moving] (listening); else they stand still.
class SoundBars extends StatefulWidget {
  final bool moving;
  final List<double> heights;
  final double width, gap;
  final Color? color; // null: aurora
  const SoundBars({super.key, this.moving = false, this.heights = const [10, 18, 12, 20, 9], this.width = 3, this.gap = 3, this.color});

  @override
  State<SoundBars> createState() => _SoundBarsState();
}

class _SoundBarsState extends State<SoundBars> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 1));

  @override
  void initState() {
    super.initState();
    if (widget.moving) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(SoundBars old) {
    super.didUpdateWidget(old);
    if (widget.moving && !_c.isAnimating) _c.repeat(reverse: true);
    if (!widget.moving) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = !widget.moving || MediaQuery.of(context).disableAnimations;
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (i, h) in widget.heights.indexed)
            Container(
              width: widget.width,
              height: still ? h : h * (0.35 + 0.65 * ((_c.value + i * 0.23) % 1)),
              margin: EdgeInsets.symmetric(horizontal: widget.gap / 2),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(widget.width), color: widget.color, gradient: widget.color == null ? aurora : null),
            ),
        ]),
      ),
    );
  }
}

/// An aurora line sweeping down the picture while it is read.
class ScanLine extends StatefulWidget {
  const ScanLine({super.key});

  @override
  State<ScanLine> createState() => _ScanLineState();
}

class _ScanLineState extends State<ScanLine> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return const SizedBox.shrink();
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) => Align(alignment: Alignment(0, _c.value * 1.8 - 0.9), child: child),
        child: Container(
          height: 4,
          decoration: BoxDecoration(
            gradient: aurora,
            borderRadius: BorderRadius.circular(4),
            boxShadow: const [BoxShadow(color: Color(0x738B5CF6), blurRadius: 18, spreadRadius: 4)],
          ),
        ),
      ),
    );
  }
}
