import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:tida/core/store.dart';
import 'package:tida/features/scanner/scan.dart';
import 'package:tida/main.dart';

class ScanStore implements LibraryStore {
  Map<String, dynamic> session = {};
  @override
  Future<Map<String, dynamic>> read(String id) async =>
      id == 'session' ? session : {};
  @override
  Future<void> setScanResumeMode(bool automatic) async {
    session['resumeAutomatically'] = automatic;
  }

  @override
  Future<void> savePreferences(Map<String, dynamic> preferences) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('retoma sessão automática ao reabrir o aplicativo', (
    tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('tida/local'),
          (_) async => null,
        );
    final store = ScanStore()
      ..session = {
        'active': true,
        'done': 8,
        'total': 10,
        'resumeAutomatically': true,
      };
    var attempts = 0;
    Future<void> run(
      LibraryStore _,
      void Function(int, int) progress,
      bool Function() paused,
    ) async {
      attempts++;
      progress(10, 10);
      store.session = {'active': false};
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          database.overrideWithValue(store),
          libraryPermissionProvider.overrideWithValue(
            () async => PermissionState.authorized,
          ),
          scanTaskProvider.overrideWithValue(run),
        ],
        child: const Tida(),
      ),
    );
    await tester.pumpAndSettle();
    expect(attempts, 1);
    expect(store.session['active'], false);
  });

  testWidgets('ao desbloquear, retoma automaticamente o progresso salvo', (
    tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('tida/local'),
          (_) async => null,
        );
    final store = ScanStore();
    final finishCurrentItem = Completer<void>();
    var attempts = 0;
    Future<void> run(
      LibraryStore _,
      void Function(int, int) progress,
      bool Function() paused,
    ) async {
      attempts++;
      if (attempts == 1) {
        progress(8, 10);
        await finishCurrentItem.future;
        if (paused()) {
          store.session = {'active': true, 'done': 8, 'total': 10};
          throw const ScanPaused();
        }
      }
      progress(10, 10);
      store.session = {'active': false};
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          database.overrideWithValue(store),
          libraryPermissionProvider.overrideWithValue(
            () async => PermissionState.authorized,
          ),
          scanTaskProvider.overrideWithValue(run),
        ],
        child: const Tida(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Analisar biblioteca'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Analisar biblioteca'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Autorizar e analisar'));
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    finishCurrentItem.complete();
    await tester.pump();
    await tester.pump();
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('Autorizar e analisar'), findsOneWidget);
  });

  testWidgets('oferece retomada ao abrir uma sessão interrompida', (
    tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('tida/local'),
          (_) async => null,
        );
    final store = ScanStore()
      ..session = {'active': true, 'done': 8, 'total': 10};
    await tester.pumpWidget(
      ProviderScope(
        overrides: [database.overrideWithValue(store)],
        child: const Tida(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Analisar biblioteca'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Analisar biblioteca'));
    await tester.pumpAndSettle();
    expect(find.text('Retomar análise'), findsOneWidget);
    expect(find.text('8 de 10 imagens analisadas'), findsOneWidget);
  });

  testWidgets('pausa, mostra progresso salvo e retoma a análise', (
    tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('tida/local'),
          (_) async => null,
        );
    final store = ScanStore();
    final finishCurrentItem = Completer<void>();
    var attempts = 0;
    Future<void> run(
      LibraryStore _,
      void Function(int, int) progress,
      bool Function() paused,
    ) async {
      attempts++;
      progress(8, 10);
      if (attempts == 1) {
        await finishCurrentItem.future;
        if (paused()) {
          store.session = {'active': true, 'done': 8, 'total': 10};
          throw const ScanPaused();
        }
      }
      progress(10, 10);
      store.session = {'active': false};
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          database.overrideWithValue(store),
          libraryPermissionProvider.overrideWithValue(
            () async => PermissionState.authorized,
          ),
          scanTaskProvider.overrideWithValue(run),
        ],
        child: const Tida(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Analisar biblioteca'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Analisar biblioteca'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Autorizar e analisar'));
    await tester.pump();
    expect(find.text('8 de 10 imagens analisadas'), findsOneWidget);
    await tester.tap(find.text('Pausar análise'));
    await tester.pump();
    expect(find.text('Pausando…'), findsOneWidget);
    finishCurrentItem.complete();
    await tester.pumpAndSettle();
    expect(find.text('Retomar análise'), findsOneWidget);
    expect(find.text('8 de 10 imagens analisadas'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(attempts, 1);
    await tester.tap(find.text('Retomar análise'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('Autorizar e analisar'), findsOneWidget);
  });
}
