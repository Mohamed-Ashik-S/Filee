// Form definitions: the same JSON format as the web app (public/forms/*.json).
// Positions are fractions of the page (0..1), so they work for any image size.

class Box {
  final double x, y, w, h;
  const Box(this.x, this.y, this.w, this.h);
  static Box? fromJson(dynamic j) {
    if (j is! Map) return null;
    double n(dynamic v) => (v is num) ? v.toDouble() : double.tryParse('$v') ?? 0;
    return Box(n(j['x']), n(j['y']), n(j['w']), n(j['h']));
  }
}

/// English and Hindi text
class L10n {
  final String en, hi;
  const L10n(this.en, this.hi);
  String of(String lang) => lang == 'hi' && hi.isNotEmpty ? hi : en;
  static L10n fromJson(dynamic j) {
    if (j is String) return L10n(j, j);
    if (j is! Map) return const L10n('', '');
    final en = (j['en'] ?? '').toString();
    return L10n(en, (j['hi'] ?? en).toString());
  }
}

class OptionDef {
  final String en, hi;
  final List<String> aliases;
  const OptionDef(this.en, this.hi, this.aliases);
  static OptionDef fromJson(dynamic j) {
    if (j is String) return OptionDef(j, j, const []);
    final m = j as Map;
    final en = (m['en'] ?? '').toString();
    return OptionDef(en, (m['hi'] ?? en).toString(), ((m['aliases'] as List?) ?? const []).map((e) => '$e').toList());
  }
}

class Derive {
  final String? from;
  final String as;
  final bool bare, rupees;
  const Derive({this.from, required this.as, this.bare = false, this.rupees = false});
}

class FieldDef {
  final String id, type;
  final L10n label, question;
  final L10n? help;
  final Box? box;
  final List<Box>? rows;
  final int? cells;
  final List<OptionDef>? options;
  final Map<String, Box>? optionBoxes;
  final Derive? derive;
  final bool erase, hint;
  final String? input;
  const FieldDef({
    required this.id, required this.type, required this.label, required this.question, this.help, this.box, this.rows,
    this.cells, this.options, this.optionBoxes, this.derive, this.erase = false, this.hint = false, this.input,
  });

  static FieldDef fromJson(Map j) {
    final d = j['derive'];
    final ob = j['optionBoxes'];
    return FieldDef(
      id: '${j['id']}',
      type: '${j['type'] ?? 'text'}',
      label: L10n.fromJson(j['label']),
      question: L10n.fromJson(j['question'] ?? j['label']),
      help: j['help'] == null ? null : L10n.fromJson(j['help']),
      box: Box.fromJson(j['box']),
      rows: (j['rows'] as List?)?.map((r) => Box.fromJson(r)).whereType<Box>().toList(),
      cells: (j['cells'] is num) ? (j['cells'] as num).toInt() : null,
      options: (j['options'] as List?)?.map(OptionDef.fromJson).toList(),
      optionBoxes: ob is Map ? ob.map((k, v) => MapEntry('$k', Box.fromJson(v)!)) : null,
      derive: d is Map ? Derive(from: d['from']?.toString(), as: '${d['as'] ?? 'age'}', bare: d['bare'] == true, rupees: d['rupees'] == true) : null,
      erase: j['erase'] == true,
      hint: j['hint'] == true,
      input: j['input']?.toString(),
    );
  }
}

class HandStep {
  final String id;
  final L10n label, text;
  final Box? box;
  const HandStep(this.id, this.label, this.text, this.box);
}

class FormDef {
  final String id;
  final L10n title;
  final List<String> keywords;
  final List<FieldDef> fields;
  final List<L10n> bring;
  final List<HandStep> handSteps;
  final bool badges, sample, uploaded;
  /// Asset path for built-in forms; bytes for a photographed form
  final String? imageAsset;
  final List<int>? imageBytes;

  const FormDef({
    required this.id, required this.title, required this.keywords, required this.fields, required this.bring, required this.handSteps,
    this.badges = true, this.sample = false, this.uploaded = false, this.imageAsset, this.imageBytes,
  });

  static FormDef fromJson(Map j, {String? imageAsset, List<int>? imageBytes, bool uploaded = false}) => FormDef(
        id: '${j['id']}',
        title: L10n.fromJson(j['title']),
        keywords: ((j['keywords'] as List?) ?? const []).map((e) => '$e').toList(),
        fields: ((j['fields'] as List?) ?? const []).map((f) => FieldDef.fromJson(f as Map)).toList(),
        bring: ((j['bring'] as List?) ?? const []).map(L10n.fromJson).toList(),
        handSteps: ((j['handSteps'] as List?) ?? const [])
            .map((h) => HandStep('${(h as Map)['id']}', L10n.fromJson(h['label']), L10n.fromJson(h['text']), Box.fromJson(h['box'])))
            .toList(),
        badges: uploaded ? false : j['badges'] != false,
        sample: uploaded ? false : j['sample'] == true,
        uploaded: uploaded,
        imageAsset: imageAsset,
        imageBytes: imageBytes,
      );
}
