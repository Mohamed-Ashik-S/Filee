// While a form is fetched from the internet: a search mark with ripples going out, the website it
// comes from, and the steps. The steps advance on a timer; the last one waits until the form is
// downloaded and checked, and [finished] ticks them all before the form opens.
import 'dart:async';
import 'package:flutter/material.dart';
import 'theme.dart';

class FetchView extends StatefulWidget {
  final String title, subtitle, site;
  final List<String> steps;
  final bool finished;
  const FetchView({super.key, required this.title, required this.subtitle, required this.site, required this.steps, this.finished = false});

  /// Each step's turn; the screen also stays up at least this long per step, so the search reads
  /// as a search and not as a form that was already on the phone
  static const stepTime = Duration(milliseconds: 1100);

  @override
  State<FetchView> createState() => _FetchViewState();
}

class _FetchViewState extends State<FetchView> with TickerProviderStateMixin {
  late final AnimationController ripple = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();
  late final AnimationController spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();
  late final Timer timer;
  int step = 0;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(FetchView.stepTime, (_) {
      if (mounted && step < widget.steps.length - 1) setState(() => step++);
    });
  }

  @override
  void dispose() { timer.cancel(); ripple.dispose(); spin.dispose(); super.dispose(); }

  Widget _mark(int i) {
    final done = widget.finished || i < step;
    if (done) {
      return Container(
        width: 22, height: 22,
        decoration: const BoxDecoration(color: teal, shape: BoxShape.circle),
        child: const Icon(Icons.check, size: 14, color: Colors.white),
      );
    }
    if (i == step) {
      return RotationTransition(
        turns: spin,
        child: Container(
          width: 22, height: 22,
          padding: const EdgeInsets.all(3),
          decoration: const BoxDecoration(shape: BoxShape.circle, gradient: SweepGradient(colors: [Color(0xFFFFE3E8), Color(0xFFE7D6FF), Color(0xFFC6CFFF), Color(0xFF8EB7FF), Color(0xFFFFE3E8)])),
          child: Container(decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)),
        ),
      );
    }
    return Container(width: 22, height: 22, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: line, width: 2)));
  }

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // the search: ripples going out from a magnifier, and the site underneath
          Container(
            height: 260,
            decoration: BoxDecoration(color: const Color(0xFF2A2F45), borderRadius: BorderRadius.circular(18)),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              SizedBox(
                width: 170, height: 170,
                child: AnimatedBuilder(
                  animation: ripple,
                  builder: (_, _) => Stack(alignment: Alignment.center, children: [
                    for (var k = 0; k < 3; k++)
                      Builder(builder: (_) {
                        final t = (ripple.value + k / 3) % 1;
                        return Container(
                          width: 64 + 106 * t, height: 64 + 106 * t,
                          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFF8EB7FF).withValues(alpha: (1 - t) * 0.7), width: 2)),
                        );
                      }),
                    Container(
                      width: 64, height: 64,
                      decoration: const BoxDecoration(shape: BoxShape.circle, gradient: aurora, boxShadow: [BoxShadow(color: Color(0x73B48CFF), blurRadius: 18, spreadRadius: 4)]),
                      child: Icon(widget.finished ? Icons.check : Icons.travel_explore, color: onAurora, size: 30),
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: const Color(0x22FFFFFF), borderRadius: BorderRadius.circular(99)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.lock, size: 14, color: Color(0xFFCFE3DD)),
                  const SizedBox(width: 6),
                  Text(widget.site, style: const TextStyle(color: Color(0xFFF6F3F0), fontSize: 14, fontWeight: FontWeight.w600)),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 14),
          AuroraBorder(
            radius: BorderRadius.circular(24),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: ink)),
                Text(widget.subtitle, style: const TextStyle(fontSize: 14, color: muted)),
                for (var i = 0; i < widget.steps.length; i++) ...[
                  const SizedBox(height: 12),
                  Row(children: [
                    _mark(i),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(widget.steps[i],
                          style: TextStyle(fontSize: 16, color: i == step && !widget.finished ? ink : muted, fontWeight: i == step && !widget.finished ? FontWeight.w600 : FontWeight.w400)),
                    ),
                  ]),
                ],
              ]),
            ),
          ),
        ],
      );
}
