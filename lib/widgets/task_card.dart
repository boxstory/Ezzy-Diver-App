import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/order.dart';
import '../state/orders_provider.dart';
import '../state/duty_provider.dart';
import '../theme.dart';
import 'status_badge.dart';
import 'dialogs.dart';
import 'fmt.dart';

class TaskCard extends StatelessWidget {
  const TaskCard({super.key, required this.order});
  final Order order;

  /// Uses exact coordinates when the backend sends them, otherwise the address.
  Future<void> _openMap(String address, GeoPoint? at) async {
    final q = at != null ? '${at.lat},${at.lng}' : Uri.encodeComponent(address);
    final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$q');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// Turn-by-turn directions in Google Maps (gap B5).
  Future<void> _navigate(String address, GeoPoint? at) async {
    final dest = at != null ? '${at.lat},${at.lng}' : Uri.encodeComponent(address);
    final uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$dest&travelmode=driving');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _callRecipient(String phone) async {
    await launchUrl(Uri(scheme: 'tel', path: phone));
  }

  Future<void> _call(BuildContext context, Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Update failed. Please try again.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.read<OrdersProvider>();
    final ez = context.ez;
    final muted = Theme.of(context).textTheme.bodyMedium?.copyWith(color: ez.textMuted);
    final pickup = '${order.pickupAddress}, ${order.pickupCity}';
    final dropoff = '${order.address}, ${order.city}';
    final n = order.itemCount;

    // Inherit the unified card treatment (soft elevation in light, border in
    // dark, radiusMd) from CardTheme instead of a hardcoded heavy elevation.
    return Card(
      // TEMP DIAGNOSTIC — remove after confirming new code runs in emulator.
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Colors.red, width: 4),
      ),
      child: Padding(
        padding: const EdgeInsets.all(EzzyColors.cardPadding),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(order.id, style: TextStyle(color: Colors.yellow.shade800, fontWeight: FontWeight.w600)),
            Row(mainAxisSize: MainAxisSize.min, children: [
              if (order.pendingSync)
                const Padding(
                  padding: EdgeInsets.only(right: 6),
                  child: Tooltip(message: 'Waiting to sync', child: Icon(Icons.cloud_upload, size: 18, color: Colors.orange)),
                ),
              StatusBadge(status: order.status),
            ]),
          ]),
          const Divider(height: 24),
          const _Label('FROM'),
          _Row(Icons.place, pickup, onTap: () => _openMap(pickup, order.pickupLocation)),
          _Row(Icons.schedule, 'Pickup: ${order.pickupWindow.display()}', style: muted),
          const SizedBox(height: 12),
          const _Label('TO'),
          _Row(Icons.person, order.recipientName,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          if (order.recipientPhone != null && order.recipientPhone!.isNotEmpty)
            _Row(Icons.phone, order.recipientPhone!, onTap: () => _callRecipient(order.recipientPhone!)),
          _Row(Icons.place, dropoff, onTap: () => _openMap(dropoff, order.location)),
          _Row(Icons.schedule, 'Delivery: ${order.deliveryWindow.display()}', style: muted),
          _Row(Icons.inventory_2, '$n item${n == 1 ? '' : 's'}', style: muted),
          if (order.collect != null)
            _Row(Icons.payments, 'Collect ${qar(order.collect!.amount)}',
                style: TextStyle(color: Colors.amber.shade800, fontWeight: FontWeight.w700)),
          if (order.refund != null)
            _Row(Icons.undo, 'Refund ${qar(order.refund!.amount)}',
                style: TextStyle(color: Colors.blue.shade700, fontWeight: FontWeight.w600)),
          if (order.note != null && order.note!.isNotEmpty)
            _Row(Icons.sticky_note_2, order.note!, style: muted),
          if (order.status.isActive)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.navigation),
                label: Text(order.status == OrderStatus.inProgress ? 'Navigate to customer' : 'Navigate to pickup'),
                onPressed: () => order.status == OrderStatus.inProgress
                    ? _navigate(dropoff, order.location)
                    : _navigate(pickup, order.pickupLocation),
              ),
            ),
          if (order.failureReason != null) ...[
            const Divider(height: 24),
            const Text('Failure Reason:', style: TextStyle(color: Colors.red, fontWeight: FontWeight.w600, fontSize: 12)),
            Text(order.failureReason!),
          ],
          if (order.proofOfDelivery != null) ...[
            const Divider(height: 24),
            const Text('Proof of Delivery:', style: TextStyle(color: Colors.green, fontWeight: FontWeight.w600, fontSize: 12)),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(height: 180, child: _ProofImage(order)),
            ),
          ],
          // Postponed orders can be resumed, too (the web version left them stuck).
          if (order.status == OrderStatus.pending || order.status == OrderStatus.inProgress || order.status == OrderStatus.postponed) ...[
            const Divider(height: 24),
            Row(children: [
              if (order.status != OrderStatus.inProgress)
                Expanded(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.play_circle),
                    label: const Text('Start Delivery'),
                    onPressed: () => _call(context, () => p.start(order.id)),
                  ),
                ),
              if (order.status == OrderStatus.inProgress) ...[
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Colors.green.shade600, foregroundColor: Colors.white),
                    icon: const Icon(Icons.check_circle),
                    label: const Text('Delivered'),
                    onPressed: () async {
                      final duty = context.read<DutyProvider>();
                      final r = await showProofDialog(context, order);
                      if (r == null || !context.mounted) return;
                      final fix = await duty.locationFix();
                      if (!context.mounted) return;
                      _call(context, () => p.deliver(order.id, File(r.photoPath),
                          receivedBy: r.receivedBy,
                          otp: r.otp,
                          codCollected: r.codCollected,
                          collectedAmount: r.collectedAmount,
                          paymentMethod: r.paymentMethod,
                          paymentSplit: r.paymentSplit,
                          paymentReference: r.paymentReference,
                          feeUnpaidReason: r.feeUnpaidReason,
                          refundPaid: r.refundPaid,
                          refundAmount: r.refundAmount,
                          signaturePath: r.signaturePath,
                          lat: r.lat ?? fix?.lat,
                          lng: r.lng ?? fix?.lng));
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Colors.red.shade600, foregroundColor: Colors.white),
                    icon: const Icon(Icons.cancel),
                    label: const Text('Failed'),
                    onPressed: () async {
                      final duty = context.read<DutyProvider>();
                      final r = await showFailureDialog(context, order);
                      if (r == null || !context.mounted) return;
                      final fix = await duty.locationFix();
                      if (!context.mounted) return;
                      _call(context, () => p.fail(order.id, r.reason,
                          reasonCode: r.reasonCode,
                          photoPath: r.photoPath,
                          lat: fix?.lat,
                          lng: fix?.lng));
                    },
                  ),
                ),
              ],
              if (order.status != OrderStatus.postponed) ...[
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: 'Postpone Delivery',
                  icon: const Icon(Icons.calendar_month),
                  onPressed: () async {
                    final r = await showPostponeDialog(context, order);
                    if (r != null && context.mounted) _call(context, () => p.postpone(order.id, r));
                  },
                ),
              ],
            ]),
          ],
        ]),
      ),
    );
  }

}

/// The signed `proofUrl` changes on every response and expires after 7 days
/// (BACKEND_CHANGES §1e), so the image is keyed on the stable
/// `order.id:updatedAt` — not the URL — to keep the widget (and any image
/// cache) from reloading on every list refresh. If the link has expired and
/// the image fails to load, it asks OrdersProvider for a fresh page exactly
/// once, which returns a newly signed URL.
class _ProofImage extends StatefulWidget {
  const _ProofImage(this.order);
  final Order order;
  @override
  State<_ProofImage> createState() => _ProofImageState();
}

class _ProofImageState extends State<_ProofImage> {
  bool _refreshed = false;

  @override
  Widget build(BuildContext context) {
    final src = widget.order.proofOfDelivery!;
    final key = ValueKey('${widget.order.id}:${widget.order.updatedAt}');
    if (!src.startsWith('http')) {
      return Image.file(File(src), key: key, fit: BoxFit.cover);
    }
    return Image.network(
      src,
      key: key,
      fit: BoxFit.cover,
      errorBuilder: (ctx, _, __) {
        if (!_refreshed) {
          _refreshed = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) context.read<OrdersProvider>().fetch(silent: true);
          });
        }
        return const Icon(Icons.broken_image);
      },
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(text,
            style: TextStyle(
                fontSize: 11,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w700,
                color: context.ez.textMuted)),
      );
}

class _Row extends StatelessWidget {
  const _Row(this.icon, this.text, {this.style, this.onTap});
  final IconData icon;
  final String text;
  final TextStyle? style;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final ez = context.ez;
    final t = Text(text, style: onTap != null
        ? TextStyle(decoration: TextDecoration.underline, decorationColor: ez.textStrong, color: ez.textStrong)
        : (style ?? TextStyle(color: ez.textStrong)));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 18, color: ez.textFaint),
        const SizedBox(width: 10),
        Expanded(child: onTap != null ? InkWell(onTap: onTap, child: t) : t),
      ]),
    );
  }
}
