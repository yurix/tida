import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tida/main.dart';
import 'package:tida/core/store.dart';

class EmptyStore implements LibraryStore {
  @override
  Future<Map<String, dynamic>> read(String id) async => {};
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('navega do painel à revisão vazia', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('tida/local'),
          (call) async => null,
        );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [database.overrideWithValue(EmptyStore())],
        child: const Tida(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('O que encontramos'), findsOneWidget);
    await tester.tap(find.text('Limpeza inteligente'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fotos repetidas'));
    await tester.pumpAndSettle();
    expect(find.text('Nenhuma repetição encontrada'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton).first).onPressed,
      isNull,
    );
  });
}
