import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;

const categories = ['Fotos', 'Screenshots', 'Memes', 'GIFs', 'Outros'];
String classify(String name, String path, String mime) {
  final source = '$path/$name'.toLowerCase();
  if (mime == 'image/gif' || name.toLowerCase().endsWith('.gif')) return 'GIFs';
  if (RegExp(r'screenshot|screen.?shot|captura de tela').hasMatch(source)) {
    return 'Screenshots';
  }
  if (RegExp(r'(^|/)memes?/').hasMatch(source)) return 'Memes';
  final folder = path.toLowerCase().replaceAll('\\', '/');
  final imported = RegExp(
    r'(?:^|/)(?:downloads?|whatsapp[^/]*|telegram[^/]*|messenger|facebook|instagram)(?:/|$)',
  ).hasMatch(folder);
  final file = name.toLowerCase();
  if (imported || RegExp(r'[-_]wa\d{4,}\.').hasMatch(file)) return 'Outros';
  if (RegExp(r'(?:^|/)(?:camera|\d{3}apple)(?:/|$)').hasMatch(folder)) {
    return 'Fotos';
  }
  if (RegExp(
    r'^(?:img_\d{4,8}|(?:pxl_|img_|dsc_?)\d{8}[_-]\d{6,9})(?:[._-].*)?\.(?:jpe?g|heic|heif|dng)$',
  ).hasMatch(file)) {
    return 'Fotos';
  }
  return 'Outros';
}

String? embeddedCategory(Map<String, dynamic> fields) {
  final device = '${fields['Make'] ?? ''} ${fields['Model'] ?? ''}'
      .toLowerCase();
  final software = (fields['Software'] ?? '').toString().toLowerCase();
  if (RegExp(r'\b(imgflip|mematic|meme generator)\b').hasMatch(software)) {
    return 'Memes';
  }
  if (RegExp(
        r'\b(iphone|pixel|galaxy|moto(?:rola)?|redmi|oneplus)\b|\bsm-[a-z0-9]+',
      ).hasMatch(device) &&
      (fields['Model'] ?? '').toString().trim().isNotEmpty &&
      [
        fields['ExposureTime'],
        fields['FNumber'],
      ].any((v) => (double.tryParse('${v ?? ''}'.split('/').first) ?? 0) > 0)) {
    return 'Fotos';
  }
  if (RegExp(r'\b(canva|inkscape|illustrator|figma)\b').hasMatch(software)) {
    return 'Outros';
  }
  return null;
}

Future<String> digest(String path) async =>
    (await sha256.bind(File(path).openRead()).first).toString();
String? differenceHash(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  final tiny = img.copyResize(
    decoded,
    width: 9,
    height: 8,
    interpolation: img.Interpolation.average,
  );
  return List.generate(8, (y) {
    var bits = 0;
    for (var x = 0; x < 8; x++) {
      bits =
          (bits << 1) |
          (tiny.getPixel(x, y).luminance > tiny.getPixel(x + 1, y).luminance
              ? 1
              : 0);
    }
    return bits.toRadixString(16).padLeft(2, '0');
  }).join();
}

int distance(String a, String b) {
  var x = BigInt.parse(a, radix: 16) ^ BigInt.parse(b, radix: 16), n = 0;
  while (x != BigInt.zero) {
    x &= x - BigInt.one;
    n++;
  }
  return n;
}

typedef Item = Map<String, dynamic>;
int sizeOf(Iterable<Item> items) =>
    items.fold(0, (sum, i) => sum + (i['size'] as int));
String bytesLabel(int bytes) => bytes < 1000000
    ? '${(bytes / 1000).round()} kB'
    : bytes < 1000000000
    ? '${(bytes / 1000000).toStringAsFixed(1).replaceAll('.', ',')} MB'
    : '${(bytes / 1000000000).toStringAsFixed(1).replaceAll('.', ',')} GB';
List<List<Item>> groups(List<Item> items, {bool similar = false}) {
  final buckets = <String, List<List<Item>>>{};
  final exactSeen = <String>{};
  for (final item in items) {
    if (similar && item['sha'] is String && !exactSeen.add(item['sha'])) {
      continue;
    }
    final hash = item[similar ? 'dh' : 'sha'] as String?;
    if (hash == null) continue;
    final key = similar ? hash.substring(4, 8) : hash;
    final bucket = buckets.putIfAbsent(key, () => []);
    final match = bucket.reversed
        .take(64)
        .where(
          (g) =>
              !similar ||
              (g.first['sha'] != item['sha'] &&
                  distance(g.first['dh'], hash) <= 5 &&
                  (g.first['ph'] == null ||
                      item['ph'] == null ||
                      distance(g.first['ph'], item['ph']) <= 9)),
        )
        .firstOrNull;
    if (match != null) {
      match.add(item);
    } else {
      bucket.add([item]);
    }
  }
  return buckets.values
      .expand((b) => b)
      .where((g) => g.length > 1)
      .map(
        (g) => g
          ..sort((a, b) {
            if (a['protected'] != b['protected']) {
              return a['protected'] == true ? -1 : 1;
            }
            final pixels = (b['pixels'] as int).compareTo(a['pixels'] as int);
            return pixels != 0
                ? pixels
                : ((b['sharpness'] ?? 0) as num).compareTo(a['sharpness'] ?? 0);
          }),
      )
      .toList();
}

const reviewReasons = {
  'Screenshots antigos': 'Capturas guardadas há mais de seis meses.',
  'Memes antigos': 'Imagens da pasta de memes guardadas há mais de seis meses.',
  'GIFs grandes': 'Arquivos GIF com pelo menos 10 MB.',
  'Baixa resolução':
      'Imagens com menos de 0,3 megapixel. Revise o conteúdo antes de decidir.',
};
bool recommended(Item i, String rule, DateTime now) {
  if (i['protected'] == true) return false;
  final old =
      (i['date'] as int) > 0 &&
      now.millisecondsSinceEpoch - (i['date'] as int) >
          const Duration(days: 180).inMilliseconds;
  return switch (rule) {
    'Screenshots antigos' => old && i['category'] == 'Screenshots',
    'Memes antigos' => old && i['category'] == 'Memes',
    'GIFs grandes' => i['category'] == 'GIFs' && i['size'] >= 10000000,
    'Baixa resolução' => i['pixels'] > 0 && i['pixels'] < 300000,
    _ => false,
  };
}

/// Reads GIF block headers and skips compressed payloads without decoding frames.
Future<bool?> animatedGif(String path) async {
  final file = await File(path).open();
  try {
    final header = await file.read(13);
    if (header.length != 13 ||
        !const {
          'GIF87a',
          'GIF89a',
        }.contains(String.fromCharCodes(header.take(6)))) {
      return null;
    }
    Future<void> skip(int count) async =>
        file.setPosition(await file.position() + count);
    Future<void> skipTable(int flags) async {
      if (flags & 128 != 0) await skip(3 * (2 << (flags & 7)));
    }

    Future<bool> skipBlocks() async {
      while (true) {
        final count = await file.readByte();
        if (count < 0) return false;
        if (count == 0) return true;
        await skip(count);
      }
    }

    await skipTable(header[10]);
    var frames = 0;
    while (true) {
      final marker = await file.readByte();
      if (marker == 0x3b) return frames == 1 ? false : null;
      if (marker == 0x21) {
        await file.readByte();
      } else if (marker == 0x2c) {
        final descriptor = await file.read(9);
        if (descriptor.length != 9) return null;
        await skipTable(descriptor[8]);
        await file.readByte();
        frames++;
      } else {
        return null;
      }
      if (!await skipBlocks()) return null;
      if (frames >= 2) return true;
    }
  } finally {
    await file.close();
  }
}
