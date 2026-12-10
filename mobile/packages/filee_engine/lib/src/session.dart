import 'agent.dart';
import 'commands.dart';
import 'format.dart';
import 'skill.dart';

sealed class Prompt {
  const Prompt();
}

class Ask extends Prompt {
  final SkillField field;
  const Ask(this.field);
  @override
  bool operator ==(Object other) => other is Ask && other.field.id == field.id;
  @override
  int get hashCode => field.id.hashCode;
}

/// Read the value back and wait for yes or no.
class Confirm extends Prompt {
  final SkillField field;
  final String value;
  const Confirm(this.field, this.value);
  @override
  bool operator ==(Object other) => other is Confirm && other.field.id == field.id && other.value == value;
  @override
  int get hashCode => Object.hash(field.id, value);
}

class Review extends Prompt {
  const Review();
  @override
  bool operator ==(Object other) => other is Review;
  @override
  int get hashCode => 1;
}

class Finished extends Prompt {
  const Finished();
  @override
  bool operator ==(Object other) => other is Finished;
  @override
  int get hashCode => 2;
}

/// What to show or say now. [notice] is a message key (an error, "laterNoted", "help", ...), or null.
class Turn {
  final Prompt prompt;
  final String? notice;
  const Turn(this.prompt, [this.notice]);
}

/// One form being filled: the single source of truth for answers and pending confirmations (plan section 4).
///
/// This is the guided flow (Basic tier: fixed questions, no AI model). The llama.cpp agent will drive the same
/// session through tools, so these rules hold whatever is talking to the person:
///  - every answer is checked by code ([validateAnswer]) before it is kept;
///  - numbers and codes ([confirmTypes]) are kept only after a yes to the read-back;
///  - the form is final only after a yes at the review.
class Session {
  final FormSkill form;
  final DateTime Function() _today;

  late final List<SkillField> _askable = form.askable;
  final _answers = <String, String>{};
  final _later = <String>{};
  final _pendingConfirms = <Confirm>[]; // numbers the agent filled, each read back for a yes in turn
  var _index = 0;
  var _backToReview = false;
  var _finished = false;
  late Turn _current = _askable.isEmpty ? const Turn(Review()) : Turn(Ask(_askable[0]));

  Session(this.form, {DateTime Function()? today}) : _today = today ?? DateTime.now;

  Turn get current => _current;
  bool get isFinished => _finished;

  /// Answers given so far plus the values code works out (age, amount in words, today's date). By field id.
  Map<String, String> values() {
    final out = <String, String>{};
    for (final f in form.fields) {
      final d = f.derive;
      final v = d != null ? _derived(d) : _answers[f.id];
      if (v != null && v.isNotEmpty) out[f.id] = v;
    }
    return out;
  }

  /// The answers to put on the form. Only after the person said yes at the review.
  Map<String, String> finalValues() {
    if (!_finished) throw StateError('The form is not final until the person confirms the review');
    return values();
  }

  /// Fields left for later ("I don't know", skipped), to list at the end.
  List<SkillField> laterFields() => _askable.where((f) => _later.contains(f.id) && !_answers.containsKey(f.id)).toList();

  String? _derived(Derive d) {
    switch (d.kind) {
      case 'age':
        return ageFromDob(_answers[d.from], _today())?.toString();
      case 'words':
        return amountInWords(_answers[d.from], bare: d.bare, rupees: d.rupees);
      case 'today':
        return todayDdMmYyyy(_today());
    }
    return null;
  }

  /// Handle one thing the person said or typed.
  Turn handle(String input) {
    final p = _current.prompt;
    _current = switch (p) {
      Ask() => _onAnswer(p.field, input),
      Confirm() => _onConfirm(p, input),
      Review() => _onReview(input),
      Finished() => _current,
    };
    return _current;
  }

  /// Jump to a field, as from a Change button on the review. Comes back to the review afterwards.
  Turn edit(String fieldId) {
    if (_finished) return _current;
    final target = _sourceOf(fieldId);
    if (target == null) return _current;
    _index = _askable.indexOf(target);
    _backToReview = true;
    _current = Turn(Ask(target));
    return _current;
  }

  /// A derived field is changed through the answer it comes from (change age -> date of birth).
  SkillField? _sourceOf(String fieldId) {
    final f = form.fields.where((x) => x.id == fieldId).firstOrNull;
    if (f == null) return null;
    final d = f.derive;
    if (d == null) return f;
    return d.from == null ? null : _askable.where((x) => x.id == d.from).firstOrNull;
  }

  Turn _onAnswer(SkillField field, String input) {
    switch (parseCommand(input)) {
      case Command.repeat:
        return Turn(Ask(field));
      case Command.help:
        return Turn(Ask(field), field.help != null ? 'help' : 'noHelp');
      case Command.skip:
        _later.add(field.id);
        return _next();
      case Command.later:
        _later.add(field.id);
        return _next('laterNoted');
      case Command.back:
        if (_index > 0) _index--;
        return Turn(Ask(_askable[_index]));
      default:
        break; // yes / no / null: treat as an answer ("No" can be a real answer on a text field)
    }
    final r = validateAnswer(field, input, _today());
    switch (r) {
      case Bad(:final error):
        return Turn(Ask(field), error);
      case Ok(:final value):
        if (confirmTypes.contains(field.type)) return Turn(Confirm(field, value));
        _keep(field, value);
        return _next();
    }
  }

  Turn _onConfirm(Confirm p, String input) {
    switch (parseCommand(input)) {
      case Command.yes:
        _keep(p.field, p.value);
        if (_pendingConfirms.isNotEmpty) return Turn(_pendingConfirms.removeAt(0));
        return _next();
      case Command.no:
        return Turn(Ask(p.field), 'sayAgain');
      case Command.repeat:
        return Turn(p);
      default:
        // The person said the number again instead of yes / no: check it and read it back again.
        return _onAnswer(p.field, input);
    }
  }

  Turn _onReview(String input) {
    final cmd = parseCommand(input);
    if (cmd == Command.yes) {
      if (_answers.isEmpty) return const Turn(Review(), 'reviewNeedAny');
      _finished = true;
      return const Turn(Finished());
    }
    if (cmd == Command.repeat) return const Turn(Review());
    final i = findFieldByText(form.fields, input);
    if (i >= 0 && (isChangeRequest(input) || cmd == null)) {
      final t = edit(form.fields[i].id);
      if (t.prompt is Ask) return t;
    }
    return const Turn(Review(), 'reviewNoMatch');
  }

  void _keep(SkillField field, String value) {
    _answers[field.id] = value;
    _later.remove(field.id);
  }

  /// The next question: the first field still open, with no answer and not left for later. In the guided flow
  /// that is simply the one after; when the agent fills fields out of order, nothing earlier is skipped.
  Turn _next([String? notice]) {
    if (_backToReview) {
      _backToReview = false;
      return Turn(const Review(), notice);
    }
    _index = _askable.indexWhere((f) => !_answers.containsKey(f.id) && !_later.contains(f.id));
    if (_index < 0) {
      _index = _askable.length;
      return Turn(const Review(), notice);
    }
    return Turn(Ask(_askable[_index]), notice);
  }

  /// Applies what the agent proposed, under the same rules as the guided flow: every value is checked by code,
  /// numbers and codes wait for a yes (one read-back after another), and finishing needs the review. While a
  /// read-back is waiting for yes or no, or after finishing, the agent is not asked and this changes nothing.
  /// [unmask] puts the user's real numbers back in place of the `<NUM_n>` tokens the model copied.
  Turn applyAgent(List<AgentAction> actions, {String Function(String)? unmask}) {
    final p = _current.prompt;
    if (_finished || p is Confirm || p is Finished) return _current;
    final asked = p is Ask ? p.field : null;
    Turn? problem; // a value that failed the checks: asked again with the reason
    Turn? other; // review, explanation, typing
    final confirms = <Confirm>[];
    var noticeLater = false;
    for (final a in actions) {
      final field = _askable.where((f) => f.id == a.fieldId).firstOrNull;
      switch (a.tool) {
        case 'set_field':
          if (field == null) continue;
          switch (validateAnswer(field, (unmask ?? (s) => s)(lastNumberToken(a.value)), _today())) {
            case Bad(:final error):
              problem ??= Turn(Ask(field), error);
            case Ok(:final value):
              if (confirmTypes.contains(field.type)) {
                confirms.add(Confirm(field, value));
              } else {
                _keep(field, value);
              }
          }
        case 'clear_field':
          if (field == null || _answers.containsKey(field.id)) continue;
          _later.add(field.id);
          if (field == asked) noticeLater = true;
        case 'explain_field':
          final f = field ?? asked;
          if (f != null) other ??= Turn(Ask(f), f.help != null ? 'help' : 'noHelp');
        case 'request_typing':
          final f = field ?? asked;
          if (f != null) other ??= Turn(Ask(f), 'typeIt');
        case 'show_review':
          other ??= const Turn(Review());
        case 'finish':
          if (p is Review && _answers.isNotEmpty && confirms.isEmpty && problem == null) {
            _finished = true;
            return _current = const Turn(Finished());
          }
          other ??= const Turn(Review());
      }
    }
    void moveTo(SkillField f) {
      _index = _askable.indexOf(f);
      _backToReview = p is Review;
    }

    if (problem != null) {
      moveTo((problem.prompt as Ask).field);
      _pendingConfirms
        ..clear()
        ..addAll(confirms);
      return _current = problem;
    }
    if (confirms.isNotEmpty) {
      moveTo(confirms.first.field);
      _pendingConfirms
        ..clear()
        ..addAll(confirms.skip(1));
      return _current = Turn(confirms.first);
    }
    if (other != null) {
      final o = other.prompt;
      if (o is Ask) moveTo(o.field);
      return _current = other;
    }
    if (p is Review) return _current = const Turn(Review());
    if (asked != null && (_answers.containsKey(asked.id) || noticeLater)) {
      return _current = _next(noticeLater ? 'laterNoted' : null);
    }
    return _current = Turn(p); // nothing for the question being asked: ask it again
  }
}
