import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'analysis.dart';

final _cosines = List.generate(
  8,
  (k) => List.generate(32, (n) => math.cos(math.pi * (2 * n + 1) * k / 64)),
);

Map<String, dynamic> visualMetrics(Uint8List bytes) {
  final image = img.decodeImage(bytes);
  if (image == null) return {};
  final square = img.copyResize(
    image,
    width: 32,
    height: 32,
    interpolation: img.Interpolation.average,
  );
  final horizontal = List.generate(
    32,
    (y) => List.generate(8, (k) {
      double sum = 0;
      for (var x = 0; x < 32; x++) {
        sum += square.getPixel(x, y).luminance * _cosines[k][x];
      }
      return sum;
    }),
  );
  final coefficients = List.generate(64, (index) {
    double sum = 0;
    for (var y = 0; y < 32; y++) {
      sum += horizontal[y][index % 8] * _cosines[index ~/ 8][y];
    }
    return sum;
  });
  final sorted = coefficients.skip(1).toList()..sort();
  var hash = BigInt.zero;
  for (final value in coefficients) {
    hash = (hash << 1) | (value > sorted[31] ? BigInt.one : BigInt.zero);
  }
  // Normalize the shorter side (keeping the aspect ratio) so sharpness is
  // comparable between thumbnails of different sizes and proportions.
  final short = math.min(image.width, image.height);
  final scaled = short <= 64
      ? image
      : img.copyResize(
          image,
          width: image.width <= image.height ? 64 : null,
          height: image.width <= image.height ? null : 64,
          interpolation: img.Interpolation.average,
        );
  double sum = 0, squares = 0;
  int count = 0;
  for (var y = 1; y < scaled.height - 1; y++) {
    for (var x = 1; x < scaled.width - 1; x++) {
      final lap =
          scaled.getPixel(x - 1, y).luminance +
          scaled.getPixel(x + 1, y).luminance +
          scaled.getPixel(x, y - 1).luminance +
          scaled.getPixel(x, y + 1).luminance -
          4 * scaled.getPixel(x, y).luminance;
      sum += lap;
      squares += lap * lap;
      count++;
    }
  }
  return {
    'ph': hash.toRadixString(16).padLeft(16, '0'),
    'dh': differenceHash(bytes),
    'sharpness': count == 0 ? 0 : squares / count - math.pow(sum / count, 2),
  };
}

String? visualCategory(List<dynamic> rows, int width, int height) {
  if (rows.isEmpty) return null;
  final statusBar = rows.any(
    (r) => r[1] < 0.12 && RegExp(r'\b\d{1,2}:\d{2}\b|\d{1,3}%').hasMatch(r[0]),
  );
  // Phones (≥1.55) and tablets (≥1.3), portrait or landscape; the clock or
  // battery near the top edge is what identifies a screen capture.
  final long = math.max(width, height), short = math.min(width, height);
  if (short > 0 && long >= short * 1.3 && statusBar && rows.length >= 3) {
    return 'Screenshots';
  }
  if (rows.length > 8) return null;
  final captions = rows
      .where((row) => row[1] < 0.25 || row[2] > 0.75)
      .map((row) => row[0].toString().toLowerCase())
      .join(' ')
      .replaceAll(RegExp(r'\s+'), ' ');
  final phrase = RegExp(
    r'\b(?:quando (?:eu|voc[eê]|vc)|when you|me when|my face when|minha cara quando|aquele momento (?:em )?que)(?![\wÀ-ÿ])'
    r'|\b(?:ningu[eé]m|pov)\s*:'
    r'|\b(?:expectativa.{0,32}realidade|expectation.{0,32}reality)\b',
  );
  return phrase.hasMatch(captions) ? 'Memes' : null;
}
