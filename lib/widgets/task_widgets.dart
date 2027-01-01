import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/contact/call_log_source.dart';
import '../services/contact/contact_tracker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/contact.dart';
import '../models/order.dart';
import '../state/orders_provider.dart';
import '../state/duty_provider.dart';
import '../theme.dart';
import 'fleet/fleet_widgets.dart';
import 'dialogs.dart';
import 'fmt.dart';
import 'top_notice.dart';

// ── Launchers (shared by the task card and the detail sheet) ────────────────

/// Opens [uri], never throwing: launchUrl raises a PlatformException when no app
/// can handle the scheme (e.g. tel: on a device with no dialer, or wa.me with
/// neither WhatsApp nor a browser). These are invoked straight from taps, so a
/// throw here would be an unhandled error; swallow it and return whether it
/// opened, so callers can tell the driver if nothing happened.
Future<bool> _safeLaunch(Uri uri, {LaunchMode? mode}) async {
  try {
    return mode != null ? await launchUrl(uri, mode: mode) : await launchUrl(uri);
  } catch (_) {
    return false;
  }
}

/// Uses exact coordinates when the backend sends them, otherwise the address.
Future<bool> openTaskMap(String address, GeoPoint? at) {
  final q = at != null ? '${at.lat},${at.lng}' : Uri.encodeComponent(address);
  final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$q');
  return _safeLaunch(uri, mode: LaunchMode.externalApplication);
}

/// Turn-by-turn directions in Google Maps (gap B5).
Future<bool> navigateTask(String address, GeoPoint? at) {
  final dest = at != null ? '${at.lat},${at.lng}' : Uri.encodeComponent(address);
  final uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$dest&travelmode=driving');
  return _safeLaunch(uri, mode: LaunchMode.externalApplication);
}

/// Turn-by-turn directions in Waze to exact coordinates.
Future<bool> wazeTo(GeoPoint at) {
  final uri = Uri.parse('https://waze.com/ul?ll=${at.lat},${at.lng}&navigate=yes');
  return _safeLaunch(uri, mode: LaunchMode.externalApplication);
}

Future<bool> callPhone(String phone) => _safeLaunch(Uri(scheme: 'tel', path: phone));

/// Rationale shown once before the first READ_CALL_LOG request.
const callLogConsentText =
    "Ezzy uses Android's Phone permission, which includes access to your call log, to record the duration and result of calls you make to customers from an order. This is kept as delivery evidence for the office.";

/// One-time call-recording rationale. Resolves when the driver continues.
Future<void> showCallLogConsentDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: const Text('Call tracking'),
      content: const Text(callLogConsentText),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Continue')),
      ],
    ),
  );
}

const _consentShownKey = 'contact.consent_shown';

/// Call button handler: records the tap for contact proof (Android only, with
/// call-log permission) and ALWAYS launches the dialer.
Future<void> handleCallTap(
  BuildContext context,
  Order order, {
  bool? isAndroid,
}) async {
  final phone = order.recipientPhone;
  if (phone == null || phone.isEmpty) return;
  if (isAndroid ?? Platform.isAndroid) {
    try {
      final tracker = context.read<ContactTracker>();
      var granted = await AndroidCallLogSource.hasAccess();
      if (!granted) {
        final prefs = await SharedPreferences.getInstance();
        // If the widget unmounted, skip the dialog this time (flag stays
        // unset so it is shown on a later tap) but still launch the dialer.
        if (!(prefs.getBool(_consentShownKey) ?? false) && context.mounted) {
          await showCallLogConsentDialog(context);
          await prefs.setBool(_consentShownKey, true);
          granted = await AndroidCallLogSource().ensureAccess();
        }
      }
      await tracker.recordTap(orderId: order.id, phone: phone, accessGranted: granted);
    } catch (_) {
      // Tracking must never block calling.
    }
  }
  await callPhone(phone);
}

/// Opens a WhatsApp chat. wa.me needs the full international number with no
/// '+'; Qatar local numbers are 8 digits, so prepend the 974 country code.
Future<bool> whatsappPhone(String phone) {
  final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
  final intl = digits.length <= 8 ? '974$digits' : digits;
  return _safeLaunch(Uri.parse('https://wa.me/$intl'), mode: LaunchMode.externalApplication);
}

/// Runs [action], showing a snackbar if it throws.
Future<void> runGuarded(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
  } catch (_) {
    if (context.mounted) {
      showTopNotice(context, 'Update failed. Please try again.');
    }
  }
}

// ── Lifecycle handlers ──────────────────────────────────────────────────────

/// Status updates are only allowed on duty, so the office can see where the
/// driver is while deliveries move. Returns true when the action may proceed;
/// off duty it shows a prompt with a one-tap "Go on duty" and returns false, so
/// the caller stops. Null provider (tests/mocks) can't be enforced, so it allows.
bool requireOnDuty(BuildContext context, {String what = 'update deliveries'}) {
  final duty = context.read<DutyProvider?>();
  if (duty == null || duty.onDuty) return true;
  showTopNotice(context, 'Go on duty to $what.',
      action: 'Go on duty',
      onAction: () => duty.setOnDuty(true),
      highlight: true,
      icon: Icons.gps_off);
  return false;
}

Future<void> taskStart(BuildContext context, Order order) async {
  if (!requireOnDuty(context)) return;
  final p = context.read<OrdersProvider>();
  await runGuarded(context, () => p.start(order.id));
}

/// [again] and [why]: the last try the server refused, so the driver corrects one
/// thing (a wrong code, say) and does not take the photo and type it all again.
Future<void> taskDeliver(BuildContext context, Order order, {ProofResult? again, String? why}) async {
  if (!requireOnDuty(context)) return;
  final p = context.read<OrdersProvider>();
  final duty = context.read<DutyProvider>();
  final r = await showProofDialog(context, order, again: again, why: why);
  if (r == null || !context.mounted) return;
  final fix = await duty.locationFix();
  if (!context.mounted) return;
  await runGuarded(context, () => p.deliver(order.id, File(r.photoPath),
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
  final refused = p.refusal(order.id);
  if (refused == null || !context.mounted) return;
  // Still his order, still on the road: let him correct it.
  final now = p.orders.where((o) => o.id == order.id).firstOrNull;
  if (now?.status == OrderStatus.inProgress) await taskDeliver(context, now!, again: r, why: refused);
}

Future<void> taskFail(BuildContext context, Order order) async {
  if (!requireOnDuty(context)) return;
  final p = context.read<OrdersProvider>();
  final duty = context.read<DutyProvider>();
  final r = await showFailureDialog(context, order);
  if (r == null || !context.mounted) return;
  final fix = await duty.locationFix();
  if (!context.mounted) return;
  runGuarded(context, () => p.fail(order.id, r.reason,
      reasonCode: r.reasonCode,
      photoPath: r.photoPath,
      lat: fix?.lat,
      lng: fix?.lng));
}

Future<void> taskPostpone(BuildContext context, Order order) async {
  if (!requireOnDuty(context)) return;
  final p = context.read<OrdersProvider>();
  final r = await showPostponeDialog(context, order);
  if (r != null && context.mounted) runGuarded(context, () => p.postpone(order.id, r));
}

// ── Shared helper widgets ───────────────────────────────────────────────────

/// A pickup/dropoff block: tone-coloured icon chip, a small label, the address
/// title, an optional time subtitle, and a compact "Maps" action.
class PartyRow extends StatelessWidget {
  const PartyRow({
    super.key,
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
          MiniLabel(label),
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
class CircleAction extends StatelessWidget {
  const CircleAction({super.key, required this.icon, required this.tone, required this.onTap, this.tooltip});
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

/// Compact, informational call-attempt summary for an order (attempts, last
/// call time, longest call). Renders nothing when [summary] is null.
class ContactSummaryLine extends StatelessWidget {
  const ContactSummaryLine(this.summary, {super.key});
  final ContactSummary? summary;

  static String _mss(int sec) => '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final c = summary;
    if (c == null) return const SizedBox.shrink();
    final ez = context.ez;
    final style = TextStyle(fontSize: 12, color: ez.textMuted);
    final children = <Widget>[];
    if (c.attempts > 0) {
      final parts = <String>[
        if (c.lastCallAt != null) 'last ${dateTimeShort(c.lastCallAt)}',
        if (c.longestDurationSec > 0) 'longest ${_mss(c.longestDurationSec)}',
      ];
      children.add(Text(c.attempts == 1 ? '1 call attempt' : '${c.attempts} call attempts',
          style: style.copyWith(fontWeight: FontWeight.w700, color: ez.textStrong)));
      if (parts.isNotEmpty) children.add(Text(' \u00b7 ${parts.join(' \u00b7 ')}', style: style));
    }
    if (c.trackingUnavailable) {
      children.add(Text(c.attempts > 0 ? ' \u00b7 call tracking was off' : 'call tracking was off',
          style: style.copyWith(fontStyle: FontStyle.italic)));
    }
    if (children.isEmpty) children.add(Text('No calls recorded', style: style));
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const MiniLabel('Contact'),
        const SizedBox(height: 2),
        Wrap(children: children),
      ]),
    );
  }
}

/// A small all-caps field label.
class MiniLabel extends StatelessWidget {
  const MiniLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        style: TextStyle(
            fontSize: 10.5, letterSpacing: 0.8, fontWeight: FontWeight.w700, color: context.ez.textMuted),
      );
}

/// A tinted callout block with a coloured title (e.g. failure reason).
class CalloutBlock extends StatelessWidget {
  const CalloutBlock({super.key, required this.color, required this.title, required this.child});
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
class ProofImage extends StatefulWidget {
  const ProofImage(this.order, {super.key});
  final Order order;
  @override
  State<ProofImage> createState() => _ProofImageState();
}

class _ProofImageState extends State<ProofImage> {
  bool _refreshed = false;

  @override
  Widget build(BuildContext context) {
    final src = widget.order.proofOfDelivery!;
    final key = ValueKey('${widget.order.id}:${widget.order.updatedAt}');
    if (!src.startsWith('http')) {
      return Image.file(File(src),
          key: key,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.image_not_supported_outlined)));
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
