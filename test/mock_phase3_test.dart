import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/api_exception.dart';

void main() {
  late MockApiService api;
  setUp(() => api = MockApiService());

  test('getPendingCod returns non-empty demo data with a summed total', () async {
    final p = await api.getPendingCod();
    expect(p.tasks.length, greaterThanOrEqualTo(2));
    expect(p.count, p.tasks.length);
    expect(double.parse(p.totalPendingCod), greaterThan(0));
  });

  test('submitCod removes the settled task from pending', () async {
    final before = await api.getPendingCod();
    final task = before.tasks.first;
    final res = await api.submitCod(task.taskId);
    expect(res.tasksSettled, 1);
    expect(res.codAmount, task.codCollectedAmount);
    final after = await api.getPendingCod();
    expect(after.tasks.any((t) => t.taskId == task.taskId), isFalse);
    expect(after.count, before.count - 1);
  });

  test('submitCodBulk settles all listed tasks and empties pending', () async {
    final before = await api.getPendingCod();
    final ids = before.tasks.map((t) => t.taskId).toList();
    final res = await api.submitCodBulk(ids, paymentMethod: 'bank');
    expect(res.tasksSettled, ids.length);
    final after = await api.getPendingCod();
    expect(after.tasks, isEmpty);
  });

  test('getTransaction and getSettlement return detail objects', () async {
    final t = await api.getTransaction('TXN-1001');
    expect(t.code, 'TXN-1001');
    expect(t.notes, isNotNull);
    final s = await api.getSettlement('STL-1');
    expect(s.code, 'STL-1');
    expect(s.transactions, isNotEmpty);
    expect(s.totalDeliveryCharges, isNotNull);
  });

  test('hub batches: list, detail, accept advances status, update sets status', () async {
    final batches = await api.getHubBatches();
    expect(batches.length, greaterThanOrEqualTo(1));
    final assigned = batches.firstWhere((b) => b.status == 'assigned');

    final detail = await api.getHubBatch(assigned.id);
    expect(detail.orders, isNotEmpty);

    await api.acceptHubBatch(assigned.id);
    expect((await api.getHubBatch(assigned.id)).status, 'accepted');

    final newStatus = await api.updateHubBatchStatus(assigned.id, 'in_progress');
    expect(newStatus, 'in_progress');
    expect((await api.getHubBatch(assigned.id)).status, 'in_progress');
  });

  test('acceptHubBatch on a non-assigned batch throws validation', () async {
    final accepted = (await api.getHubBatches()).firstWhere((b) => b.status == 'accepted');
    await expectLater(
      api.acceptHubBatch(accepted.id),
      throwsA(predicate((e) => e is ApiException && e.kind == ApiErrorKind.validation)),
    );
  });

  test('profile exposes parsed vehicles and documents', () async {
    final p = await api.getProfile();
    expect(p.vehicles, isNotEmpty);
    expect(p.vehicles.first.vehicleType, isNotEmpty);
    expect(p.documents.length, greaterThanOrEqualTo(2));
    expect(p.documentCount, p.documents.length);
  });

  test('uploadDocument returns an action', () async {
    final action = await api.uploadDocument(documentType: 'QID', documentNo: '123');
    expect(action, isNotEmpty);
  });
}
