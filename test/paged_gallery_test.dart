import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tida/core/store.dart';
import 'package:tida/features/gallery/grid.dart';

void main() {
  testWidgets('galeria carrega mais itens ao rolar', (tester) async {
    final store = LibraryStore(executor: NativeDatabase.memory());
    addTearDown(store.close);
    await store.save('library', {
      'items': List.generate(
        120,
        (i) => {
          'id': '$i',
          'name': 'imagem $i',
          'category': 'Fotos',
          'date': 120 - i,
          'size': 10,
        },
      ),
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PagedGallery(
            store: store,
            category: 'Fotos',
            sort: 'date',
            group: 'Sem grupos',
            tile: (item) => Text(item['name']),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('imagem 0'), findsOneWidget);
    await tester.dragUntilVisible(
      find.text('imagem 110'),
      find.byType(CustomScrollView),
      const Offset(0, -600),
      maxIteration: 50,
    );
    await tester.pumpAndSettle();
    expect(find.text('imagem 110'), findsOneWidget);
  });
}
