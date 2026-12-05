import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:tida/features/scanner/analysis.dart';

void main() {
  test('SHA-256 corresponde ao vetor abc', () async {
    final dir = await Directory.systemTemp.createTemp('tida_digest');
    addTearDown(() => dir.delete(recursive: true));
    final f = await File('${dir.path}/sample').writeAsBytes(utf8.encode('abc'));
    expect(
      await digest(f.path),
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );
  });
  test('hash perceptual é estável para uma imagem uniforme', () {
    final bytes = Uint8List.fromList(
      img.encodePng(img.Image(width: 30, height: 20)),
    );
    expect(differenceHash(bytes), '0000000000000000');
  });
  test('favoritos são excluídos das sugestões por idade', () {
    final item = {'category': 'Screenshots', 'date': 1, 'protected': false};
    expect(recommended(item, 'Screenshots antigos', DateTime(2025)), true);
    item['protected'] = true;
    expect(recommended(item, 'Screenshots antigos', DateTime(2025)), false);
  });
  test('distingue GIF estático e animação pelos blocos de imagem', () async {
    final dir = await Directory.systemTemp.createTemp('tida_gif');
    addTearDown(() => dir.delete(recursive: true));
    final bytes = base64Decode(
      'R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==',
    );
    final file = await File('${dir.path}/image').writeAsBytes(bytes);
    expect(await animatedGif(file.path), false);
    final start = bytes.indexOf(0x2c);
    await file.writeAsBytes([
      ...bytes.take(bytes.length - 1),
      ...bytes.skip(start),
    ]);
    expect(await animatedGif(file.path), true);
  });
}
