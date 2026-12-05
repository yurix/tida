import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tida/core/store.dart';
import 'package:tida/main.dart';

class DemoStore implements LibraryStore {
  Map<String, dynamic> saved = {};
  @override
  Future<Map<String, dynamic>> read(String key) async => saved;
  @override
  Future<void> save(String key, Object data) async {
    saved = Map<String, dynamic>.from(data as Map);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'revisar, cancelar e confirmar a remoção de cópias de demonstração',
    (tester) async {
      expect(demo, true, reason: 'Execute com --dart-define=TIDA_DEMO=true');
      final store = DemoStore();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [database.overrideWithValue(store)],
          child: const Tida(),
        ),
      );
      await tester.pumpAndSettle();
      final group = find.text('Fotos repetidas');
      await tester.ensureVisible(group);
      await tester.tap(group);
      await tester.pumpAndSettle();
      final remove = find.widgetWithIcon(FilledButton, Icons.delete_outline);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(store.saved, isEmpty);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remover'));
      await tester.pumpAndSettle();
      expect(store.saved['items'], hasLength(3));
      expect(store.saved['history'].first['count'], 15);
    },
  );
}
