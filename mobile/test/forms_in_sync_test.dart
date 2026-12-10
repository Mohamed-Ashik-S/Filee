import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The skills are written once, in ../public/forms (shared with the web version). assets/forms is a copy made by
/// `dart run tool/sync_forms.dart`. This fails if the copy has drifted, so nobody edits the copy by mistake.
void main() {
  test('assets/forms matches public/forms', () {
    final source = Directory('../public/forms');
    final copy = Directory('assets/forms');
    final wanted = source.listSync().whereType<File>().where((f) => RegExp(r'\.(json|jpe?g|png)$').hasMatch(f.path));
    for (final f in wanted) {
      final name = f.uri.pathSegments.last;
      final c = File('${copy.path}/$name');
      expect(c.existsSync(), isTrue, reason: '$name is missing: run dart run tool/sync_forms.dart');
      expect(c.readAsBytesSync(), f.readAsBytesSync(), reason: '$name differs from public/forms: run dart run tool/sync_forms.dart');
    }
  });
}
