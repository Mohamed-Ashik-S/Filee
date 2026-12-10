import 'dart:ui' as ui;

import 'package:filee_engine/filee_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// App state. Holds the one Session (single source of truth for answers, plan section 4).
class FileeState extends ChangeNotifier {
  FileeState({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;

  /// The built-in library, read from assets/forms. Broken skills are left out.
  List<FormSkill> forms = const [];
  bool loaded = false;

  /// Decoded form pictures by form id. Only JPG/PNG: the web version's sample forms are SVG and show no picture yet.
  final Map<String, ui.Image> images = {};

  Lang lang = Lang.en;
  Session? session;
  Turn? turn;

  /// Goes up on every turn, even when the turn is the same as before (for "repeat"), so the app speaks again.
  int turnCount = 0;

  Future<void> load() async {
    final out = <FormSkill>[];
    for (final id in Skills.libraryIds) {
      try {
        final form = Skills.parse(await _bundle.loadString('assets/forms/$id.json'));
        final problems = Skills.problems(form);
        if (problems.isNotEmpty) throw FormatException(problems.join(', '));
        out.add(form);
      } catch (e) {
        debugPrint('Skipping form $id: $e');
      }
    }
    forms = out;
    loaded = true;
    notifyListeners();
    for (final f in out) {
      _loadImage(f);
    }
  }

  Future<void> _loadImage(FormSkill form) async {
    final name = form.image.split('/').last;
    if (!RegExp(r'\.(jpe?g|png)$', caseSensitive: false).hasMatch(name)) return;
    try {
      final data = await _bundle.load('assets/forms/$name');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      images[form.id] = (await codec.getNextFrame()).image;
      notifyListeners();
    } catch (e) {
      debugPrint('No picture for ${form.id}: $e');
    }
  }

  void setLang(Lang l) {
    lang = l;
    notifyListeners();
  }

  void open(FormSkill form) {
    final s = Session(form);
    session = s;
    _show(s.current);
  }

  void answer(String text) {
    final s = session;
    if (s == null || text.trim().isEmpty) return;
    _show(s.handle(text));
  }

  void edit(String fieldId) {
    final s = session;
    if (s == null) return;
    _show(s.edit(fieldId));
  }

  void home() {
    session = null;
    turn = null;
    notifyListeners();
  }

  void _show(Turn t) {
    turn = t;
    turnCount++;
    notifyListeners();
  }
}
