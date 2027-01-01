import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../models/order.dart';
import 'api_exception.dart';
import 'api_service.dart';
import 'secure_cache.dart';

/// A change the driver made that the server has not confirmed yet.
class PendingAction {
  final String id;
  final String orderId;
  final String type; // start | deliver | fail | postpone | edit_location
  final Map<String, dynamic> data;
  final DateTime createdAt;

  /// The driver who made it; only that driver's sign-in may send it. Null in work
  /// queued before this was recorded.
  final String? owner;
  const PendingAction(this.id, this.orderId, this.type, this.data, this.createdAt, [this.owner]);

  PendingAction ownedBy(String driverId) => PendingAction(id, orderId, type, data, createdAt, driverId);

  Map<String, dynamic> toJson() => {
        'id': id,
        'orderId': orderId,
        'type': type,
        'data': data,
        'createdAt': createdAt.toIso8601String(),
        if (owner != null) 'owner': owner,
      };

  factory PendingAction.fromJson(Map<String, dynamic> j) => PendingAction(
        j['id'] as String,
        j['orderId'] as String,
        j['type'] as String,
        (j['data'] as Map).cast<String, dynamic>(),
        DateTime.parse(j['createdAt'] as String),
        j['owner'] as String?,
      );

  /// The payment split is stored as a JSON string so it survives SharedPreferences;
  /// accept a Map too, defensively. Empty/absent → null.
  static Map<String, String>? _splitFrom(Object? raw) {
    Object? decoded = raw;
    if (raw is String) {
      if (raw.isEmpty) return null;
      decoded = jsonDecode(raw);
    }
    if (decoded is Map && decoded.isNotEmpty) {
      return decoded.map((k, v) => MapEntry(k.toString(), v.toString()));
    }
    return null;
  }

  Future<Order> run(ApiService api) => switch (type) {
        'start' => api.updateOrderStatus(orderId, OrderStatus.inProgress),
        'deliver' => api.addProofOfDelivery(orderId, File(data['path'] as String),
            receivedBy: data['receivedBy'] as String?,
            otp: data['otp'] as String?,
            codCollected: data['codCollected'] as bool? ?? false,
            collectedAmount: data['collectedAmount'] as String?,
            paymentMethod: data['paymentMethod'] as String?,
            paymentSplit: _splitFrom(data['paymentSplit']),
            paymentReference: data['paymentReference'] as String?,
            feeUnpaidReason: data['feeUnpaidReason'] as String?,
            refundPaid: data['refundPaid'] as bool? ?? false,
            refundAmount: data['refundAmount'] as String?,
            signaturePath: data['signaturePath'] as String?,
            lat: (data['lat'] as num?)?.toDouble(),
            lng: (data['lng'] as num?)?.toDouble()),
        'fail' => api.addFailureReason(orderId, data['reason'] as String,
            reasonCode: data['reasonCode'] as String?,
            photoPath: data['photoPath'] as String?,
            lat: (data['lat'] as num?)?.toDouble(),
            lng: (data['lng'] as num?)?.toDouble()),
        'postpone' => api.postponeOrder(orderId, DateTime.parse(data['when'] as String)),
        'edit_location' => api.editOrderLocation(orderId,
            lat: (data['lat'] as num?)?.toDouble(),
            lng: (data['lng'] as num?)?.toDouble(),
            zone: data['zone'] as String?,
            street: data['street'] as String?,
            building: data['building'] as String?,
            unit: data['unit'] as String?),
        _ => throw ApiException(ApiErrorKind.unknown, 'Unknown action $type'),
      };
}

/// Saves unsent changes on the phone so a lost signal never loses work (gap 11).
/// Actions are sent in the order they were made.
class OfflineQueue {
  OfflineQueue({Future<Directory> Function()? folder, SecureCache? cache})
      : _folder = folder ?? getApplicationSupportDirectory,
        _cache = cache ?? SecureCache();

  /// Where photos wait. The camera leaves them in a cache Android may empty.
  final Future<Directory> Function() _folder;

  /// Encrypted-at-rest store: queued actions carry delivery codes and names.
  final SecureCache _cache;
  static const _fileKeys = ['path', 'photoPath', 'signaturePath'];

  /// Orders with a change on its way right now, so it is never sent twice at once.
  final _sending = <String>{};

  static const _key = 'ezzy_pending_actions';

  /// Everything waiting on this phone, whoever made it.
  List<PendingAction>? _items;
  int _counter = 0;

  /// The signed-in driver, and the one that work without a name belongs to.
  String? _owner;
  String? _unnamedOwner;

  /// False until the stored list has really been read. While it cannot be, new
  /// changes wait in memory and nothing is written, or it would wipe the old ones.
  bool _loaded = false;
  Future<List<PendingAction>>? _loading;

  /// False when the last change is only in memory: closing the app would lose it.
  bool get saved => _saved;
  bool _saved = true;

  bool _mine(PendingAction a) => a.owner == _owner;

  /// The changes of the signed-in driver. Another driver's stay stored, unseen.
  Future<List<PendingAction>> items() async => (await _all()).where(_mine).toList();

  /// How many changes of other drivers wait on this phone.
  Future<int> othersWaiting() async => (await _all()).where((a) => !_mine(a)).length;

  /// Makes [driverId] the driver whose changes are listed and sent. Work without a
  /// name was made by [previous], the driver before. False while that could not be
  /// stored: ask again with the same [previous] next time.
  Future<bool> signIn(String driverId, {String? previous}) async {
    _owner = driverId;
    _unnamedOwner = previous ?? driverId;
    final all = await _all();
    _nameOwners(all);
    await _persist();
    return _saved;
  }

  void _nameOwners(List<PendingAction> all) {
    final owner = _unnamedOwner;
    if (owner == null) return;
    for (var i = 0; i < all.length; i++) {
      if (all[i].owner == null) all[i] = all[i].ownedBy(owner);
    }
  }

  Future<List<PendingAction>> _all() {
    if (_loaded) return Future.value(_items!);
    return _loading ??= _load().whenComplete(() => _loading = null);
  }

  Future<List<PendingAction>> _load() async {
    final String? raw;
    try {
      raw = await _cache.read(_key);
    } on SecureCacheLocked {
      return _items ??= [];
    }
    final list = <PendingAction>[];
    try {
      final decoded = raw == null ? null : jsonDecode(raw);
      if (decoded is List) {
        for (final e in decoded) {
          if (e is! Map) continue;
          try {
            list.add(PendingAction.fromJson(e.cast<String, dynamic>()));
          } catch (_) {
            // Drop a corrupt or legacy-schema entry rather than letting it throw
            // and kill all offline sync (every Start/Deliver/Fail goes through here).
          }
        }
      }
    } catch (_) {
      // Unreadable text: there is nothing to keep.
    }
    // What was done while the store could not be read comes after what was in it.
    _nameOwners(list);
    _items = [...list, ...?_items];
    _loaded = true;
    return _items!;
  }

  Future<void> _persist() async {
    await _all();
    _saved = _loaded && await _cache.write(_key, jsonEncode(_items!.map((e) => e.toJson()).toList()));
  }

  Future<PendingAction> add(String orderId, String type, Map<String, dynamic> data) async {
    final id = '${DateTime.now().microsecondsSinceEpoch}-${_counter++}';
    final a = PendingAction(id, orderId, type, await _keepFiles(id, data), DateTime.now(), _owner);
    (await _all()).add(a);
    await _persist();
    return a;
  }

  Future<void> remove(String id) async {
    final list = await _all();
    list.where((a) => a.id == id).forEach(_dropFiles);
    list.removeWhere((a) => a.id == id);
    await _persist();
  }

  Future<bool> hasPendingFor(String orderId) async => (await items()).any((a) => a.orderId == orderId);

  /// Copies the photos of a change somewhere they stay until it is sent. A photo
  /// that cannot be copied is used from where it is.
  Future<Map<String, dynamic>> _keepFiles(String id, Map<String, dynamic> data) async {
    final kept = {...data};
    for (final key in _fileKeys) {
      final path = data[key];
      if (path is! String || path.isEmpty || !File(path).existsSync()) continue;
      try {
        final dir = Directory('${(await _folder()).path}/waiting')..createSync(recursive: true);
        kept[key] = File(path).copySync('${dir.path}/$id-$key${_extension(path)}').path;
      } catch (_) {
        // Keep the camera's own file.
      }
    }
    return kept;
  }

  static String _extension(String path) {
    final name = path.split(RegExp(r'[/\\]')).last;
    final dot = name.lastIndexOf('.');
    return dot < 0 ? '' : name.substring(dot);
  }

  /// Deletes only the copies made by [_keepFiles].
  void _dropFiles(PendingAction a) {
    for (final key in _fileKeys) {
      final path = a.data[key];
      if (path is! String || !path.contains('/waiting/${a.id}-')) continue;
      try {
        File(path).deleteSync();
      } catch (_) {}
    }
  }

  /// Sends one change. A photo that is gone can never be sent: that is an answer
  /// for the driver, not something to try for ever.
  Future<Order> send(PendingAction a, ApiService api) async {
    _sending.add(a.orderId);
    try {
      return await a.run(api);
    } on FileSystemException {
      throw const ApiException(
          ApiErrorKind.validation, 'The photo is no longer on this phone. Please record it again.');
    } on IOException catch (e) {
      // Any other connection trouble (say, a Wi-Fi login page breaking the secure
      // connection) must keep the change: it can hold a delivery and its cash.
      throw ApiException(ApiErrorKind.network, '$e');
    } finally {
      _sending.remove(a.orderId);
    }
  }

  /// Drops the signed-in driver's changes. Other drivers' work stays.
  Future<void> clear() async {
    final all = await _all();
    all.where(_mine).forEach(_dropFiles);
    all.removeWhere(_mine);
    await _persist();
  }

  /// Sends queued actions in order. Stops when there is no signal. An order the
  /// server cannot save just now waits without holding up the others. Ones the
  /// server refuses for good are dropped and reported.
  Future<({List<Order> synced, List<({String orderId, String reason})> rejected})> flush(ApiService api) async {
    if (!_saved) await _persist();
    final synced = <Order>[];
    final rejected = <({String orderId, String reason})>[];
    final waiting = <String>{};
    for (final a in await items()) {
      if (!_mine(a)) break; // Another driver signed in meanwhile.
      // Later changes to an order must not overtake the first one.
      if (waiting.contains(a.orderId) || _sending.contains(a.orderId)) {
        waiting.add(a.orderId);
        continue;
      }
      try {
        synced.add(await send(a, api));
        await remove(a.id);
      } on ApiException catch (e) {
        if (e.kind == ApiErrorKind.unauthorized) break; // keep it until the driver signs in again
        if (e.kind == ApiErrorKind.server || e.kind == ApiErrorKind.rateLimited) {
          waiting.add(a.orderId);
          continue;
        }
        if (e.isRetryable) break;
        rejected.add((orderId: a.orderId, reason: e.userMessage));
        await remove(a.id);
      } catch (_) {
        // Not an ApiException: a malformed queued action that can never be
        // replayed (e.g. a missing field). Drop it so it doesn't re-fail on
        // every flush and block this order's later changes for ever.
        rejected.add((orderId: a.orderId, reason: 'It may not have been saved. Open the order and check it.'));
        await remove(a.id);
      }
    }
    return (synced: synced, rejected: rejected);
  }
}
