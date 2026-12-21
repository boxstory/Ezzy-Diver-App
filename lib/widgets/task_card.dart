import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/order.dart';
import '../state/orders_provider.dart';
import '../state/duty_provider.dart';
import '../theme.dart';
import 'fleet/fleet_widgets.dart';
import 'status_badge.dart';
import 'zone_grid.dart';
import 'dialogs.dart';
import 'fmt.dart';

/// A delivery task, styled to mirror the EZZY PWA task card: a status + id
/// header, pickup/customer/dropoff blocks with quick Call / WhatsApp / Maps
/// actions, the collect & note rows, and the lifecycle action buttons.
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

  /// Opens a WhatsApp chat. wa.me needs the full international number with no
  /// '+'; Qatar local numbers are 8 digits, so prepend the 974 country code.
  Future<void> _whatsapp(String phone) async {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final intl = digits.length <= 8 ? '974$digits' : digits;
    await launchUrl(Uri.parse('https://wa.me/$intl'), mode: LaunchMode.externalApplication);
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
    final pickup = '${order.pickupAddress}, ${order.pickupCity}';
    final dropoff = '${order.address}, ${order.city}';
    final n = order.itemCount;
    final hasPhone = order.recipientPhone != null && order.recipientPhone!.isNotEmpty;
    final completed = shortDate(order.completedAt);
    final dateLabel = completed.isNotEmpty ? completed : order.deliveryWindow.display();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(EzzyColors.cardPadding),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // ── Header: status pill + order id / date ─────────────────────────
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            StatusBadge(status: order.status),
            const Spacer(),
            if (order.pendingSync)
              const Padding(
                padding: EdgeInsets.only(right: 6, top: 1),
                child: Tooltip(
                    message: 'Waiting to sync',
                    child: Icon(Icons.cloud_upload, size: 16, color: EzzyColors.warning)),
              ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(order.id,
                  style: TextStyle(
                      color: ez.textMuted, fontSize: 12.5, fontWeight: FontWeight.w700, letterSpacing: 0.2)),
              if (dateLabel.isNotEmpty)
                Text(dateLabel, style: TextStyle(color: ez.textFaint, fontSize: 11.5)),
            ]),
          ]),
          const SizedBox(height: 14),

          // ── Pickup (store) ────────────────────────────────────────────────
          _PartyRow(
            tone: FleetTone.info,
            icon: Icons.storefront,
            label: 'Pickup from',
            title: order.pickupAddress.isNotEmpty ? order.pickupAddress : pickup,
            subtitle: order.pickupWindow.display() == '-' ? null : 'Pickup ${order.pickupWindow.display()}',
            onMap: () => _openMap(pickup, order.pickupLocation),
          ),
          const SizedBox(height: 12),

          // ── Customer + quick contact ──────────────────────────────────────
          Row(children: [
            const FleetIconChip(Icons.person, tone: FleetTone.neutral),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _MiniLabel('Customer'),
                Text(order.recipientName,
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: ez.textStrong)),
              ]),
            ),
            if (hasPhone) ...[
              _CircleAction(
                icon: Icons.call,
                tone: FleetTone.info,
                tooltip: 'Call customer',
                onTap: () => _callRecipient(order.recipientPhone!),
              ),
              const SizedBox(width: 8),
              _CircleAction(
                icon: Icons.chat,
                tone: FleetTone.success,
                tooltip: 'WhatsApp',
                onTap: () => _whatsapp(order.recipientPhone!),
              ),
            ],
          ]),
          const SizedBox(height: 12),

          // ── Deliver to ────────────────────────────────────────────────────
          _PartyRow(
            tone: FleetTone.success,
            icon: Icons.location_on,
            label: 'Deliver to',
            title: dropoff,
            subtitle: order.deliveryWindow.display() == '-' ? null : 'Delivery ${order.deliveryWindow.display()}',
            onMap: () => _openMap(dropoff, order.location),
          ),
          if (order.dropoffPlace != null) ...[
            const SizedBox(height: 8),
            if (precisionChip(order.dropoffPlace!.precision) != null) ...[
              Align(alignment: Alignment.centerLeft, child: precisionChip(order.dropoffPlace!.precision)!),
              const SizedBox(height: 6),
            ],
            ZoneGrid(order.dropoffPlace!),
          ],

          const SizedBox(height: 14),
          Divider(height: 1, color: ez.surfaceBorder),
          const SizedBox(height: 12),

          // ── Items + money ─────────────────────────────────────────────────
          Row(children: [
            Icon(Icons.inventory_2_outlined, size: 16, color: ez.textFaint),
            const SizedBox(width: 6),
            Text('$n item${n == 1 ? '' : 's'}', style: TextStyle(fontSize: 13, color: ez.textMuted)),
            const Spacer(),
            if (order.collect != null)
              FleetBadge('Collect ${qar(order.collect!.amount)}', tone: FleetTone.warning),
          ]),
          if (order.refund != null) ...[
            const SizedBox(height: 8),
            Row(children: [
              Icon(Icons.undo, size: 16, color: EzzyColors.info),
              const SizedBox(width: 6),
              Text('Refund ${qar(order.refund!.amount)}',
                  style: const TextStyle(color: EzzyColors.info, fontWeight: FontWeight.w600, fontSize: 13)),
            ]),
          ],
          if (order.note != null && order.note!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: ez.isDark ? EzzyColors.darkBorder : EzzyColors.warningLight,
                borderRadius: BorderRadius.circular(EzzyColors.radiusSm),
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.sticky_note_2, size: 16, color: EzzyColors.warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(order.note!,
                      style: TextStyle(fontSize: 12.5, color: ez.textStrong)),
                ),
              ]),
            ),
          ],

          // ── Navigate (active orders) ──────────────────────────────────────
          if (order.status.isActive) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.navigation, size: 18),
                label: Text(order.status == OrderStatus.inProgress ? 'Navigate to customer' : 'Navigate to pickup'),
                onPressed: () => order.status == OrderStatus.inProgress
                    ? _navigate(dropoff, order.location)
                    : _navigate(pickup, order.pickupLocation),
              ),
            ),
          ],

          if (order.failureReason != null) ...[
            const SizedBox(height: 8),
            _CalloutBlock(
              color: EzzyColors.danger,
              title: 'Failure reason',
              child: Text(order.failureReason!, style: TextStyle(color: ez.textStrong, fontSize: 13)),
            ),
          ],
          if (order.proofOfDelivery != null) ...[
            const SizedBox(height: 10),
            _MiniLabel('Proof of delivery'),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(EzzyColors.radiusSm),
              child: SizedBox(height: 180, width: double.infinity, child: _ProofImage(order)),
            ),
          ],

          // ── Lifecycle actions ─────────────────────────────────────────────
          // Postponed orders can be resumed, too (the web version left them stuck).
          if (order.status == OrderStatus.pending ||
              order.status == OrderStatus.inProgress ||
              order.status == OrderStatus.postponed) ...[
            const SizedBox(height: 14),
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

/// A pickup/dropoff block: tone-coloured icon chip, a small label, the address
/// title, an optional time subtitle, and a compact "Maps" action.
class _PartyRow extends StatelessWidget {
  const _PartyRow({
    required this.tone,
    required this.icon,
    required this.label,
    required this.title,
    this.subtitle,
    this.onMap,
  });
  final FleetTone tone;
  final IconData icon;
  final String label;
  final String title;
  final String? subtitle;
  final VoidCallback? onMap;

  @override
  Widget build(BuildContext context) {
    final ez = context.ez;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FleetIconChip(icon, tone: tone),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _MiniLabel(label),
          Text(title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: ez.textStrong)),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(subtitle!, style: TextStyle(fontSize: 12, color: ez.textMuted)),
          ],
        ]),
      ),
      if (onMap != null) ...[
        const SizedBox(width: 8),
        TextButton.icon(
          onPressed: onMap,
          icon: const Icon(Icons.map_outlined, size: 16),
          label: const Text('Maps'),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            minimumSize: const Size(0, 32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      ],
    ]);
  }
}

/// A round, tinted quick-action button (call / WhatsApp).
class _CircleAction extends StatelessWidget {
  const _CircleAction({required this.icon, required this.tone, required this.onTap, this.tooltip});
  final IconData icon;
  final FleetTone tone;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final isDark = context.ez.isDark;
    final (Color fg, Color bg) = switch (tone) {
      FleetTone.success => (EzzyColors.success, EzzyColors.success.withValues(alpha: isDark ? 0.22 : 0.12)),
      _ => (EzzyColors.info, EzzyColors.info.withValues(alpha: isDark ? 0.22 : 0.12)),
    };
    final btn = Material(
      color: bg,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(width: 40, height: 40, child: Icon(icon, size: 20, color: fg)),
      ),
    );
    return tooltip == null ? btn : Tooltip(message: tooltip!, child: btn);
  }
}

/// A small all-caps field label.
class _MiniLabel extends StatelessWidget {
  const _MiniLabel(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        style: TextStyle(
            fontSize: 10.5, letterSpacing: 0.8, fontWeight: FontWeight.w700, color: context.ez.textMuted),
      );
}

/// A tinted callout block with a coloured title (e.g. failure reason).
class _CalloutBlock extends StatelessWidget {
  const _CalloutBlock({required this.color, required this.title, required this.child});
  final Color color;
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(EzzyColors.radiusSm),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title.toUpperCase(),
              style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 11, letterSpacing: 0.5)),
          const SizedBox(height: 4),
          child,
        ]),
      );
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
