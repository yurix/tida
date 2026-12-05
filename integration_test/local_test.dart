import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:image/image.dart' as img;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const local = MethodChannel('tida/local');
  testWidgets('capacidade do volume e OCR offline', (_) async {
    final storage = await local.invokeListMethod<int>('storage');
    expect(storage, hasLength(2));
    expect(storage!.first, greaterThan(0));
    expect(storage.last, inInclusiveRange(0, storage.first));
    final image = img.Image(width: 640, height: 240);
    img.fill(image, color: img.ColorRgb8(255, 255, 255));
    img.drawString(
      image,
      'TIDA LOCAL',
      font: img.arial48,
      x: 45,
      y: 60,
      color: img.ColorRgb8(0, 0, 0),
    );
    final rows = await local.invokeListMethod<dynamic>(
      'ocr',
      Uint8List.fromList(img.encodePng(image)),
    );
    expect(rows!.map((r) => r[0]).join(' ').toUpperCase(), contains('TIDA'));
  });
}
