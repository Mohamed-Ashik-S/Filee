// The form skill format, shared with the web version (public/forms/*.json). Written once, read by both apps.

import 'dart:convert';

enum Lang { en, hi }

/// A piece of text in English and Hindi.
class Bilingual {
  final String en;
  final String hi;
  const Bilingual(this.en, [this.hi = '']);

  factory Bilingual.fromJson(Object? j) {
    if (j is String) return Bilingual(j);
    final m = (j as Map?) ?? const {};
    return Bilingual((m['en'] as String?) ?? '', (m['hi'] as String?) ?? '');
  }

  String get(Lang lang) => lang == Lang.hi && hi.trim().isNotEmpty ? hi : en;
}

/// A rectangle as fractions of the form image (0..1), top-left origin.
class FormBox {
  final double x, y, w, h;
  const FormBox(this.x, this.y, this.w, this.h);

  factory FormBox.fromJson(Object? j) {
    final m = j as Map;
    double d(String k) => (m[k] as num).toDouble();
    return FormBox(d('x'), d('y'), d('w'), d('h'));
  }

  bool get insidePage => x >= 0 && y >= 0 && w > 0 && h > 0 && x + w <= 1.0001 && y + h <= 1.0001;

  @override
  bool operator ==(Object other) => other is FormBox && other.x == x && other.y == y && other.w == w && other.h == h;
  @override
  int get hashCode => Object.hash(x, y, w, h);
  @override
  String toString() => 'FormBox($x, $y, $w, $h)';
}

class ChoiceOption {
  final String en;
  final String hi;
  final List<String> aliases;
  const ChoiceOption(this.en, [this.hi = '', this.aliases = const []]);

  factory ChoiceOption.fromJson(Object? j) {
    final m = j as Map;
    return ChoiceOption(m['en'] as String, (m['hi'] as String?) ?? '', [...?(m['aliases'] as List?)?.cast<String>()]);
  }
}

/// A field whose value is worked out by code from another answer, never asked.
class Derive {
  final String? from;
  final String kind; // "as" in the JSON: age, words, today
  final bool bare;
  final bool rupees;
  const Derive({this.from, required this.kind, this.bare = false, this.rupees = false});

  factory Derive.fromJson(Object? j) {
    final m = j as Map;
    return Derive(from: m['from'] as String?, kind: m['as'] as String, bare: m['bare'] == true, rupees: m['rupees'] == true);
  }
}

class SkillField {
  final String id;
  final String type;
  final Bilingual label;
  final Bilingual question;
  final FormBox box;
  final List<ChoiceOption> options;
  final Map<String, FormBox> optionBoxes;
  final int? cells;
  final List<FormBox> rows;
  final Bilingual? help;
  final bool helpOpen;
  final Derive? derive;
  final bool erase;

  const SkillField({
    required this.id,
    required this.type,
    required this.label,
    this.question = const Bilingual(''),
    required this.box,
    this.options = const [],
    this.optionBoxes = const {},
    this.cells,
    this.rows = const [],
    this.help,
    this.helpOpen = false,
    this.derive,
    this.erase = false,
  });

  factory SkillField.fromJson(Object? j) {
    final m = j as Map;
    return SkillField(
      id: m['id'] as String,
      type: m['type'] as String,
      label: Bilingual.fromJson(m['label']),
      question: m['question'] == null ? const Bilingual('') : Bilingual.fromJson(m['question']),
      box: FormBox.fromJson(m['box']),
      options: [for (final o in (m['options'] as List?) ?? const []) ChoiceOption.fromJson(o)],
      optionBoxes: {for (final e in ((m['optionBoxes'] as Map?) ?? const {}).entries) e.key as String: FormBox.fromJson(e.value)},
      cells: (m['cells'] as num?)?.toInt(),
      rows: [for (final r in (m['rows'] as List?) ?? const []) FormBox.fromJson(r)],
      help: m['help'] == null ? null : Bilingual.fromJson(m['help']),
      helpOpen: m['helpOpen'] == true,
      derive: m['derive'] == null ? null : Derive.fromJson(m['derive']),
      erase: m['erase'] == true,
    );
  }

  SkillField copyWith({String? id, FormBox? box, Bilingual? label, Bilingual? question, int? cells, Derive? derive, bool? erase, Map<String, FormBox>? optionBoxes, String? type, List<ChoiceOption>? options}) => SkillField(
        id: id ?? this.id, type: type ?? this.type, label: label ?? this.label, question: question ?? this.question, box: box ?? this.box, options: options ?? this.options,
        optionBoxes: optionBoxes ?? this.optionBoxes, cells: cells ?? this.cells, rows: rows, help: help, helpOpen: helpOpen,
        derive: derive ?? this.derive, erase: erase ?? this.erase);
}

class HandStep {
  final String id;
  final Bilingual label;
  final FormBox box;
  final Bilingual text;
  const HandStep(this.id, this.label, this.box, this.text);

  factory HandStep.fromJson(Object? j) {
    final m = j as Map;
    return HandStep(m['id'] as String, Bilingual.fromJson(m['label']), FormBox.fromJson(m['box']), Bilingual.fromJson(m['text']));
  }
}

class FormSkill {
  final String id;
  final Bilingual title;
  final List<String> keywords;
  final bool sample;
  final String image;
  final String? sourceName;
  final String? sourceUrl;
  final List<Bilingual> bring;
  final List<HandStep> handSteps;
  final List<SkillField> fields;

  const FormSkill({
    required this.id,
    required this.title,
    this.keywords = const [],
    this.sample = true,
    required this.image,
    this.sourceName,
    this.sourceUrl,
    this.bring = const [],
    this.handSteps = const [],
    required this.fields,
  });

  factory FormSkill.fromJson(Map<String, dynamic> m) {
    final source = m['source'] as Map?;
    return FormSkill(
      id: m['id'] as String,
      title: Bilingual.fromJson(m['title']),
      keywords: [...?(m['keywords'] as List?)?.cast<String>()],
      sample: m['sample'] != false,
      image: m['image'] as String,
      sourceName: source?['name'] as String?,
      sourceUrl: source?['url'] as String?,
      bring: [for (final b in (m['bring'] as List?) ?? const []) Bilingual.fromJson(b)],
      handSteps: [for (final s in (m['handSteps'] as List?) ?? const []) HandStep.fromJson(s)],
      fields: [for (final f in (m['fields'] as List?) ?? const []) SkillField.fromJson(f)],
    );
  }

  /// Fields the person is asked about (derived fields are filled by code).
  List<SkillField> get askable => fields.where((f) => f.derive == null).toList();

  FormSkill withFields(List<SkillField> fields, {List<HandStep>? handSteps}) => FormSkill(
      id: id, title: title, keywords: keywords, sample: sample, image: image, sourceName: sourceName,
      sourceUrl: sourceUrl, bring: bring, handSteps: handSteps ?? this.handSteps, fields: fields);
}

class Skills {
  Skills._();

  /// Library order: the real forms first, then our own sample layouts (same as forms.js).
  static const libraryIds = ['manipur-old-age-pension', 'au-withdrawal-slip', 'bank-account', 'old-age-pension'];

  static const fieldTypes = {'text', 'name', 'date', 'choice', 'phone', 'aadhaar', 'pincode', 'email', 'ifsc', 'number', 'pan'};
  static const deriveKinds = {'age', 'words', 'today'};

  static FormSkill parse(String json) => FormSkill.fromJson(jsonDecode(json) as Map<String, dynamic>);

  /// Problems that make a skill unsafe to use; empty means it is fine. The same checks will run on forms read from a
  /// photo by the vision model.
  static List<String> problems(FormSkill form) {
    final out = <String>[];
    if (form.fields.isEmpty) out.add('no fields');
    final ids = <String>{};
    for (final f in form.fields) {
      if (!ids.add(f.id)) out.add('duplicate id ${f.id}');
      if (!fieldTypes.contains(f.type)) out.add('unknown type ${f.type} in ${f.id}');
      if (f.label.en.trim().isEmpty || f.label.hi.trim().isEmpty) out.add('label missing a language in ${f.id}');
      if (f.derive == null && (f.question.en.trim().isEmpty || f.question.hi.trim().isEmpty)) {
        out.add('question missing a language in ${f.id}');
      }
      if (!f.box.insidePage) out.add('box out of range in ${f.id}');
      if (f.rows.any((r) => !r.insidePage)) out.add('row box out of range in ${f.id}');
      if (f.type == 'choice' && f.options.length < 2) out.add('choice ${f.id} needs at least 2 options');
      f.optionBoxes.forEach((name, b) {
        if (!f.options.any((o) => o.en == name)) out.add('tick box $name is not an option of ${f.id}');
        if (!b.insidePage) out.add('tick box out of range in ${f.id}');
      });
      final help = f.help;
      if (help != null && (help.en.trim().isEmpty || help.hi.trim().isEmpty)) out.add('help missing a language in ${f.id}');
      final d = f.derive;
      if (d != null) {
        if (!deriveKinds.contains(d.kind)) out.add('unknown derive ${d.kind} in ${f.id}');
        if (d.kind != 'today' && !form.fields.any((x) => x.id == d.from)) out.add('derive source ${d.from} missing for ${f.id}');
      }
    }
    for (final s in form.handSteps) {
      if (!s.box.insidePage) out.add('hand step ${s.id} box out of range');
    }
    return out;
  }
}

/// Best library form for what the person said ("I need a pension form"), or null. Port of forms.js matchForm.
FormSkill? matchForm(List<FormSkill> forms, String text) {
  String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'''[.,!?।"'’]'''), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  final q = norm(text);
  if (q.isEmpty) return null;
  FormSkill? best;
  var bestScore = 0;
  for (final form in forms) {
    var score = 0;
    for (final kw in form.keywords) {
      final k = norm(kw);
      if (k.isNotEmpty && q.contains(k)) score += k.length + 3;
    }
    for (final w in norm('${form.title.en} ${form.title.hi}').split(' ')) {
      if (w.length > 3 && q.contains(w)) score += 1;
    }
    if (score > bestScore) {
      bestScore = score;
      best = form;
    }
  }
  return best;
}
