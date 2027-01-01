import 'package:material_ui/material_ui.dart';
import '../widgets/motion.dart';
import 'package:url_launcher/url_launcher.dart';
import '../config.dart';
import '../theme.dart';
import '../widgets/fleet/fleet_widgets.dart';
import 'earnings_screen.dart';

/// Help & Support: contact channels + FAQ. Mirrors the PWA
/// `driver_help_pwa.html` (FAQ copy ported verbatim).
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  static const _supportEmail = 'support@ezzydelivery.qa';
  static const _supportWhatsApp = '97430001000';

  static const _faqs = <(String, String)>[
    ('How do I collect COD payments?',
        'When you deliver a COD order, collect the exact cash amount shown on the task before marking it delivered. '
            'Record the amount and payment method in the delivery screen.'),
    ('How do I submit the COD I collected?',
        'Go to the COD tab and submit the cash you are holding to the admin. You can submit a single task or several at once.'),
    ('How do I scan pickups?',
        'Use the Scan tab to scan the pickup barcode or QR code at the warehouse. This confirms you have picked up the order.'),
    ('How do I add a vehicle?',
        'Vehicles are managed from your profile. Open Profile and add your vehicle details for approval.'),
    ('How do I update my documents?',
        'Upload your QID, driving licence or other documents from your profile. Staff review them before they are approved.'),
    ('When are earnings settled?',
        'Earnings are settled weekly, every Thursday. You can track pending and settled amounts on the Earnings screen.'),
    ('What is my COD credit limit?',
        'Your credit limit is the maximum cash you can hold before you must settle. If you reach it, submit COD before taking new orders.'),
    ('How do I change my availability?',
        'Open Settings and choose your status: Available, On Delivery, On Break, Returning or Offline.'),
  ];

  Future<void> _open(Uri uri) async {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Help & Support')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FleetCard(
            title: 'Contact Support',
            icon: Icons.headset_mic,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('We are here 7 days a week, 8 AM–10 PM Qatar time.',
                  style: TextStyle(color: context.ez.textMuted, fontSize: 13)),
              const SizedBox(height: 14),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: EzzyColors.success),
                onPressed: () => _open(Uri.parse('https://wa.me/$_supportWhatsApp')),
                icon: const Icon(Icons.chat),
                label: const Text('WhatsApp Support'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => _open(Uri(scheme: 'mailto', path: _supportEmail)),
                icon: const Icon(Icons.email_outlined),
                label: const Text(_supportEmail),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          FleetCard(
            title: 'Frequently Asked Questions',
            icon: Icons.quiz_outlined,
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
            // A Material under the ExpansionTiles so their ink splashes paint
            // above FleetCard's white DecoratedBox (ListTile asserts otherwise).
            child: Material(
              type: MaterialType.transparency,
              child: Column(
              children: _faqs
                  .map((f) => Theme(
                        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          tilePadding: const EdgeInsets.symmetric(horizontal: 0),
                          childrenPadding: const EdgeInsets.only(right: 8, bottom: 12),
                          title: Text(f.$1,
                              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: context.ez.textStrong)),
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(f.$2, style: TextStyle(color: context.ez.textMuted, fontSize: 13.5)),
                            ),
                          ],
                        ),
                      ))
                  .toList(),
              ),
            ),
          ),
          const SizedBox(height: 16),
          FleetCard(
            title: 'Quick Links',
            icon: Icons.link,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: FleetListItem(
              icon: Icons.payments, tone: FleetTone.success, title: 'My Earnings',
              onTap: () => Navigator.of(context).push(
                  EzzyPageRoute(builder: (_) => const EarningsScreen())),
            ),
          ),
          const SizedBox(height: 24),
          Center(
            child: Text('EZZYGO Delivery Driver App v${AppConfig.version}',
                style: TextStyle(fontSize: 12, color: context.ez.textMuted)),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
