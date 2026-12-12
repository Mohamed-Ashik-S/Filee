// While the photo is being read (design I6): the photo itself with a soft aurora scan line moving
// over it, and a card with the steps. The reader gives no progress, so the steps advance on a timer
// matched to its usual pace; the last one waits until the form is actually back.
import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'theme.dart';

class ReadingView extends StatefulWidget {
  final Uint8List photo;
  final String title, subtitle;
  final List<String> steps; // the last one spins until the reading is done
  const ReadingView({super.key, required this.photo, required this.title, required this.subtitle, required this.steps});
  @override
  State<ReadingView> createState() => _ReadingViewState();
}

class _ReadingViewState extends State<ReadingView> with TickerProviderStateMixin {
  late final AnimationController scan = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat(reverse: true);
  late final AnimationController spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();
  late final Timer timer;
  int done = 0;

  @override
  void initState() {
    super.initState();
    // step 1 at once (the photo is in), then one every ~4.5 s, never ticking the last one
    done = 1;
    timer = Timer.periodic(const Duration(milliseconds: 4500), (_) {
      if (mounted && done < widget.steps.length - 1) setState(() => done++);
    });
  }

  @override
  void dispose() { timer.cancel(); scan.dispose(); spin.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        children: [
          // the photo, with the scan line
          Container(
            height: 300,
            decoration: BoxDecoration(color: const Color(0xFF2A2F45), borderRadius: BorderRadius.circular(18)),
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
            child: LayoutBuilder(builder: (ctx, box) => Stack(clipBehavior: Clip.none, children: [
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: Image.memory(widget.photo, fit: BoxFit.contain, gaplessPlayback: true),
                    ),
                  ),
                  AnimatedBuilder(
                    animation: scan,
                    builder: (_, _) => Positioned(
                      left: -10,
                      right: -10,
                      top: box.maxHeight * (0.04 + 0.9 * Curves.easeInOut.transform(scan.value)),
                      child: Container(
                        height: 4,
                        decoration: BoxDecoration(
                          gradient: aurora,
                          borderRadius: BorderRadius.circular(4),
                          boxShadow: const [BoxShadow(color: Color(0x73B48CFF), blurRadius: 18, spreadRadius: 4)],
                        ),
                      ),
                    ),
                  ),
                ])),
          ),
          const SizedBox(height: 14),
          // the steps
          AuroraBorder(
            radius: BorderRadius.circular(24),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: const BoxDecoration(shape: BoxShape.circle, gradient: aurora),
                    child: const Icon(Icons.auto_awesome, size: 16, color: onAurora),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: ink)),
                      Text(widget.subtitle, style: const TextStyle(fontSize: 14, color: muted)),
                    ]),
                  ),
                ]),
                for (var i = 0; i < widget.steps.length; i++) ...[
                  const SizedBox(height: 12),
                  Row(children: [
                    if (i < done)
                      Container(
                        width: 22,
                        height: 22,
                        decoration: const BoxDecoration(color: teal, shape: BoxShape.circle),
                        child: const Icon(Icons.check, size: 14, color: Colors.white),
                      )
                    else if (i == done)
                      RotationTransition(
                        turns: spin,
                        child: Container(
                          width: 22,
                          height: 22,
                          padding: const EdgeInsets.all(3),
                          decoration: const BoxDecoration(shape: BoxShape.circle, gradient: SweepGradient(colors: [Color(0xFFFFE3E8), Color(0xFFE7D6FF), Color(0xFFC6CFFF), Color(0xFF8EB7FF), Color(0xFFFFE3E8)])),
                          child: Container(decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)),
                        ),
                      )
                    else
                      Container(width: 22, height: 22, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: line, width: 2))),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(widget.steps[i],
                          style: TextStyle(fontSize: 16, color: i == done ? ink : muted, fontWeight: i == done ? FontWeight.w600 : FontWeight.w400)),
                    ),
                  ]),
                ],
              ]),
            ),
          ),
        ],
      );
}
