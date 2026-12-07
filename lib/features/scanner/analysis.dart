import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;

const categories = ['Fotos', 'Screenshots', 'Memes', 'GIFs', 'Outros'];

/// iOS PHAssetMediaSubtype.photoScreenshot, exposed by photo_manager as
/// `AssetEntity.subtype` (always 0 on Android).
const iosScreenshotSubtype = 4;

String classify(String name, String path, String mime, {int subtype = 0}) {
  final source = '$path/$name'.toLowerCase();
  if (mime == 'image/gif' || name.toLowerCase().endsWith('.gif')) return 'GIFs';
  if (subtype & iosScreenshotSubtype != 0 ||
      RegExp(r'screenshot|screen.?shot|captura de tela').hasMatch(source)) {
    return 'Screenshots';
  }
  if (RegExp(r'(^|/)memes?/').hasMatch(source)) return 'Memes';
  final folder = path.toLowerCase().replaceAll('\\', '/');
  final imported = _importedFolder.hasMatch(folder);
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
  final make = (fields['Make'] ?? '').toString().trim();
  final model = (fields['Model'] ?? '').toString().trim();
  // Any camera maker plus model (phones of every brand, DSLRs) counts, as
  // long as real capture parameters are present.
  final camera =
      model.isNotEmpty &&
      (make.isNotEmpty ||
          RegExp(
            r'\b(iphone|pixel|galaxy|moto(?:rola)?|redmi|poco|oneplus|xiaomi|huawei|oppo|vivo|realme)\b|\bsm-[a-z0-9]+',
          ).hasMatch(device));
  if (camera &&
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

int _popCount(int x) {
  var n = 0;
  while (x != 0) {
    x &= x - 1;
    n++;
  }
  return n;
}

/// Hamming distance between two 64-bit hex hashes, computed on 32-bit
/// halves so it never overflows.
int distance(String a, String b) {
  final length = math.max(a.length, b.length);
  a = a.padLeft(length, '0');
  b = b.padLeft(length, '0');
  var n = 0;
  for (var i = 0; i < length; i += 8) {
    final end = math.min(length, i + 8);
    n += _popCount(
      int.parse(a.substring(i, end), radix: 16) ^
          int.parse(b.substring(i, end), radix: 16),
    );
  }
  return n;
}

const _similarDifference = 5, _similarPerceptual = 9;

/// Splits a 64-bit hex hash into [_similarDifference] + 1 bands. Two hashes
/// within [_similarDifference] bits always share at least one band
/// (pigeonhole), so indexing every band never misses a candidate pair.
List<String> _bands(String hash) {
  final bits = [
    for (final c in hash.split(''))
      int.parse(c, radix: 16).toRadixString(2).padLeft(4, '0'),
  ].join();
  const count = _similarDifference + 1;
  final size = (bits.length / count).ceil();
  return [
    for (var i = 0; i < count; i++)
      '$i:${bits.substring(i * size, math.min(bits.length, (i + 1) * size))}',
  ];
}

final _importedFolder = RegExp(
  r'(?:^|/)(?:downloads?|whatsapp[^/]*|telegram[^/]*|messenger|facebook|instagram)(?:/|$)',
);
bool _imported(Item i) => _importedFolder.hasMatch(
  (i['album'] ?? '').toString().toLowerCase().replaceAll('\\', '/'),
);

/// Orders a group so the best copy comes first: protected, more pixels,
/// original (not received/downloaded), larger file, sharper, older.
int _keeperOrder(Item a, Item b) {
  if (a['protected'] != b['protected']) {
    return a['protected'] == true ? -1 : 1;
  }
  final pixels = ((b['pixels'] ?? 0) as int).compareTo(
    (a['pixels'] ?? 0) as int,
  );
  if (pixels != 0) return pixels;
  final imported = _imported(a), otherImported = _imported(b);
  if (imported != otherImported) return imported ? 1 : -1;
  final size = ((b['size'] ?? 0) as int).compareTo((a['size'] ?? 0) as int);
  if (size != 0) return size;
  final sharp = ((b['sharpness'] ?? 0) as num).compareTo(
    (a['sharpness'] ?? 0) as num,
  );
  if (sharp != 0) return sharp;
  final ad = (a['date'] ?? 0) as int, bd = (b['date'] ?? 0) as int;
  if (ad != bd && ad > 0 && bd > 0) return ad.compareTo(bd);
  return 0;
}

bool _similar(Item a, Item b) =>
    a['sha'] != b['sha'] &&
    distance(a['dh'], b['dh']) <= _similarDifference &&
    (a['ph'] == null ||
        b['ph'] == null ||
        distance(a['ph'], b['ph']) <= _similarPerceptual);

typedef Item = Map<String, dynamic>;
int sizeOf(Iterable<Item> items) =>
    items.fold(0, (sum, i) => sum + (i['size'] as int));
String bytesLabel(int bytes) => bytes < 1000000
    ? '${(bytes / 1000).round()} kB'
    : bytes < 1000000000
    ? '${(bytes / 1000000).toStringAsFixed(1).replaceAll('.', ',')} MB'
    : '${(bytes / 1000000000).toStringAsFixed(1).replaceAll('.', ',')} GB';
List<List<Item>> groups(List<Item> items, {bool similar = false}) {
  if (!similar) {
    final bySha = <String, List<Item>>{};
    for (final item in items) {
      final sha = item['sha'];
      if (sha is String) bySha.putIfAbsent(sha, () => []).add(item);
    }
    return [
      for (final g in bySha.values)
        if (g.length > 1) g..sort(_keeperOrder),
    ];
  }
  // Similar: index every band of the difference hash and join matching
  // pairs with union-find, so a photo similar to any member joins the group.
  final candidates = <Item>[];
  final exactSeen = <String>{};
  for (final item in items) {
    if (item['dh'] is! String || (item['dh'] as String).length != 16) continue;
    if (item['sha'] is String && !exactSeen.add(item['sha'])) continue;
    candidates.add(item);
  }
  final parent = List.generate(candidates.length, (i) => i);
  int root(int i) {
    while (parent[i] != i) {
      parent[i] = parent[parent[i]];
      i = parent[i];
    }
    return i;
  }

  final buckets = <String, List<int>>{};
  for (var i = 0; i < candidates.length; i++) {
    final compared = <int>{};
    for (final band in _bands(candidates[i]['dh'])) {
      final bucket = buckets.putIfAbsent(band, () => []);
      for (final j in bucket.reversed.take(64)) {
        if (!compared.add(j) || root(i) == root(j)) continue;
        if (_similar(candidates[i], candidates[j])) parent[root(i)] = root(j);
      }
      bucket.add(i);
    }
  }
  final grouped = <int, List<Item>>{};
  for (var i = 0; i < candidates.length; i++) {
    grouped.putIfAbsent(root(i), () => []).add(candidates[i]);
  }
  return [
    for (final g in grouped.values)
      if (g.length > 1) g..sort(_keeperOrder),
  ];
}

const reviewReasons = {
  'Screenshots antigos': 'Capturas guardadas há mais de seis meses.',
  'Memes antigos': 'Imagens da pasta de memes guardadas há mais de seis meses.',
  'GIFs grandes': 'Arquivos GIF com pelo menos 10 MB.',
  'Baixa resolução': 'Imagens estáticas com menos de 0,3 megapixel, como miniaturas recebidas. Revise o conteúdo antes de decidir.',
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
    // GIFs and stickers are small on purpose; keep them out of this rule.
    'Baixa resolução' =>
      i['category'] != 'GIFs' &&
          i['animated'] != true &&
          i['pixels'] > 0 &&
          i['pixels'] < 300000,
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
