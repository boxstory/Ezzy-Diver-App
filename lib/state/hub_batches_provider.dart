import 'package:flutter/foundation.dart';
import '../models/hub_batch.dart';
import '../services/api_exception.dart';
import '../services/api_service.dart';

/// Backs the hub pickup batches screen: lists batches, accepts an assigned
/// batch, and advances a batch's status. Each mutation reloads the list.
class HubBatchesProvider extends ChangeNotifier {
  HubBatchesProvider(this._api);
  final ApiService _api;

  List<HubBatch> batches = const [];
  bool isLoading = false;
  bool isBusy = false;
  String? error;

  Future<void> load() async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      batches = await _api.getHubBatches();
    } on ApiException catch (e) {
      error = e.userMessage;
      batches = const [];
    } catch (_) {
      error = 'Could not load hub batches.';
      batches = const [];
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> accept(int id) => _mutate(() => _api.acceptHubBatch(id));

  Future<bool> advance(int id, String status) =>
      _mutate(() => _api.updateHubBatchStatus(id, status));

  Future<bool> _mutate(Future<void> Function() action) async {
    isBusy = true;
    error = null;
    notifyListeners();
    try {
      await action();
      await load();
      return true;
    } on ApiException catch (e) {
      error = e.userMessage;
      return false;
    } catch (_) {
      error = 'Could not update the batch.';
      return false;
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }
}
