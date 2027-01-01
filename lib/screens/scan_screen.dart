import 'package:material_ui/material_ui.dart';
import '../widgets/motion.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';
import '../models/order.dart';
import '../state/orders_provider.dart';
import '../theme.dart';
import '../widgets/fleet/fleet_widgets.dart';
import '../widgets/notification_bell.dart';
import '../widgets/open_job_card.dart';
import '../widgets/parcel_return_card.dart';
import '../widgets/task_card.dart';

/// Scan tab: scan a label or type an order number or name. The result is the
/// order's own card, with the one action that applies to it now.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});
  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _scanWithCamera() async {
    final code = await scanLabel(context);
    if (!mounted || code == null) return;
    setState(() {
      _controller.text = code;
      _query = code;
    });
  }

  @override
  Widget build(BuildContext context) {
    final orders = context.watch<OrdersProvider>();
    final assigned = orders.assigned;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan'),
        actions: const [NotificationBell(), SizedBox(width: 4)],
      ),
      body: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FleetCard(
              title: 'Scan a pickup',
              icon: Icons.qr_code_scanner,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Enter an order code or recipient to look it up.',
                      style: TextStyle(color: context.ez.textMuted, fontSize: 13.5)),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        textInputAction: TextInputAction.search,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.qr_code_2),
                          hintText: 'Order code or name',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: (v) => setState(() => _query = v),
                        onSubmitted: (v) => setState(() => _query = v),
                      ),
                    ),
                    if (_query.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.clear),
                        tooltip: 'Clear',
                        onPressed: () => setState(() {
                          _controller.clear();
                          _query = '';
                        }),
                      ),
                  ]),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      icon: const Icon(Icons.qr_code_scanner),
                      label: const Text('Scan with camera'),
                      onPressed: _scanWithCamera,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_query.trim().isNotEmpty)
              ScanResult(_query, matchNames: true),
            if (_query.trim().isEmpty) ...[
              const SectionHeader('Assigned pickups'),
              if (assigned.isEmpty)
                FleetCard(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text('No assigned orders right now.',
                        style: TextStyle(color: context.ez.textMuted)),
                  ),
                )
              else
                FleetCard(
                  child: Column(children: [
                    for (final o in assigned)
                      FleetListItem(
                        icon: Icons.inventory_2,
                        title: o.recipientName.isEmpty ? o.displayNumber : o.recipientName,
                        subtitle: '${o.displayNumber} · ${o.statusLabel}',
                        onTap: () => setState(() {
                          _controller.text = o.displayNumber;
                          _query = o.displayNumber;
                        }),
                      ),
                  ]),
                ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

/// Opens the camera and returns the first code read, or null when closed.
Future<String?> scanLabel(BuildContext context) async {
  final code = await Navigator.of(context).push<String>(
    EzzyPageRoute(builder: (_) => const _CameraScanPage(), fullscreenDialog: true),
  );
  final c = code?.trim() ?? '';
  return c.isEmpty ? null : c;
}

/// Scans a label, then shows its card with Take, Accept or Start, as the PWA's
/// "Scan package" buttons do. Nothing is taken until the driver taps.
Future<void> scanAndShow(BuildContext context) async {
  final code = await scanLabel(context);
  if (code == null || !context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: false,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => SafeArea(
      child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 16), child: ScanResult(code)),
    ),
  );
}

/// Scans a parcel to bring back, then asks to hand it in.
Future<void> scanToHandIn(BuildContext context) async {
  final code = await scanLabel(context);
  if (code == null || !context.mounted) return;
  final parcel = OrdersProvider.matchParcel(code, context.read<OrdersProvider>().toReturn);
  if (parcel != null && !parcel.handedIn) return confirmHandIn(context, parcel);
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(parcel == null
          ? 'This parcel is not on your list to bring back.'
          : 'Already handed in. Waiting for staff to scan it.')));
}

/// The card for a scanned or typed code: one of the driver's own orders first,
/// then an open job. Asks the server once more before saying there is none.
class ScanResult extends StatefulWidget {
  const ScanResult(this.code, {super.key, this.matchNames = false});
  final String code;

  /// Typed text may also be a customer's name; a label never is.
  final bool matchNames;

  @override
  State<ScanResult> createState() => _ScanResultState();
}

class _ScanResultState extends State<ScanResult> {
  @override
  void initState() {
    super.initState();
    final p = context.read<OrdersProvider>();
    if (!widget.matchNames && _find(p) == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => p.fetch(silent: true));
    }
  }

  static const _most = 5;

  /// Several orders can match a name or part of a number. Show them all: the
  /// first one alone could be the wrong customer's.
  Widget? _find(OrdersProvider p) {
    var mine = OrdersProvider.matchCodes(widget.code, p.orders);
    final open = mine.isEmpty
        ? OrdersProvider.matchCodes(widget.code, [for (final j in p.openJobs) j.order])
        : const <Order>[];
    if (mine.isEmpty && open.isEmpty && widget.matchNames) {
      final q = widget.code.trim().toLowerCase();
      mine = p.orders.where((o) => o.recipientName.toLowerCase().contains(q)).toList();
    }
    // Work still to do comes before finished orders.
    mine = [...mine.where((o) => o.status.isActive), ...mine.where((o) => !o.status.isActive)];
    final ids = {for (final o in open) o.id};
    final cards = <Widget>[
      for (final o in mine) TaskCard(key: ValueKey(o.id), order: o),
      for (final j in p.openJobs)
        if (ids.contains(j.order.id)) OpenJobCard(j, key: ValueKey(j.taskId)),
    ];
    if (cards.length < 2) return cards.firstOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
          cards.length > _most
              ? '${cards.length} orders match, showing $_most. Type more to narrow it down.'
              : '${cards.length} orders match. Check the number on the parcel.',
          style: TextStyle(fontWeight: FontWeight.w700, color: context.ez.textStrong)),
      for (final c in cards.take(_most)) ...[const SizedBox(height: 12), c],
    ]);
  }

  @override
  Widget build(BuildContext context) =>
      _find(context.watch<OrdersProvider>()) ?? const FleetCard(child: _EmptyResult());
}

class _EmptyResult extends StatelessWidget {
  const _EmptyResult();
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Icon(Icons.search_off, color: context.ez.textFaint),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('No matching order in your list.', style: TextStyle(color: context.ez.textMuted)),
              Text('It is not in New jobs either.', style: TextStyle(color: context.ez.textMuted, fontSize: 12.5)),
            ]),
          ),
        ]),
      );
}

/// Full-screen live camera scanner. Pops the first decoded barcode/QR value.
class _CameraScanPage extends StatefulWidget {
  const _CameraScanPage();
  @override
  State<_CameraScanPage> createState() => _CameraScanPageState();
}

class _CameraScanPageState extends State<_CameraScanPage> {
  final _controller = MobileScannerController();
  bool _handled = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    final code = capture.barcodes
        .map((b) => b.rawValue)
        .firstWhere((v) => v != null && v.trim().isNotEmpty, orElse: () => null);
    if (code == null) return;
    _handled = true;
    Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan code'),
        actions: [
          IconButton(
            tooltip: 'Torch',
            icon: const Icon(Icons.flashlight_on),
            onPressed: () => _controller.toggleTorch(),
          ),
          IconButton(
            tooltip: 'Switch camera',
            icon: const Icon(Icons.cameraswitch),
            onPressed: () => _controller.switchCamera(),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (context, error, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.no_photography, size: 48, color: context.ez.textFaint),
                    const SizedBox(height: 12),
                    Text(
                        error.errorCode == MobileScannerErrorCode.permissionDenied
                            ? 'Allow the camera for EZZYGO Delivery in your phone settings to scan.'
                            : 'The camera is not available. Type the order number instead.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: context.ez.textMuted)),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Go back'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Simple viewfinder guide.
          IgnorePointer(
            child: Center(
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  border: Border.all(color: EzzyColors.gold, width: 3),
                  borderRadius: BorderRadius.circular(EzzyColors.radiusMd),
                ),
              ),
            ),
          ),
          const Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.only(bottom: 40),
              child: Text('Point the camera at the package barcode',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }
}
