import 'dart:io';
import 'dart:ui' as ui;

import 'package:filee_engine/filee_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'agent/form_agent.dart';
import 'agent/nano_hindi.dart';
import 'agent/nano_latin.dart';

/// App state. Holds the one Session (single source of truth for answers, plan section 4).
class FileeState extends ChangeNotifier {
  FileeState({AssetBundle? bundle, this.agent}) : _bundle = bundle ?? rootBundle;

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

  /// The on-device agent, or null: then every answer goes through the guided flow.
  FormAgent? agent;

  /// True while the agent is working on what the person said.
  bool thinking = false;

  /// What the agent said this turn, spoken before the app's own question (for example an answer to an off-topic
  /// question). Null when it had nothing to add.
  String? said;

  /// Looks for the on-device agent in the background; the app works without it meanwhile.
  Future<void> findAgent() async {
    agent ??= await NanoAgent.create();
    notifyListeners();
  }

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

  /// A form read from the user's photo: its picture comes from the file, then filling starts as usual.
  Future<void> openPhotoForm(FormSkill form, String imagePath, Set<String> notOnPhoto) async {
    final codec = await ui.instantiateImageCodec(await File(imagePath).readAsBytes());
    images[form.id] = (await codec.getNextFrame()).image;
    open(form, notOnPhoto: notOnPhoto);
  }

  /// The answers that are written on the picture.
  Map<String, String> drawnValues(Map<String, String> values) =>
      {for (final e in values.entries) if (!notOnPhoto.contains(e.key)) e.key: e.value};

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

  /// The person asked for the answers to be written in Hindi. Off until they ask, and off again for each new form.
  bool hindiFill = false;
  bool hindiWorking = false;
  bool hindiFailed = false; // at least one answer stays in English
  final Map<String, String> _hindi = {}; // English answer -> Hindi

  Future<void> setHindiFill(bool on) async {
    hindiFill = on;
    hindiFailed = false;
    notifyListeners();
    await writeHindi();
  }

  /// Converts the answers that are not yet in Hindi. An answer the model cannot write stays in English.
  Future<void> writeHindi() async {
    final s = session;
    if (!hindiFill || hindiWorking || s == null) return;
    hindiWorking = true;
    final tried = <String>{};
    try {
      while (hindiFill && identical(session, s)) {
        final values = s.values();
        final next = [
          for (final f in s.form.fields)
            if (values[f.id] case final v? when needsHindi(f, v) && !_hindi.containsKey(v) && !tried.contains(v)) v
        ].firstOrNull;
        if (next == null) break;
        tried.add(next);
        notifyListeners();
        try {
          final hi = pickHindi(next, await NanoHindi.convert(next));
          if (hi == null) {
            hindiFailed = true;
          } else {
            _hindi[next] = hi;
          }
        } catch (e) {
          debugPrint('Filee: Hindi writing failed ($e)');
          hindiFailed = true;
        }
      }
    } finally {
      hindiWorking = false;
      notifyListeners();
    }
  }

  /// [values] as they go on the form: in Hindi when that was asked for.
  Map<String, String> written(Map<String, String> values) {
    final s = session;
    if (!hindiFill || s == null) return values;
    return hindiValues(s.form, values, {for (final e in values.entries) if (_hindi[e.value] != null) e.key: _hindi[e.value]!});
  }

  void setLang(Lang l) {
    lang = l;
    notifyListeners();
  }

  /// Fields of a form read from a photo whose place on the photo is not known: they are asked and listed, but not
  /// written on the picture.
  Set<String> notOnPhoto = {};

  void open(FormSkill form, {Set<String> notOnPhoto = const {}}) {
    this.notOnPhoto = {...notOnPhoto};
    said = null;
    hindiFill = false;
    final s = Session(form);
    session = s;
    _show(s.current);
  }

  /// Our forms are in English. A name or place heard in Devanagari ("इंफाल") is written in English letters: Gemini
  /// Nano where the phone has it, checked by [pickLatin] so a name never loses letters, else the code converter.
  /// Text with numbers in it never goes to the model; masked `<NUM_n>` tokens stay as they are.
  Future<String> _latin(String text) async {
    if (!hasDevanagari(text)) return text;
    final code = toLatin(text);
    if (agent is! NanoAgent || RegExp(r'[0-9०-९]').hasMatch(text.replaceAll(RegExp(r'<NUM_\d+>'), ''))) return code;
    try {
      return pickLatin(code, await NanoLatin.convert(text));
    } catch (e) {
      debugPrint('Filee: Nano spelling failed ($e)');
      return code;
    }
  }

  Future<String> _latinAnswer(Prompt p, String text) async =>
      p is Ask && wantsLatin(p.field.type) ? _latin(text) : text;

  /// One thing the person said or typed. Free speech goes to the agent when there is one; commands (repeat,
  /// back, skip, yes...) and the yes / no to a read-back always go to code. If the agent fails, the guided flow
  /// takes the answer instead.
  Future<void> answer(String text) async {
    final s = session;
    if (s == null || text.trim().isEmpty || thinking) return;
    final hindi = hindiFillCommand(text);
    if (hindi != null) {
      said = null;
      _show(turn!); // the same question again
      await setHindiFill(hindi);
      return;
    }
    final a = agent;
    final p = s.current.prompt;
    final command = parseCommand(text);
    final forAgent = a != null && (p is Ask || p is Review) && command == null;
    if (!forAgent) {
      said = null;
      if (command == null) text = await _latinAnswer(p, text);
      _show(s.handle(text));
      return;
    }
    thinking = true;
    notifyListeners();
    try {
      final masked = maskNumberTokens(text); // numbers never reach the model
      final values = s.values();
      final reply = await a.reply(
        AgentState(
          form: s.form,
          lang: lang,
          filled: {for (final f in s.form.askable) if (values[f.id] != null) f.id: values[f.id]!},
          asking: p is Ask ? p.field.id : null,
          reviewing: p is Review,
        ),
        masked,
      );
      // Masked words only: the log never holds the person's numbers.
      debugPrint('FILEE_AGENT ${p.runtimeType} "${masked.text}" -> ${reply.actions} say="${reply.say}"');
      for (final x in reply.actions.where((x) => x.tool == 'set_language')) {
        lang = x.value == 'hi' ? Lang.hi : Lang.en;
      }
      final acts = [
        for (final x in reply.actions.where((x) => x.tool != 'set_language'))
          if (x.tool == 'set_field' && wantsLatin(s.form.fields.where((f) => f.id == x.fieldId).firstOrNull?.type ?? '') && hasDevanagari(x.value))
            AgentAction(x.tool, x.fieldId, await _latin(x.value))
          else
            x
      ];
      final filled = acts.any((x) => x.tool == 'set_field');
      if (p is Review && !filled && isChangeRequest(text) && findFieldByText(s.form.fields, text) >= 0) {
        // "change the amount" with no new value: code opens that question, as in the guided flow
        said = null;
        _show(s.handle(text));
      } else if (acts.isEmpty && reply.say.isEmpty && p is Ask) {
        said = null;
        _show(s.handle(await _latinAnswer(p, text))); // the agent had nothing: a plain answer, checked by code
      } else {
        // The model's words are spoken only when it did nothing else (an off-topic answer, an explanation);
        // otherwise the app's own messages say what happened. Number tokens are put back on the phone.
        said = acts.isEmpty && reply.say.isNotEmpty ? masked.unmask(reply.say) : null;
        if (p is Review && acts.isEmpty) {
          // At the review a "yes" finishes the form, so the model's question ("do you mean the amount?") is not
          // relayed: the review is shown again with how to change an answer.
          said = null;
          _show(const Turn(Review(), 'reviewNoMatch'));
          return;
        }
        final t = s.applyAgent(acts, unmask: masked.unmask);
        final asked = t.prompt;
        if (t.notice == 'noHelp' && asked is Ask) {
          // No help text for this field: Nano explains it in a sentence or two
          final words = await a.explain(s.form, asked.field, lang);
          if (words.isNotEmpty) {
            said = words;
            _show(Turn(asked));
            return;
          }
        }
        _show(t);
      }
    } catch (e) {
      debugPrint('Filee: agent failed, guided flow instead: $e');
      said = null;
      _show(s.handle(text));
    } finally {
      thinking = false;
      notifyListeners();
    }
  }

  void edit(String fieldId) {
    final s = session;
    if (s == null) return;
    said = null;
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
    writeHindi();
  }
}
