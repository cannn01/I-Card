import 'package:flutter_test/flutter_test.dart';
import 'package:icard/features/cards/card_design.dart';
import 'package:image/image.dart' as image;

void main() {
  test('Crops a mobile cover to the selected aspect without retaining its old dimensions', () async {
    final source = image.Image(width: 300, height: 200, numChannels: 3);
    source.clear(image.ColorRgb8(80, 100, 170));
    final cropped = await cropCardImage(image.encodeJpg(source), 2.4, 0, 1, 1);
    final decoded = image.decodeJpg(cropped)!;
    expect(decoded.width, 300);
    expect(decoded.height, 125);
  });
}
