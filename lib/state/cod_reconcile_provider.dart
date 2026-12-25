import 'package:flutter/foundation.dart';
import '../models/cod_pending.dart';
import '../models/cod_submit_result.dart';
import '../models/json_utils.dart';
import '../services/api_exception.dart';
import '../services/api_service.dart';

/// An amount as a driver types it: digits with at most 2 decimals. Blank is none.
final _typedAmount = RegExp(r'^\d{1,9}(\.\d{1,2})?$');

bool isTypedAmount(String text) => text.trim().isEmpty || _typedAmount.hasMatch(text.trim());

/// Why [parts] (method: amount) cannot be the split of [total], in words for the
/// driver; null when it can.
String? codSplitProblem(Map<String, String> parts, String total) {
  if (!parts.values.every(isTypedAmount)) return 'Enter amounts like 250.00.';
  if (sumMoney(parts.values) != sumMoney([total])) return 'The parts must add up to the total.';
  if (!aboveZero(parts['cash'] ?? '0')) return 'The cash part must be more than zero.';
  if (!parts.entries.any((e) => e.key != 'cash' && aboveZero(e.value))) {
    return 'Enter the part the customer paid electronically.';
  }
  return null;
}

/// Backs the COD reconciliation screen: lists pending COD tasks, tracks a
/// selection, and submits the selected tasks (single or bulk) to the office.
class CodReconcileProvider extends ChangeNotifier {
  CodReconcileProvider(this._api);
  final ApiService _api;

  /// The last list the server sent; null when the last load failed.
  CodPending? pending;
  List<CodPendingTask> tasks = const [];
  final Set<int> selected = {};
  bool isLoading = false;
  bool isSubmitting = false;
  String? error;
  CodSubmitResult? lastResult;

  /// Cash handed in by the last submit: what the server deposited, or the amount
  /// shown when it did not say.
  String submittedAmount = '0.00';

  /// The electronic payments the last hand-in closed, kept for its slip.
  List<CodElectronicItem> lastElectronicItems = const [];
  Map<String, String> lastElectronicTotals = const {};

  Map<String, String>? _split;

  /// The driver's correction to the one ticked order, {method: amount}, not sent yet.
  Map<String, String>? get split => _split;

  bool get hasSelection => selected.isNotEmpty;

  /// Nothing may be sent while the list is changing or a hand-in is on its way.
  bool get isBusy => isLoading || isSubmitting;

  /// Cash to hand in for one order, with the split if it has one.
  String cashOf(CodPendingTask t) => _cashOf(t, _splitOf(t));

  /// The electronic part(s) of one order, with the split if it has one.
  List<CodLeg> legsOf(CodPendingTask t) => _legsOf(t, _splitOf(t));

  Map<String, String>? _splitOf(CodPendingTask t) => selected.contains(t.taskId) ? _split : null;

  static String _cashOf(CodPendingTask t, Map<String, String>? split) =>
      split?['cash'] ?? t.cashAmount ?? t.codCollectedAmount;

  static List<CodLeg> _legsOf(CodPendingTask t, Map<String, String>? split) => split == null
      ? t.legs
      : [
          for (final e in split.entries)
            if (e.key != 'cash')
              CodLeg(
                method: e.key,
                amount: e.value,
                reference: t.legs.where((l) => l.method == e.key).firstOrNull?.reference ?? '',
              ),
        ];

  Iterable<CodPendingTask> get _ticked => tasks.where((t) => selected.contains(t.taskId));

  /// Cash for the ticked orders.
  String get selectedAmount => sumMoney(_ticked.map(cashOf));

  /// Refunds paid at the door that the next hand-in takes off; '0.00' when none.
  String get doorRefunds => sumMoney([pending?.doorRefunds ?? '0']);

  /// What the server will deposit. Negative: the office pays the driver.
  String get amountDue => subtractMoney(selectedAmount, doorRefunds);

  /// All the electronic payments the next hand-in closes, whatever is ticked.
  List<CodElectronicItem> get electronicItems => _electronic(_split).items;

  /// Their totals by method; card is under 'card'.
  Map<String, String> get electronicTotals => _electronic(_split).totals;

  /// The server's electronic payments, with [split] in place of what it has for
  /// the ticked order, so the same money is never listed two ways.
  ({List<CodElectronicItem> items, Map<String, String> totals}) _electronic(
      Map<String, String>? split) {
    final items = pending?.electronicItems ?? const <CodElectronicItem>[];
    final totals = pending?.electronicTotals ?? const <String, String>{};
    final task = split == null ? null : _ticked.firstOrNull;
    if (task == null) return (items: items, totals: totals);
    final at = items.indexWhere((i) => i.taskId == task.taskId);
    // Its electronic part went with an earlier hand-in: not part of the next one.
    if (at < 0 && task.legs.isNotEmpty) return (items: items, totals: totals);

    final legs = _legsOf(task, split);
    final changed = Map.of(totals);
    String key(CodLeg l) => l.method == 'pos' ? 'card' : l.method;
    for (final l in at < 0 ? const <CodLeg>[] : items[at].legs) {
      changed[key(l)] = subtractMoney(changed[key(l)] ?? '0', l.amount);
    }
    for (final l in legs) {
      changed[key(l)] = sumMoney([changed[key(l)] ?? '0', l.amount]);
    }
    final item = CodElectronicItem(
      taskId: task.taskId,
      taskNumber: task.taskNumber,
      orderNumber: task.orderNumber,
      customerName: task.customerName,
      collectedAt: at < 0 ? task.codCollectedAt : items[at].collectedAt,
      legs: legs,
    );
    return (
      items: at < 0 ? [...items, item] : ([...items]..[at] = item),
      totals: changed,
    );
  }

  /// The one ticked order whose split the driver may correct, or null. An order
  /// with a refund is left to the office: its cash is no longer what was collected.
  CodPendingTask? get splitTask {
    if (selected.length != 1) return null;
    final t = _ticked.firstOrNull;
    final cash = t?.cashAmount;
    final total = t?.collectedTotal;
    if (t == null || cash == null || total == null || !aboveZero(total)) return null;
    final parts = sumMoney([cash, ...t.legs.map((l) => l.amount)]);
    return parts == sumMoney([total]) ? t : null;
  }

  /// Keeps [parts] as the split of the ticked order. Returns why not, or null when
  /// it is accepted. The split the server already has counts as no split.
  String? setSplit(Map<String, String> parts) {
    final t = splitTask;
    if (t == null) return 'This order cannot be split here. Ask the office.';
    final problem = codSplitProblem(parts, t.collectedTotal!);
    if (problem != null) return problem;
    final clean = _normal(parts.entries.map((e) => (e.key, e.value)));
    final stored = _normal([('cash', t.cashAmount!), ...t.legs.map((l) => (l.method, l.amount))]);
    _split = mapEquals(clean, stored) ? null : clean;
    notifyListeners();
    return null;
  }

  void clearSplit() {
    _split = null;
    notifyListeners();
  }

  /// Two decimals, zero parts left out.
  static Map<String, String> _normal(Iterable<(String, String)> parts) => {
        for (final (method, amount) in parts)
          if (aboveZero(amount)) method: sumMoney([amount]),
      };

  Future<void> load() async {
    isLoading = true;
    error = null;
    _split = null;
    notifyListeners();
    try {
      final fresh = await _api.getPendingCod();
      pending = fresh;
      tasks = List.of(fresh.tasks);
      selected.removeWhere((id) => !tasks.any((t) => t.taskId == id));
    } on ApiException catch (e) {
      _loadFailed(e.userMessage);
    } catch (_) {
      _loadFailed('Could not load pending COD.');
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Forgets the old list, so no tasks is never taken for no cash.
  void _loadFailed(String message) {
    error = message;
    pending = null;
    tasks = const [];
  }

  void toggle(int taskId) {
    if (!selected.add(taskId)) selected.remove(taskId);
    _split = null;
    notifyListeners();
  }

  void selectAll() {
    selected
      ..clear()
      ..addAll(tasks.map((t) => t.taskId));
    _split = null;
    notifyListeners();
  }

  void clearSelection() {
    selected.clear();
    _split = null;
    notifyListeners();
  }

  /// Submits the selected tasks: single endpoint for one, bulk for many.
  /// Returns true on success. Settled tasks are removed locally.
  /// [paymentSplit] defaults to [split]; it goes only with a single order.
  Future<bool> submitSelected(
      {String paymentMethod = 'cash', Map<String, String>? paymentSplit, String? notes}) async {
    final ids = selected.toList();
    if (ids.isEmpty || isBusy) return false;
    var parts = ids.length == 1 ? paymentSplit ?? _split : null;
    if (parts != null && parts.isEmpty) parts = null;
    final cash = sumMoney(_ticked.map((t) => _cashOf(t, parts)));
    return _send(
      () => ids.length == 1
          ? _api.submitCod(ids.first,
              paymentMethod: paymentMethod, paymentSplit: parts, notes: notes)
          : _api.submitCodBulk(ids, paymentMethod: paymentMethod, notes: notes),
      amount: subtractMoney(cash, doorRefunds),
      electronic: _electronic(parts),
      failure: 'Could not submit COD.',
    );
  }

  /// No cash to hand in, but electronic payments for the office to close.
  bool get canConfirm => pending != null && tasks.isEmpty && electronicItems.isNotEmpty;

  /// Confirms the electronic payments with no cash. Returns true on success.
  Future<bool> confirmElectronic({String? notes}) async {
    if (!canConfirm || isBusy) return false;
    return _send(
      () => _api.confirmElectronic(notes: notes),
      amount: '0.00',
      electronic: _electronic(null),
      failure: 'Could not confirm the payments.',
    );
  }

  Future<bool> _send(
    Future<CodSubmitResult> Function() call, {
    required String amount,
    required ({List<CodElectronicItem> items, Map<String, String> totals}) electronic,
    required String failure,
  }) async {
    isSubmitting = true;
    error = null;
    notifyListeners();
    try {
      final result = await call();
      lastResult = result;
      submittedAmount = result.cashSubmitted ?? amount;
      lastElectronicItems = electronic.items;
      lastElectronicTotals =
          result.electronicTotals.isEmpty ? electronic.totals : result.electronicTotals;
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
      error = failure;
      return false;
    } finally {
      isSubmitting = false;
      notifyListeners();
    }
  }
}
