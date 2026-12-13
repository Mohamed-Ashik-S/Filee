// A form of several pages is scanned into one tall picture, pages one under another
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:fillyyy/scan.dart';

void main() {
  test('pages are stacked at the same width, top to bottom', () {
    final red = img.Image(width: 600, height: 800)..clear(img.ColorRgb8(255, 0, 0));
    final blue = img.Image(width: 2400, height: 1200)..clear(img.ColorRgb8(0, 0, 255));
    final out = img.decodeJpg(stackPages([img.encodeJpg(red), img.encodeJpg(blue)]))!;
    expect(out.width, 1200);
    expect(out.height, 1600 + 600); // 600x800 grows to 1200x1600, 2400x1200 shrinks to 1200x600
    expect(out.getPixel(600, 800).r > 200, true, reason: 'page 1 on top');
    expect(out.getPixel(600, 1900).b > 200, true, reason: 'page 2 under it');
  });
}
