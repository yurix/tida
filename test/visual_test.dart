import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:tida/features/scanner/analysis.dart';
import 'package:tida/features/scanner/visual.dart';

void main() {
  test('EXIF combina modelo e exposição e identifica software de criação', () {
    expect(
      embeddedCategory({'Model': 'iPhone 14', 'ExposureTime': '1/60'}),
      'Fotos',
    );
    expect(embeddedCategory({'Model': 'iPhone 14'}), isNull);
    expect(
      embeddedCategory({'Software': 'Mematic', 'Model': 'iPhone 14'}),
      'Memes',
    );
    expect(embeddedCategory({'Software': 'Canva'}), 'Outros');
    expect(embeddedCategory({}), isNull);
  });
  test('origem de importação prevalece sobre nome típico da câmera', () {
    expect(classify('IMG_1234.jpg', 'Download', ''), 'Outros');
    expect(classify('IMG_1234.HEIC', '', ''), 'Fotos');
    expect(classify('IMG_card.png', 'Pictures', ''), 'Outros');
    expect(classify('20261206.jpg', 'DCIM/Camera/', ''), 'Fotos');
  });
  test('uma frase de meme precisa aparecer na legenda', () {
    expect(
      visualCategory(
        [
          ['Quando você acorda', 0.1, 0.2],
        ],
        800,
        800,
      ),
      'Memes',
    );
    expect(
      visualCategory(
        [
          ['POV: segunda-feira', 0.8, 0.9],
        ],
        800,
        800,
      ),
      'Memes',
    );
    expect(
      visualCategory(
        [
          ['Manual', 0.1, 0.2],
          ['Quando você ligar o aparelho', 0.4, 0.5],
        ],
        800,
        800,
      ),
      isNull,
    );
  });
  test('texto comum não basta para sugerir meme', () {
    expect(
      visualCategory(
        [
          ['Cardápio', 0.1, 0.2],
        ],
        800,
        800,
      ),
      null,
    );
    expect(
      visualCategory(
        [
          ['Quando eu acordo', 0.1, 0.2],
        ],
        800,
        800,
      ),
      'Memes',
    );
    expect(
      visualCategory(
        [
          ['11:25', 0.01, 0.05],
          ['Menu', 0.2, 0.3],
          ['Salvar', 0.8, 0.9],
        ],
        600,
        1200,
      ),
      'Screenshots',
    );
  });
  test('pHash de 64 bits e nitidez de superfície uniforme', () {
    final sample = Uint8List.fromList(
      img.encodePng(img.Image(width: 40, height: 40)),
    );
    final metrics = visualMetrics(sample);
    expect(metrics['ph'], hasLength(16));
    expect(metrics['sharpness'], 0);
  });
  test('agrupamento e economia em 50 mil registros', () {
    final items = List.generate(
      50000,
      (i) => {
        'id': '$i',
        'sha': '${i ~/ 2}',
        'dh': ((i ~/ 2) * 2654435761).toRadixString(16).padLeft(16, '0'),
        'pixels': 10,
        'size': 100,
        'protected': false,
      },
    );
    final exact = groups(items);
    expect(exact, hasLength(25000));
    expect(sizeOf(exact.expand((g) => g.skip(1))), 2500000);
    expect(
      groups(items, similar: true).expand((g) => g).length,
      lessThanOrEqualTo(25000),
    );
  });
}
