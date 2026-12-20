import 'package:flutter/foundation.dart';
import '../models/cod_pending.dart';
import '../models/cod_submit_result.dart';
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

  bool get hasSelection => selected.isNotEmpty;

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
    if (ids.isEmpty) return false;
    isSubmitting = true;
    error = null;
    notifyListeners();
    try {
      lastResult = ids.length == 1
          ? await _api.submitCod(ids.first, paymentMethod: paymentMethod, notes: notes)
          : await _api.submitCodBulk(ids, paymentMethod: paymentMethod, notes: notes);
      selected.clear();
      // Re-fetch so the task list AND the headline total reflect the server's
      // post-settlement state (spec: "Success → snackbar + refresh").
      isSubmitting = false;
      await load();
      return true;
    } on ApiException catch (e) {
      error = e.userMessage;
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
