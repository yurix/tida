import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tida/core/store.dart';

void main() {
  test('retomada reaproveita o lote e remove itens não encontrados na nova leitura', () async {
    final store = LibraryStore(executor: NativeDatabase.memory());
    addTearDown(store.close);
    await store.beginScan();
    await store.saveScanBatch(
      [
        {'id': 'a', 'category': 'Fotos', 'size': 4, 'date': 1, 'sha': 'one'},
        {'id': 'b', 'category': 'Fotos', 'size': 5, 'date': 2, 'sha': 'two'},
      ],
      2,
      2,
    );
    await store.beginScan();
    expect((await store.stagedAsset('a'))['sha'], 'one');
    await store.saveScanBatch(
      [
        {'id': 'a', 'category': 'Fotos', 'size': 4, 'date': 1, 'sha': 'one'},
      ],
      1,
      1,
    );
    await store.publishScan();
    expect((await store.asset('a'))['sha'], 'one');
    expect(await store.asset('b'), isEmpty);
  });

  test('retomada carrega registros salvos e publicados em lote', () async {
    final store = LibraryStore(executor: NativeDatabase.memory());
    addTearDown(store.close);
    await store.beginScan();
    await store.saveScanBatch(
      [
        {'id': 'a', 'category': 'Fotos', 'size': 4, 'date': 1, 'sha': 'one'},
      ],
      1,
      1,
    );
    await store.publishScan();
    await store.beginScan();
    await store.saveScanBatch(
      [
        {'id': 'b', 'category': 'Outros', 'size': 0, 'date': 2},
      ],
      2,
      1,
    );
    final known = await store.assetsFor(['a', 'b', 'c']);
    expect(known.published.keys, ['a']);
    expect(known.staged.keys, ['b']);
    expect(known.staged['b']!['sha'], isNull);
  });

  test('catálogo preserva alterações e pagina por categoria', () async {
    final store = LibraryStore(executor: NativeDatabase.memory());
    addTearDown(store.close);
    final first = {
      'id': 'a',
      'category': 'Fotos',
      'date': 2,
      'size': 5,
      'manual': true,
    };
    final second = {'id': 'b', 'category': 'Fotos', 'date': 1, 'size': 9};
    await store.save('library', {
      'items': [first, second],
      'theme': 'dark',
    });
    expect((await store.page(category: 'Fotos', limit: 1)).single['id'], 'a');
    expect(
      (await store.page(
        category: 'Fotos',
        sort: 'size',
        limit: 1,
      )).single['id'],
      'b',
    );
    expect(
      (await store.page(category: 'Fotos', limit: 1, offset: 1)).single['id'],
      'b',
    );
    final restored = await store.read('library');
    expect(restored['theme'], 'dark');
    expect(
      (restored['items'] as List).firstWhere((i) => i['id'] == 'a')['manual'],
      true,
    );
    await store.save('library', {
      'items': [first],
    });
    expect(await store.page(category: 'Fotos'), hasLength(1));
  });
  test(
    'lotes de análise preservam resultados publicados e progresso',
    () async {
      final store = LibraryStore(executor: NativeDatabase.memory());
      addTearDown(store.close);
      await store.save('library', {
        'items': [
          {
            'id': 'old',
            'category': 'Fotos',
            'size': 5,
            'date': 1,
            'manual': true,
          },
        ],
      });
      await store.saveScanBatch(
        [
          {'id': 'new', 'category': 'Outros', 'size': 9, 'date': 2},
        ],
        20,
        1,
      );
      expect((await store.read('asset/new'))['id'], 'new');
      expect((await store.read('session'))['done'], 1);
      expect(
        ((await store.read('library'))['items'] as List).single['id'],
        'old',
      );
    },
  );
  test('publicação da análise reconcilia arquivos numa transação', () async {
    final store = LibraryStore(executor: NativeDatabase.memory());
    addTearDown(store.close);
    await store.save('library', {
      'items': [
        {'id': 'old', 'category': 'Fotos', 'size': 2, 'date': 1},
        {'id': 'keep', 'category': 'Fotos', 'size': 4, 'date': 2},
      ],
    });
    await store.beginScan();
    await store.saveScanBatch(
      [
        {
          'id': 'keep',
          'category': 'Screenshots',
          'size': 4,
          'date': 2,
          'manual': true,
        },
        {'id': 'new', 'category': 'GIFs', 'size': 10, 'date': 3},
      ],
      2,
      2,
    );
    expect(await store.page(), hasLength(2));
    expect((await store.asset('old'))['id'], 'old');
    await store.publishScan();
    expect(await store.asset('old'), isEmpty);
    expect((await store.asset('keep'))['manual'], true);
    expect((await store.asset('new'))['category'], 'GIFs');
    expect((await store.read('session'))['active'], false);
  });
  test(
    'alterações e remoções incrementais preservam outros arquivos',
    () async {
      final store = LibraryStore(executor: NativeDatabase.memory());
      addTearDown(store.close);
      final first = {'id': 'a', 'category': 'Fotos', 'size': 4, 'date': 1};
      final second = {'id': 'b', 'category': 'Fotos', 'size': 7, 'date': 2};
      await store.save('library', {
        'items': [first, second],
        'theme': 'system',
      });
      await store.updateAssets([
        {'id': 'a', 'category': 'Memes', 'size': 4, 'date': 1, 'manual': true},
      ]);
      expect((await store.asset('a'))['manual'], true);
      expect((await store.asset('b'))['category'], 'Fotos');
      await store.removeAssets(
        ['a'],
        {
          'theme': 'dark',
          'history': [
            {'count': 1},
          ],
        },
      );
      expect(await store.asset('a'), isEmpty);
      expect((await store.asset('b'))['size'], 7);
      expect((await store.read('library'))['theme'], 'dark');
    },
  );
  test(
    'índice de duplicatas acompanha inserção, alteração e remoção',
    () async {
      final store = LibraryStore(executor: NativeDatabase.memory());
      addTearDown(store.close);
      final a = {
        'id': 'a',
        'category': 'Fotos',
        'size': 4,
        'date': 1,
        'sha': 'abc',
      };
      final b = {
        'id': 'b',
        'category': 'Fotos',
        'size': 7,
        'date': 2,
        'sha': 'abc',
      };
      await store.save('library', {
        'items': [a, b],
      });
      var summaries = await store.exactGroupsPage();
      expect(summaries.single['count'], 2);
      expect(summaries.single['bytes'], 11);
      await store.updateAssets([
        {'id': 'b', 'category': 'Fotos', 'size': 9, 'date': 2, 'sha': 'abc'},
      ]);
      summaries = await store.exactGroupsPage();
      expect(summaries.single['count'], 2);
      expect(summaries.single['bytes'], 13);
      await store.updateAssets([
        {'id': 'b', 'category': 'Fotos', 'size': 9, 'date': 2, 'sha': 'xyz'},
      ]);
      expect(await store.exactGroupsPage(), isEmpty);
      await store.updateAssets([b]);
      await store.removeAssets(['a'], {});
      expect(await store.exactGroupsPage(), isEmpty);
    },
  );
  test('migração da versão 3 preserva ativos e indexa grupos', () async {
    final executor = NativeDatabase.memory(
      setup: (db) {
        db.execute(
          'CREATE TABLE cache (id TEXT PRIMARY KEY, value TEXT NOT NULL)',
        );
        db.execute(
          'CREATE TABLE assets (id TEXT PRIMARY KEY, category TEXT NOT NULL, captured INTEGER NOT NULL, bytes INTEGER NOT NULL, confidence REAL NOT NULL, sha TEXT, value TEXT NOT NULL)',
        );
        db.execute(
          'CREATE TABLE scan_assets (id TEXT PRIMARY KEY, value TEXT NOT NULL)',
        );
        db.execute(
          "INSERT INTO assets VALUES ('a','Fotos',0,10,1,'abc','{\"id\":\"a\"}')",
        );
        db.execute(
          "INSERT INTO assets VALUES ('b','Fotos',0,20,1,'abc','{\"id\":\"b\"}')",
        );
        db.execute('PRAGMA user_version = 3');
      },
    );
    final store = LibraryStore(executor: executor);
    addTearDown(store.close);
    expect((await store.exactGroupsPage()).single['bytes'], 30);
    expect((await store.asset('a'))['id'], 'a');
  });
  test(
    'reinício da varredura preserva o cache e o catálogo publicado',
    () async {
      final store = LibraryStore(executor: NativeDatabase.memory());
      addTearDown(store.close);
      await store.save('library', {
        'items': [
          {
            'id': 'old',
            'category': 'Fotos',
            'size': 3,
            'date': 1,
            'manual': true,
          },
        ],
      });
      await store.beginScan();
      expect((await store.read('session'))['active'], true);
      await store.saveScanBatch(
        [
          {
            'id': 'new',
            'category': 'Fotos',
            'size': 9,
            'date': 2,
            'sha': 'abc',
          },
        ],
        10,
        1,
      );
      await store.beginScan();
      expect((await store.read('asset/new'))['sha'], 'abc');
      expect((await store.asset('old'))['manual'], true);
      expect((await store.read('session'))['active'], true);
      expect((await store.read('session'))['done'], 1);
      expect((await store.stagedAsset('new'))['sha'], 'abc');
    },
  );
}
