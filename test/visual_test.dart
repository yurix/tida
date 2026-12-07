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
  test('screenshot do iOS pelo subtipo do sistema', () {
    expect(
      classify('IMG_1234.PNG', '', 'image/png', subtype: 4),
      'Screenshots',
    );
    expect(classify('IMG_1234.PNG', '', 'image/png'), 'Outros');
  });

  test('EXIF de câmera de qualquer fabricante indica foto', () {
    const capture = {'ExposureTime': '1/120', 'FNumber': '1.8'};
    expect(
      embeddedCategory({'Make': 'Xiaomi', 'Model': '2201117TG', ...capture}),
      'Fotos',
    );
    expect(
      embeddedCategory({'Make': 'Canon', 'Model': 'EOS R6', ...capture}),
      'Fotos',
    );
    expect(embeddedCategory({'Make': 'Xiaomi', 'Model': ''}), isNull);
    expect(embeddedCategory({'Make': 'Xiaomi', 'Model': '2201117TG'}), isNull);
  });

  test('screenshot de tablet e na horizontal', () {
    final rows = [
      ['14:05', 0.02, 0.04],
      ['Ajustes', 0.2, 0.3],
      ['Wi-Fi', 0.4, 0.5],
    ];
    expect(visualCategory(rows, 1668, 2388), 'Screenshots');
    expect(visualCategory(rows, 2400, 1080), 'Screenshots');
    expect(visualCategory(rows, 1000, 1000), isNull);
  });

  test('baixa resolução ignora GIFs e animações', () {
    final now = DateTime(2026);
    Item item(String category, {bool animated = false}) => {
      'category': category,
      'pixels': 10000,
      'protected': false,
      'date': 0,
      'size': 1,
      'animated': animated,
    };
    expect(recommended(item('Outros'), 'Baixa resolução', now), isTrue);
    expect(recommended(item('GIFs'), 'Baixa resolução', now), isFalse);
    expect(
      recommended(item('Outros', animated: true), 'Baixa resolução', now),
      isFalse,
    );
  });

  test('semelhantes diferindo fora do trecho antigo são agrupados', () {
    // Differ by 2 bits inside bits 16..31, which the old 16-bit bucket used.
    final items = [
      {
        'id': 'a',
        'sha': '1',
        'dh': '0123456789abcdef',
        'pixels': 10,
        'size': 1,
        'protected': false,
      },
      {
        'id': 'b',
        'sha': '2',
        'dh': '0123c56789abcdef',
        'pixels': 10,
        'size': 1,
        'protected': false,
      },
    ];
    expect(groups(items, similar: true), hasLength(1));
  });

  test('agrupa por encadeamento entre membros semelhantes', () {
    Item photo(String id, String dh) => {
      'id': id,
      'sha': id,
      'dh': dh,
      'pixels': 10,
      'size': 1,
      'protected': false,
    };
    // a~b (4 bits), b~c (4 bits), a and c differ by 8 bits.
    final g = groups([
      photo('a', '0000000000000000'),
      photo('b', '000000000000000f'),
      photo('c', '00000000000000ff'),
    ], similar: true);
    expect(g, hasLength(1));
    expect(g.first, hasLength(3));
  });

  test('cópia original e maior é a mantida', () {
    final g = groups([
      {
        'id': 'wa',
        'sha': 's',
        'album': 'WhatsApp/Media',
        'pixels': 10,
        'size': 900,
        'protected': false,
      },
      {
        'id': 'cam',
        'sha': 's',
        'album': 'DCIM/Camera',
        'pixels': 10,
        'size': 500,
        'protected': false,
      },
      {
        'id': 'big',
        'sha': 's',
        'album': 'Pictures',
        'pixels': 10,
        'size': 800,
        'protected': false,
      },
    ]);
    expect(g.first.map((i) => i['id']), ['big', 'cam', 'wa']);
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
