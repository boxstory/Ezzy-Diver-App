import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:ota_update/ota_update.dart';

import '../config.dart';
import '../services/update_service.dart';

/// Checks GitHub for a newer APK and, if one exists, offers to download and
/// install it. Shows a snackbar when already up to date or when the check
/// could not be completed.
///
/// Call from a button handler: `await checkForUpdatesAndPrompt(context);`
Future<void> checkForUpdatesAndPrompt(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);

  UpdateInfo? info;
  try {
    info = await UpdateService.instance.checkForUpdate();
  } catch (_) {
    messenger.showSnackBar(const SnackBar(
      content: Text('Could not check for updates. Try again later.'),
    ));
    return;
  }

  if (!context.mounted) return;

  if (info == null) {
    messenger.showSnackBar(SnackBar(
      content: Text("You're on the latest version (${AppConfig.version})."),
    ));
    return;
  }

  await showUpdateDialog(context, info);
}

/// Offers to download and install [info], a release already found.
Future<void> showUpdateDialog(BuildContext context, UpdateInfo info) => showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _UpdateDialog(info: info),
    );

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.info});

  final UpdateInfo info;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

enum _Phase { prompt, downloading, error }

class _UpdateDialogState extends State<_UpdateDialog> {
  StreamSubscription<OtaEvent>? _sub;
  _Phase _phase = _Phase.prompt;
  int _progress = 0;
  String _error = '';

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _start() {
    setState(() {
      _phase = _Phase.downloading;
      _progress = 0;
      _error = '';
    });
    try {
      final filename = 'ezzy-driver-${widget.info.version}.apk';
      _sub = OtaUpdate()
          .execute(widget.info.apkUrl, destinationFilename: filename)
          .listen(_onEvent, onError: (_) => _fail('Download failed.'));
    } catch (_) {
      _fail('Could not start the update.');
    }
  }

  void _onEvent(OtaEvent event) {
    if (!mounted) return;
    switch (event.status) {
      case OtaStatus.DOWNLOADING:
        setState(() => _progress = int.tryParse(event.value ?? '') ?? _progress);
        break;
      case OtaStatus.INSTALLING:
      case OtaStatus.INSTALLATION_DONE:
        // The system installer takes over from here; nothing left to show.
        Navigator.of(context).pop();
        break;
      case OtaStatus.PERMISSION_NOT_GRANTED_ERROR:
        _fail('Allow "Install unknown apps" for EZZY in Android settings, '
            'then try again.');
        break;
      case OtaStatus.CANCELED:
        setState(() => _phase = _Phase.prompt);
        break;
      case OtaStatus.ALREADY_RUNNING_ERROR:
        _fail('An update is already in progress.');
        break;
      case OtaStatus.DOWNLOAD_ERROR:
        _fail('Download failed. Check your connection and try again.');
        break;
      case OtaStatus.CHECKSUM_ERROR:
        _fail('The downloaded file looks corrupted. Try again.');
        break;
      case OtaStatus.INSTALLATION_ERROR:
      case OtaStatus.INTERNAL_ERROR:
        _fail('Update failed. Please try again.');
        break;
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _phase = _Phase.error;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(color: Theme.of(context).hintColor, fontSize: 13);
    return AlertDialog(
      title: Text(_phase == _Phase.error
          ? 'Update failed'
          : 'Update available'),
      content: switch (_phase) {
        _Phase.downloading => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Downloading $_progress%', style: muted),
              const SizedBox(height: 12),
              LinearProgressIndicator(value: _progress <= 0 ? null : _progress / 100),
            ],
          ),
        _Phase.error => Text(_error),
        _Phase.prompt => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Version ${widget.info.version} is ready to install. '
                  'You have ${AppConfig.version}.'),
              if (widget.info.notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text("What's new", style: muted),
                const SizedBox(height: 4),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 180),
                  child: SingleChildScrollView(child: Text(widget.info.notes)),
                ),
              ],
            ],
          ),
      },
      actions: switch (_phase) {
        _Phase.downloading => const [
            Padding(
              padding: EdgeInsets.only(right: 8, bottom: 8),
              child: SizedBox(
                  width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            ),
          ],
        _Phase.error => [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
            FilledButton(onPressed: _start, child: const Text('Retry')),
          ],
        _Phase.prompt => [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Later'),
            ),
            FilledButton.icon(
              onPressed: _start,
              icon: const Icon(Icons.download, size: 18),
              label: const Text('Download & install'),
            ),
          ],
      },
    );
  }
}
