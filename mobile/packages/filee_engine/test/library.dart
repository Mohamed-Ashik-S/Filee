import 'dart:io';

import 'package:filee_engine/filee_engine.dart';

/// Reads the real skill files in public/forms, the ones the web version uses.
/// `dart test` runs from the package folder: mobile/packages/filee_engine.
final _dir = Directory('../../../public/forms');

FormSkill loadSkill(String id) => Skills.parse(File('${_dir.path}/$id.json').readAsStringSync());

final List<FormSkill> library = [for (final id in Skills.libraryIds) loadSkill(id)];

FormSkill byId(String id) => library.firstWhere((f) => f.id == id);
