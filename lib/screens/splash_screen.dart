import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../theme.dart';
import '../widgets/ezzy_logo.dart';

/// Branded cold-start / session-restore screen: the logo and brand over the
/// navy gradient, with a gold progress ring. Shown while the saved session is
/// being restored, in place of a bare Material spinner. Uses light status-bar
/// icons so they read on the navy background.
class EzzySplash extends StatelessWidget {
  const EzzySplash({super.key});

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [EzzyColors.navy, EzzyColors.navyDark],
            ),
          ),
          child: SafeArea(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const EzzyLogo(size: 88),
                  const SizedBox(height: 20),
                  Text(
                    'EZZYGO Delivery',
                    style: Theme.of(context)
                        .textTheme
                        .headlineMedium
                        ?.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'WAY WISHES REACH YOU',
                    style: TextStyle(
                        color: Colors.white70,
                        letterSpacing: 1.5,
                        fontSize: 11,
                        fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 28),
                  const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(EzzyColors.gold),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
