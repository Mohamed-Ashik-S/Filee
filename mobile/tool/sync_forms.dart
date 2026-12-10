// Copies the form skills and images from the web version (../public/forms) into assets/forms.
// Run from the mobile folder: dart run tool/sync_forms.dart
// The skills are written once, in public/forms; this copy only exists because Flutter assets must sit inside the app.
import 'dart:io';

void main() {
  final from = Directory('../public/forms');
  final to = Directory('assets/forms');
  if (!from.existsSync()) {
    stderr.writeln('Run this from the mobile folder: ${from.absolute.path} not found');
    exit(1);
  }
  if (to.existsSync()) to.deleteSync(recursive: true);
  to.createSync(recursive: true);
  var n = 0;
  for (final f in from.listSync().whereType<File>()) {
    final name = f.uri.pathSegments.last;
    if (!RegExp(r'\.(json|jpe?g|png)$').hasMatch(name)) continue;
    f.copySync('${to.path}/$name');
    n++;
  }
  stdout.writeln('Copied $n files to ${to.path}');
}
