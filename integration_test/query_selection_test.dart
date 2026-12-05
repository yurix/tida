import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tida/main.dart';

import 'review_test.dart' show DemoStore;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('seleção por categoria mantém exceções individuais', (
    tester,
  ) async {
    expect(demo, true);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [database.overrideWithValue(DemoStore())],
        child: const Tida(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Categorias').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fotos').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Alternar seleção de todas'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Remover · 4 ·'), findsOneWidget);
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Remover · 3 ·'), findsOneWidget);
  });
}
