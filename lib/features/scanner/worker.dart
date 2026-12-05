import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'analysis.dart';
import 'visual.dart';

/// Serializes CPU-intensive work on a reusable isolate.
class AnalysisWorker {
  AnalysisWorker._(this._isolate, this._requests, this._responses) {
    _responses.listen((message) {
      final response = message as List<dynamic>;
      final completer = _pending.remove(response[0] as int);
      if (response[2] == null) {
        completer?.complete(response[1]);
      } else {
        completer?.completeError(StateError(response[2] as String));
      }
    });
  }

  final Isolate _isolate;
  final SendPort _requests;
  final ReceivePort _responses;
  final Map<int, Completer<dynamic>> _pending = {};
  int _nextId = 0;

  static Future<AnalysisWorker> start() async {
    final ready = ReceivePort();
    final responses = ReceivePort();
    final isolate = await Isolate.spawn(_run, [
      ready.sendPort,
      responses.sendPort,
    ]);
    final port = await ready.first as SendPort;
    ready.close();
    return AnalysisWorker._(isolate, port, responses);
  }

  Future<dynamic> _submit(String operation, Object value) {
    final id = _nextId++;
    final result = Completer<dynamic>();
    _pending[id] = result;
    _requests.send([id, operation, value]);
    return result.future;
  }

  Future<String> sha256(String path) async =>
      await _submit('sha', path) as String;
  Future<Map<String, dynamic>> metrics(Uint8List bytes) async =>
      Map<String, dynamic>.from(await _submit('metrics', bytes) as Map);

  void close() {
    _isolate.kill(priority: Isolate.immediate);
    _responses.close();
    for (final completer in _pending.values) {
      completer.completeError(StateError('Análise encerrada'));
    }
    _pending.clear();
  }

  static void _run(List<SendPort> ports) {
    final requests = ReceivePort();
    ports[0].send(requests.sendPort);
    requests.listen((message) async {
      final request = message as List<dynamic>;
      try {
        final Object value = request[1] == 'sha'
            ? await digest(request[2] as String)
            : visualMetrics(request[2] as Uint8List);
        ports[1].send([request[0], value, null]);
      } catch (error) {
        ports[1].send([request[0], null, error.toString()]);
      }
    });
  }
}
