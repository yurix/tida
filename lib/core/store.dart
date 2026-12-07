import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

class LibraryStore extends GeneratedDatabase {
  LibraryStore({bool demo = false, QueryExecutor? executor})
    : super(executor ?? driftDatabase(name: demo ? 'tida_demo' : 'tida'));

  @override
  int get schemaVersion => 5;

  @override
  Iterable<TableInfo<Table, dynamic>> get allTables => [];

  Future<void> createAssets() async {
    await customStatement('''
      CREATE TABLE assets (
        id TEXT PRIMARY KEY, category TEXT NOT NULL, captured INTEGER NOT NULL,
        bytes INTEGER NOT NULL, confidence REAL NOT NULL, sha TEXT, value TEXT NOT NULL
      )
    ''');
    await customStatement(
      'CREATE INDEX assets_category_date ON assets(category, captured DESC, id)',
    );
    await customStatement('CREATE INDEX assets_size ON assets(bytes DESC, id)');
    await customStatement(
      'CREATE INDEX assets_confidence ON assets(confidence DESC, id)',
    );
    await customStatement('CREATE INDEX assets_sha ON assets(sha)');
  }

  Future<void> createScanTable() async {
    await customStatement(
      'CREATE TABLE scan_assets (id TEXT PRIMARY KEY, value TEXT NOT NULL)',
    );
  }

  Future<void> createScanSeenTable() =>
      customStatement('CREATE TABLE scan_seen (id TEXT PRIMARY KEY)');

  Future<void> createGroupIndex() async {
    await customStatement(
      'CREATE TABLE exact_groups (sha TEXT PRIMARY KEY, count INTEGER NOT NULL, bytes INTEGER NOT NULL)',
    );
    await customStatement(
      'INSERT INTO exact_groups SELECT sha, COUNT(*), SUM(bytes) FROM assets WHERE sha IS NOT NULL GROUP BY sha',
    );
    await customStatement('''CREATE TRIGGER exact_group_insert AFTER INSERT ON assets WHEN NEW.sha IS NOT NULL BEGIN
      INSERT INTO exact_groups VALUES (NEW.sha, 1, NEW.bytes)
      ON CONFLICT(sha) DO UPDATE SET count = count + 1, bytes = bytes + NEW.bytes;
    END''');
    await customStatement('''CREATE TRIGGER exact_group_delete AFTER DELETE ON assets WHEN OLD.sha IS NOT NULL BEGIN
      UPDATE exact_groups SET count = count - 1, bytes = bytes - OLD.bytes WHERE sha = OLD.sha;
      DELETE FROM exact_groups WHERE sha = OLD.sha AND count = 0;
    END''');
    await customStatement(
      '''CREATE TRIGGER exact_group_update AFTER UPDATE OF sha, bytes ON assets
      WHEN OLD.sha IS NOT NEW.sha OR OLD.bytes != NEW.bytes BEGIN
      UPDATE exact_groups SET count = count - 1, bytes = bytes - OLD.bytes WHERE sha = OLD.sha;
      DELETE FROM exact_groups WHERE sha = OLD.sha AND count = 0;
      INSERT INTO exact_groups SELECT NEW.sha, 1, NEW.bytes WHERE NEW.sha IS NOT NULL
      ON CONFLICT(sha) DO UPDATE SET count = count + 1, bytes = bytes + NEW.bytes;
    END''',
    );
  }

  Future<List<Map<String, Object?>>> exactGroupsPage({
    int limit = 50,
    int offset = 0,
  }) async {
    final rows = await customSelect(
      'SELECT sha, count, bytes FROM exact_groups WHERE count > 1 ORDER BY bytes DESC, sha LIMIT ? OFFSET ?',
      variables: [Variable.withInt(limit), Variable.withInt(offset)],
    ).get();
    return rows.map((row) => row.data).toList();
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) async {
      await customStatement(
        'CREATE TABLE cache (id TEXT PRIMARY KEY, value TEXT NOT NULL)',
      );
      await createAssets();
      await createScanTable();
      await createScanSeenTable();
      await createGroupIndex();
    },
    onUpgrade: (_, from, to) async {
      if (from < 2) {
        await createAssets();
        final row = await customSelect(
          "SELECT value FROM cache WHERE id = 'library'",
        ).getSingleOrNull();
        if (row != null) {
          final library =
              jsonDecode(row.read<String>('value')) as Map<String, dynamic>;
          final assets = List<Map<String, dynamic>>.from(
            library.remove('items') ?? [],
          );
          for (final item in assets) {
            await _upsert(item);
          }
          await customStatement(
            "UPDATE cache SET value = ? WHERE id = 'library'",
            [jsonEncode(library)],
          );
        }
      }
      if (from < 3) await createScanTable();
      if (from < 4) await createGroupIndex();
      if (from < 5) await createScanSeenTable();
    },
  );

  Future<void> _upsert(Map<String, dynamic> item) => customStatement(
    '''INSERT INTO assets
        (id, category, captured, bytes, confidence, sha, value)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET category=excluded.category, captured=excluded.captured,
        bytes=excluded.bytes, confidence=excluded.confidence, sha=excluded.sha, value=excluded.value''',
    [
      item['id'],
      item['category'] ?? 'Outros',
      item['date'] ?? 0,
      item['size'] ?? 0,
      item['confidence'] ?? 0.0,
      item['sha'],
      jsonEncode(item),
    ],
  );

  Future<List<Map<String, dynamic>>> page({
    String? category,
    String sort = 'date',
    int limit = 100,
    int offset = 0,
  }) async {
    final column = switch (sort) {
      'size' => 'bytes',
      'confidence' => 'confidence',
      _ => 'captured',
    };
    final rows = await customSelect(
      'SELECT value FROM assets ${category == null ? '' : 'WHERE category = ?'} '
      'ORDER BY $column DESC, id ASC LIMIT ? OFFSET ?',
      variables: [
        if (category != null) Variable.withString(category),
        Variable.withInt(limit),
        Variable.withInt(offset),
      ],
    ).get();
    return rows
        .map(
          (row) =>
              jsonDecode(row.read<String>('value')) as Map<String, dynamic>,
        )
        .toList();
  }

  Future<Map<String, dynamic>> beginScan() async {
    late Map<String, dynamic> session;
    await transaction(() async {
      session = await read('session');
      if (session['active'] != true) {
        await customStatement('DELETE FROM scan_assets');
        session = {'active': true, 'done': 0, 'total': 0};
      }
      await customStatement('DELETE FROM scan_seen');
      session['resumeAutomatically'] = true;
      await customStatement('INSERT OR REPLACE INTO cache VALUES (?, ?)', [
        'session',
        jsonEncode(session),
      ]);
    });
    return session;
  }

  Future<void> setScanResumeMode(bool automatic) async {
    await transaction(() async {
      final session = await read('session');
      if (session['active'] != true) return;
      session['resumeAutomatically'] = automatic;
      await customStatement('INSERT OR REPLACE INTO cache VALUES (?, ?)', [
        'session',
        jsonEncode(session),
      ]);
    });
  }

  Future<Map<String, dynamic>> stagedAsset(String id) async {
    final row = await customSelect(
      'SELECT value FROM scan_assets WHERE id = ?',
      variables: [Variable.withString(id)],
    ).getSingleOrNull();
    return row == null
        ? {}
        : jsonDecode(row.read<String>('value')) as Map<String, dynamic>;
  }

  /// Loads staged (scan_assets) and published (assets) records for [ids]
  /// in two queries, so resuming a scan does not hit the database per item.
  Future<
    ({
      Map<String, Map<String, dynamic>> staged,
      Map<String, Map<String, dynamic>> published,
    })
  >
  assetsFor(List<String> ids) async {
    final staged = <String, Map<String, dynamic>>{};
    final published = <String, Map<String, dynamic>>{};
    if (ids.isEmpty) return (staged: staged, published: published);
    final marks = List.filled(ids.length, '?').join(',');
    final vars = [for (final id in ids) Variable.withString(id)];
    for (final (table, target) in [
      ('scan_assets', staged),
      ('assets', published),
    ]) {
      final rows = await customSelect(
        'SELECT id, value FROM $table WHERE id IN ($marks)',
        variables: vars,
      ).get();
      for (final row in rows) {
        target[row.read<String>('id')] =
            jsonDecode(row.read<String>('value')) as Map<String, dynamic>;
      }
    }
    return (staged: staged, published: published);
  }

  Future<Map<String, dynamic>> asset(String id) async {
    final row = await customSelect(
      'SELECT value FROM assets WHERE id = ?',
      variables: [Variable.withString(id)],
    ).getSingleOrNull();
    return row == null
        ? {}
        : jsonDecode(row.read<String>('value')) as Map<String, dynamic>;
  }

  Future<void> publishScan() async {
    await transaction(() async {
      await customStatement(
        'DELETE FROM scan_assets WHERE id NOT IN (SELECT id FROM scan_seen)',
      );
      await customStatement(
        'DELETE FROM assets WHERE id NOT IN (SELECT id FROM scan_assets)',
      );
      await customStatement("""
        INSERT INTO assets (id, category, captured, bytes, confidence, sha, value)
        SELECT id, COALESCE(json_extract(value,'\$.category'),'Outros'),
          COALESCE(json_extract(value,'\$.date'),0), COALESCE(json_extract(value,'\$.size'),0),
          COALESCE(json_extract(value,'\$.confidence'),0), json_extract(value,'\$.sha'), value
        FROM scan_assets WHERE true
        ON CONFLICT(id) DO UPDATE SET category=excluded.category, captured=excluded.captured,
          bytes=excluded.bytes, confidence=excluded.confidence, sha=excluded.sha, value=excluded.value
      """);
      await customStatement('DELETE FROM scan_assets');
      await customStatement('DELETE FROM scan_seen');
      await customStatement('INSERT OR REPLACE INTO cache VALUES (?, ?)', [
        'session',
        jsonEncode({'active': false}),
      ]);
    });
  }

  /// Persists completed work atomically while retaining the published library.
  Future<void> saveScanBatch(
    List<Map<String, dynamic>> items,
    int total,
    int done,
  ) async {
    await transaction(() async {
      for (final item in items) {
        await customStatement(
          'INSERT OR REPLACE INTO scan_assets VALUES (?, ?)',
          [item['id'], jsonEncode(item)],
        );
        await customStatement('INSERT OR REPLACE INTO cache VALUES (?, ?)', [
          'asset/${item['id']}',
          jsonEncode(item),
        ]);
        await customStatement('INSERT OR IGNORE INTO scan_seen VALUES (?)', [
          item['id'],
        ]);
      }
      await customStatement('INSERT OR REPLACE INTO cache VALUES (?, ?)', [
        'session',
        jsonEncode({
          'active': true,
          'done': done,
          'total': total,
          'resumeAutomatically': true,
        }),
      ]);
    });
  }

  Future<Map<String, dynamic>> read(String id) async {
    final row = await customSelect(
      'SELECT value FROM cache WHERE id=?',
      variables: [Variable.withString(id)],
    ).getSingleOrNull();
    final value = row == null
        ? <String, dynamic>{}
        : jsonDecode(row.read<String>('value')) as Map<String, dynamic>;
    if (id == 'library') {
      final rows = await customSelect('SELECT value FROM assets').get();
      if (row == null && rows.isEmpty) return value;
      value['items'] = rows
          .map((row) => jsonDecode(row.read<String>('value')))
          .toList();
    }
    return value;
  }

  Future<void> updateAssets(List<Map<String, dynamic>> items) async {
    await transaction(() async {
      for (final item in items) {
        await _upsert(item);
      }
    });
  }

  Future<void> removeAssets(
    List<String> ids,
    Map<String, dynamic> preferences,
  ) async {
    await transaction(() async {
      for (final id in ids) {
        await customStatement('DELETE FROM assets WHERE id = ?', [id]);
        await customStatement('DELETE FROM cache WHERE id = ?', ['asset/$id']);
      }
      await customStatement('INSERT OR REPLACE INTO cache VALUES (?, ?)', [
        'library',
        jsonEncode(preferences),
      ]);
    });
  }

  /// Updates settings without rewriting the image catalog.
  Future<void> savePreferences(Map<String, dynamic> preferences) async {
    await customStatement('INSERT OR REPLACE INTO cache VALUES (?, ?)', [
      'library',
      jsonEncode(preferences),
    ]);
  }

  Future<void> save(String id, Object value) async {
    if (id != 'library') {
      await customStatement('INSERT OR REPLACE INTO cache VALUES (?,?)', [
        id,
        jsonEncode(value),
      ]);
      return;
    }
    final library = Map<String, dynamic>.from(value as Map);
    final items = List<Map<String, dynamic>>.from(
      library.remove('items') ?? [],
    );
    await transaction(() async {
      await customStatement(
        'CREATE TEMP TABLE IF NOT EXISTS current_assets (id TEXT PRIMARY KEY)',
      );
      await customStatement('DELETE FROM current_assets');
      for (final item in items) {
        await _upsert(item);
        await customStatement('INSERT INTO current_assets VALUES (?)', [
          item['id'],
        ]);
      }
      await customStatement(
        'DELETE FROM assets WHERE id NOT IN (SELECT id FROM current_assets)',
      );
      await customStatement('INSERT OR REPLACE INTO cache VALUES (?,?)', [
        id,
        jsonEncode(library),
      ]);
    });
  }
}
