// A short, calm splash: the tile settles, the form-bubble rises, its lines write in, the voice
// wave breathes once, then everything fades into the app. About 1.9 seconds; tap to skip.
import 'package:material_ui/material_ui.dart';
import 'logo.dart';

class Splash extends StatefulWidget {
  final Widget next;
  const Splash({super.key, required this.next});
  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900))..forward().whenComplete(_go);
  bool gone = false;

  double _part(double from, double to, [Curve curve = Curves.easeOutCubic]) =>
      curve.transform(((c.value - from) / (to - from)).clamp(0.0, 1.0));

  void _go() {
    if (gone || !mounted) return;
    gone = true;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 450),
      pageBuilder: (_, __, ___) => widget.next,
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: CurvedAnimation(parent: a, curve: Curves.easeOut), child: child),
    ));
  }

  @override
  void dispose() { c.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: _go,
        child: Scaffold(
          backgroundColor: Colors.white,
          body: Center(
            child: AnimatedBuilder(
              animation: c,
              builder: (_, __) => SizedBox(
                width: 132,
                height: 132,
                child: CustomPaint(
                  painter: LogoPainter(
                    tile: _part(0.0, 0.32),
                    bubble: _part(0.16, 0.48),
                    lines: _part(0.40, 0.66, Curves.easeInOut),
                    wave: _part(0.58, 0.95, Curves.linear),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
