import 'package:flutter/foundation.dart';
import '../models/cod_pending.dart';
import '../models/cod_submit_result.dart';
import '../models/json_utils.dart';
import '../services/api_exception.dart';
import '../services/api_service.dart';

/// Backs the COD reconciliation screen: lists pending COD tasks, tracks a
/// selection, and submits the selected tasks (single or bulk) to the office.
class CodReconcileProvider extends ChangeNotifier {
  CodReconcileProvider(this._api);
  final ApiService _api;

  CodPending? pending;
  List<CodPendingTask> tasks = const [];
  final Set<int> selected = {};
  bool isLoading = false;
  bool isSubmitting = false;
  String? error;
  CodSubmitResult? lastResult;

  /// Cash handed in by the last submit: the sum of the amounts shown.
  String submittedAmount = '0.00';

  bool get hasSelection => selected.isNotEmpty;

  /// Cash for the ticked orders.
  String get selectedAmount =>
      sumMoney(tasks.where((t) => selected.contains(t.taskId)).map((t) => t.codCollectedAmount));

  Future<void> load() async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      pending = await _api.getPendingCod();
      tasks = List.of(pending!.tasks);
      selected.removeWhere((id) => !tasks.any((t) => t.taskId == id));
    } on ApiException catch (e) {
      error = e.userMessage;
      tasks = const [];
    } catch (_) {
      error = 'Could not load pending COD.';
      tasks = const [];
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  void toggle(int taskId) {
    if (!selected.add(taskId)) selected.remove(taskId);
    notifyListeners();
  }

  void selectAll() {
    selected
      ..clear()
      ..addAll(tasks.map((t) => t.taskId));
    notifyListeners();
  }

  void clearSelection() {
    selected.clear();
    notifyListeners();
  }

  /// Submits the selected tasks: single endpoint for one, bulk for many.
  /// Returns true on success. Settled tasks are removed locally.
  Future<bool> submitSelected({String paymentMethod = 'cash', String? notes}) async {
    final ids = selected.toList();
    if (ids.isEmpty || isSubmitting) return false;
    final amount = selectedAmount;
    isSubmitting = true;
    error = null;
    notifyListeners();
    try {
      lastResult = ids.length == 1
          ? await _api.submitCod(ids.first, paymentMethod: paymentMethod, notes: notes)
          : await _api.submitCodBulk(ids, paymentMethod: paymentMethod, notes: notes);
      submittedAmount = amount;
      selected.clear();
      // Re-fetch so the task list AND the headline total reflect the server's
      // post-settlement state (spec: "Success → snackbar + refresh").
      isSubmitting = false;
      await load();
      return true;
    } on ApiException catch (e) {
      if (!e.isRetryable) {
        error = e.userMessage;
        return false;
      }
      // The answer never came: the office may have it already. Show what the server
      // has now, so the same cash is not handed in twice.
      isSubmitting = false;
      await load();
      error = error == null
          ? 'No answer from the server. This list is up to date: check it before you submit again.'
          : 'No answer from the server. Open this page again when you are online, before you submit again.';
      return false;
    } catch (_) {
      error = 'Could not submit COD.';
      return false;
    } finally {
      isSubmitting = false;
      notifyListeners();
    }
  }
}
