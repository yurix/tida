import 'worker.dart';

import 'package:photo_manager/photo_manager.dart';

import 'analysis.dart';
import 'visual.dart';

import 'package:flutter/services.dart';

import '../../core/store.dart';

const permissionOption = PermissionRequestOption(
  androidPermission: AndroidPermission(
    type: RequestType.image,
    mediaLocation: false,
  ),
);

const _classificationVersion = 5;

/// The current batch was saved and can be reused in a subsequent scan.
class ScanPaused implements Exception {
  const ScanPaused();
}

Future<void> scan(
  LibraryStore store,
  void Function(int, int) progress,
  bool Function() cancelled,
) async {
  final session = await store.beginScan();
  if (cancelled()) throw const ScanPaused();
  final albums = await PhotoManager.getAssetPathList(
    type: RequestType.image,
    onlyAll: true,
  );
  if (cancelled()) throw const ScanPaused();
  if (albums.isEmpty) {
    await store.publishScan();
    return;
  }
  final album = albums.first, total = await album.assetCountAsync;
  final savedCount = ((session['done'] as int?) ?? 0).clamp(0, total);
  var analyzed = 0;
  final worker = await AnalysisWorker.start();
  try {
    for (var page = 0; ; page++) {
      final entities = await album.getAssetListPaged(page: page, size: 64);
      if (entities.isEmpty) break;
      final batch = <Item>[];
      final known = await store.assetsFor([for (final e in entities) e.id]);
      for (final e in entities) {
        if (cancelled()) {
          await store.saveScanBatch(
            batch,
            total,
            analyzed > savedCount ? analyzed : savedCount,
          );
          throw const ScanPaused();
        }
        final stamp = e.modifiedDateTime.millisecondsSinceEpoch;
        final original = known.published[e.id] ?? <String, dynamic>{};
        final staged = known.staged[e.id] ?? <String, dynamic>{};
        // Records staged in this session were already fully analyzed, even
        // when the file was not local (no sha); reuse them on resume.
        final stagedValid =
            staged['version'] == _classificationVersion &&
            staged['stamp'] == stamp;
        final prior = stagedValid
            ? staged
            : original.isNotEmpty &&
                  original['version'] == _classificationVersion &&
                  original['stamp'] == stamp
            ? Map<String, dynamic>.of(original)
            : await store.read('asset/${e.id}');
        if (original.isNotEmpty) {
          prior['manualProtection'] = original['manualProtection'];
          if (original['manual'] == true) {
            prior.addAll({
              'manual': true,
              'category': original['category'],
              'confidence': 1.0,
              'source': 'Manual',
            });
          }
        }
        if (stagedValid ||
            (prior['version'] == _classificationVersion &&
                prior['stamp'] == stamp &&
                prior['sha'] != null)) {
          final item = {
            ...prior,
            'protected': e.isFavorite || prior['manualProtection'] == true,
          };

          batch.add(item);
        } else {
          final name = await e.titleAsync;
          final item = <String, dynamic>{
            'id': e.id,
            'width': e.width,
            'height': e.height,
            'album': e.relativePath,
            'version': _classificationVersion,
            'name': name,
            'stamp': stamp,
            'date': e.createDateTime.millisecondsSinceEpoch,
            'pixels': e.width * e.height,
            'category': prior['manual'] == true
                ? prior['category']
                : classify(
                    name,
                    e.relativePath ?? '',
                    await e.mimeTypeAsync ?? '',
                    subtype: e.subtype,
                  ),
            'manual': prior['manual'] == true,
            'manualProtection': prior['manualProtection'] == true,
            'protected': e.isFavorite || prior['manualProtection'] == true,
            'size': 0,
          };
          if (await e.isLocallyAvailable()) {
            final file = await e.originFile;
            if (file != null) {
              item['size'] = await file.length();
              final path = file.path;
              item['sha'] = await worker.sha256(path);
              final animated = await animatedGif(path);
              if (animated != null) {
                item['animated'] = animated;
                if (item['manual'] != true) item['category'] = 'GIFs';
              }
              if (item['manual'] != true &&
                  (item['category'] == 'Outros' ||
                      item['category'] == 'Fotos')) {
                final fields = await const MethodChannel('tida/local')
                    .invokeMapMethod<String, dynamic>('fileMetadata', path);
                final category = embeddedCategory(fields ?? {});
                if (category != null) {
                  item['category'] = category;
                  item['source'] = 'EXIF';
                  item['confidence'] = 0.85;
                }
              }
            }
            final thumb = await e.thumbnailDataWithSize(
              const ThumbnailSize(96, 96),
            );
            if (thumb != null) {
              item.addAll(await worker.metrics(thumb));
              if (item['category'] == 'Outros' && item['manual'] != true) {
                final preview = await e.thumbnailDataWithSize(
                  const ThumbnailSize(1024, 1024),
                );
                if (preview != null) {
                  final rows = await const MethodChannel('tida/local')
                      .invokeListMethod<dynamic>('ocr', preview);
                  final category = visualCategory(
                    rows ?? [],
                    e.width,
                    e.height,
                  );
                  if (category != null) {
                    item['category'] = category;
                    item['source'] = 'OCR local';
                    item['confidence'] = 0.72;
                  }
                }
              }
            }
          }
          item['source'] ??= item['manual'] == true ? 'Manual' : 'Metadados';
          item['confidence'] ??= item['manual'] == true
              ? 1.0
              : item['category'] == 'Outros'
              ? 0.0
              : 0.9;
          batch.add(item);
        }
        analyzed++;
        progress(analyzed > savedCount ? analyzed : savedCount, total);
      }
      await store.saveScanBatch(
        batch,
        total,
        analyzed > savedCount ? analyzed : savedCount,
      );
    }
    if (cancelled()) throw const ScanPaused();
    await store.publishScan();
    return;
  } finally {
    worker.close();
  }
}
