import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../config.dart';

/// Social links, copyright and app version, in light text for a navy background.
class BrandFooter extends StatelessWidget {
  const BrandFooter({super.key});

  // Same pages as the website footer. Google opens a Maps search for the
  // business, as there is no direct listing link yet.
  static const _links = [
    ('Facebook', FontAwesomeIcons.facebookF, 'https://www.facebook.com/ezzydelivery.qa/'),
    ('Instagram', FontAwesomeIcons.instagram, 'https://www.instagram.com/ezzydelivery.qa/'),
    ('LinkedIn', FontAwesomeIcons.linkedinIn, 'https://www.linkedin.com/company/ezzydelivery.qa/'),
    ('Google', FontAwesomeIcons.google, 'https://www.google.com/maps/search/?api=1&query=Ezzy%20Delivery%20Qatar'),
  ];

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(color: Colors.white70, fontSize: 12);
    return Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (final (name, icon, url) in _links)
          IconButton(
            tooltip: name,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: FaIcon(icon, color: Colors.white, size: 20),
            onPressed: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
          ),
      ]),
      const SizedBox(height: 8),
      Text('© ${DateTime.now().year} EZZY GO DELIVERY W.L.L. All rights reserved.',
          textAlign: TextAlign.center, style: style),
      const SizedBox(height: 4),
      const Text('Version ${AppConfig.version}', style: style),
    ]);
  }
}
