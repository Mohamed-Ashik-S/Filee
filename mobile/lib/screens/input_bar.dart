import 'package:filee_engine/filee_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/aurora.dart';
import '../ui_text.dart';
import '../voice.dart';

/// The bar at the bottom: mic, typing box, keypad for numbers, send. Voice stays on the phone.
class AnswerInput extends StatefulWidget {
  final Lang lang;
  final bool numeric;
  final bool thinking;
  final String? keypadTitle, keypadHelp;
  final Voice voice;
  final void Function(String) onAnswer;
  const AnswerInput({super.key, required this.lang, required this.numeric, required this.voice, required this.onAnswer, this.thinking = false, this.keypadTitle, this.keypadHelp});

  @override
  State<AnswerInput> createState() => _AnswerInputState();
}

class _AnswerInputState extends State<AnswerInput> {
  final _text = TextEditingController();
  bool _noVoice = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _send() {
    if (_text.text.trim().isEmpty) return;
    widget.onAnswer(_text.text);
    _text.clear();
  }

  Future<void> _listen() async {
    final ok = await widget.voice.listen(widget.lang, widget.onAnswer);
    if (!ok && mounted) setState(() => _noVoice = true);
  }

  Future<void> _keypad() async {
    final answer = widget.onAnswer;
    final digits = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (_) => Keypad(lang: widget.lang, title: widget.keypadTitle ?? UiText.get('keypad', widget.lang), help: widget.keypadHelp),
    );
    if (digits != null && digits.isNotEmpty) answer(digits);
  }

  @override
  Widget build(BuildContext context) {
    String ui(String k) => UiText.get(k, widget.lang);
    return ValueListenableBuilder<bool>(
      valueListenable: widget.voice.listening,
      builder: (context, listening, _) => Container(
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (listening)
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(ui('listening'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: teal)),
              const SizedBox(width: 8),
              const SoundBars(moving: true),
            ])
          else if (widget.thinking)
            Text(ui('thinking'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: lilacInk)),
          ValueListenableBuilder<String>(
            valueListenable: widget.voice.heard,
            builder: (context, words, _) => words.isEmpty
                ? const SizedBox.shrink()
                : Padding(padding: const EdgeInsets.only(top: 4), child: Text(words, key: const Key('heard'), style: const TextStyle(fontSize: 17))),
          ),
          if (_noVoice) Text(ui('noVoice'), style: const TextStyle(color: danger, fontSize: 14)),
          const SizedBox(height: 4),
          Row(children: [
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: aurora,
                boxShadow: listening ? const [BoxShadow(color: Color(0x8C8EB7FF), blurRadius: 24, spreadRadius: 4)] : null,
              ),
              child: IconButton(
                key: const Key('mic'),
                tooltip: ui('speak'),
                constraints: const BoxConstraints.tightFor(width: 56, height: 56),
                color: auroraInk,
                icon: Icon(listening ? Icons.stop : Icons.mic),
                onPressed: listening ? widget.voice.stopListening : _listen,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AuroraBorder(
                on: listening,
                radius: BorderRadius.circular(28),
                padding: const EdgeInsets.only(left: 16, right: 4),
                child: Row(children: [
                  Expanded(
                    child: TextField(
                      key: const Key('answer'),
                      controller: _text,
                      keyboardType: widget.numeric ? TextInputType.number : TextInputType.text,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(border: InputBorder.none, hintText: ui('typeAnswer'), hintMaxLines: 1),
                    ),
                  ),
                  if (widget.numeric)
                    IconButton(key: const Key('keypad'), tooltip: ui('keypad'), icon: const Icon(Icons.dialpad, color: teal), onPressed: _keypad),
                ]),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              key: const Key('send'),
              tooltip: ui('send'),
              style: IconButton.styleFrom(minimumSize: const Size(52, 52)),
              onPressed: _send,
              icon: const Icon(Icons.send),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Large keys for typing a number. Returns the digits, or null when closed.
class Keypad extends StatefulWidget {
  final Lang lang;
  final String title;
  final String? help;
  const Keypad({super.key, required this.lang, required this.title, this.help});

  @override
  State<Keypad> createState() => _KeypadState();
}

class _KeypadState extends State<Keypad> {
  String _digits = '';

  @override
  Widget build(BuildContext context) {
    String ui(String k) => UiText.get(k, widget.lang);
    Widget key(Widget child, VoidCallback onTap, {Color color = soft}) => Expanded(
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Material(
              color: color,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: InkWell(onTap: onTap, child: SizedBox(height: 56, child: Center(child: child))),
            ),
          ),
        );
    Widget digit(String d) => key(Text(d, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600)), () => setState(() => _digits += d));
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Container(
            height: 62,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(16), border: Border.all(color: teal, width: 2)),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(_digits, key: const Key('keypad-digits'), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: 2)),
            ),
          ),
          const SizedBox(height: 6),
          for (final row in const [['1', '2', '3'], ['4', '5', '6'], ['7', '8', '9']]) Row(children: [for (final d in row) digit(d)]),
          Row(children: [
            key(Icon(Icons.backspace_outlined, semanticLabel: ui('delete')), () {
              if (_digits.isNotEmpty) setState(() => _digits = _digits.substring(0, _digits.length - 1));
            }),
            digit('0'),
            key(Text(ui('done'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white)), () => Navigator.of(context).pop(_digits), color: teal),
          ]),
          if (widget.help != null)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: lilac, borderRadius: BorderRadius.circular(16)),
              child: Text(widget.help!, style: const TextStyle(fontSize: 14)),
            ),
        ]),
      ),
    );
  }
}
