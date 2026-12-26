import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/models/cod_pending.dart';
import 'package:ezzy_delivery/models/hub_batch.dart';
import 'package:ezzy_delivery/services/api_exception.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/state/cod_reconcile_provider.dart';
import 'package:ezzy_delivery/state/hub_batches_provider.dart';

/// A mock whose COD/hub reads fail, to exercise error paths.
class _FailingApi extends MockApiService {
  @override
  Future<CodPending> getPendingCod() async =>
      throw const ApiException(ApiErrorKind.server, 'boom');
  @override
  Future<List<HubBatch>> getHubBatches() async =>
      throw const ApiException(ApiErrorKind.server, 'boom');
}

void main() {
  group('CodReconcileProvider', () {
    test('load populates pending tasks', () async {
      final p = CodReconcileProvider(MockApiService());
      await p.load();
      expect(p.isLoading, isFalse);
      expect(p.error, isNull);
      expect(p.tasks.length, greaterThanOrEqualTo(2));
    });

    test('toggle + submitSelected(single) removes the settled task', () async {
      final p = CodReconcileProvider(MockApiService());
      await p.load();
      final first = p.tasks.first.taskId;
      p.toggle(first);
      expect(p.selected, contains(first));
      final ok = await p.submitSelected();
      expect(ok, isTrue);
      expect(p.lastResult, isNotNull);
      expect(p.tasks.any((t) => t.taskId == first), isFalse);
      expect(p.selected, isEmpty);
    });

    test('selectAll + submitSelected(bulk) empties the list', () async {
      final p = CodReconcileProvider(MockApiService());
      await p.load();
      p.selectAll();
      expect(p.selected.length, p.tasks.length);
      final ok = await p.submitSelected(paymentMethod: 'bank');
      expect(ok, isTrue);
      expect(p.tasks, isEmpty);
    });

    test('submitSelected refreshes the pending headline after a partial settle', () async {
      final p = CodReconcileProvider(MockApiService());
      await p.load();
      expect(double.parse(p.pending!.totalPendingCod), greaterThan(300)); // 300.50 seeded
      final first = p.tasks.first.taskId;
      p.toggle(first);
      await p.submitSelected();
      // One task remains, and the headline total reflects only that task.
      expect(p.tasks.length, 1);
      expect(double.parse(p.pending!.totalPendingCod),
          closeTo(double.parse(p.tasks.first.codCollectedAmount), 0.001));
    });

    test('submitSelected with nothing selected is a no-op returning false', () async {
      final p = CodReconcileProvider(MockApiService());
      await p.load();
      final ok = await p.submitSelected();
      expect(ok, isFalse);
    });

    test('load surfaces an error message on failure', () async {
      final p = CodReconcileProvider(_FailingApi());
      await p.load();
      expect(p.error, isNotNull);
      expect(p.tasks, isEmpty);
    });
  });

  group('HubBatchesProvider', () {
    test('load populates batches', () async {
      final p = HubBatchesProvider(MockApiService());
      await p.load();
      expect(p.isLoading, isFalse);
      expect(p.batches.length, greaterThanOrEqualTo(1));
    });

    test('accept advances an assigned batch to accepted', () async {
      final p = HubBatchesProvider(MockApiService());
      await p.load();
      final assigned = p.batches.firstWhere((b) => b.status == 'assigned');
      await p.accept(assigned.id);
      expect(p.batches.firstWhere((b) => b.id == assigned.id).status, 'accepted');
    });

    test('advance sets the given status', () async {
      final p = HubBatchesProvider(MockApiService());
      await p.load();
      final assigned = p.batches.firstWhere((b) => b.status == 'assigned');
      await p.accept(assigned.id);
      await p.advance(assigned.id, 'in_progress');
      expect(p.batches.firstWhere((b) => b.id == assigned.id).status, 'in_progress');
    });

    test('advance returns the server status string', () async {
      final p = HubBatchesProvider(MockApiService());
      await p.load();
      final assigned = p.batches.firstWhere((b) => b.status == 'assigned');
      await p.accept(assigned.id);
      final returned = await p.advance(assigned.id, 'in_progress');
      expect(returned, 'in_progress');
    });

    test('load surfaces an error message on failure', () async {
      final p = HubBatchesProvider(_FailingApi());
      await p.load();
      expect(p.error, isNotNull);
      expect(p.batches, isEmpty);
    });
  });
}
