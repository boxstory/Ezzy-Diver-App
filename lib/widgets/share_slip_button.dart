import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../models/transaction.dart';
import '../services/api_service.dart';
import '../services/cod_slip_share.dart';
import '../theme.dart';

/// Makes the PDF slip of a COD hand-in and opens the share sheet. Once the button is
/// gone (page left, next hand-in sent) nothing opens or shows any more, so give each
/// hand-in its own button: key it by transaction code.
class ShareSlipButton extends StatefulWidget {
  const ShareSlipButton({super.key, required this.load});

  /// Gives the hand-in to share.
  final Future<Transaction> Function() load;

  @override
  State<ShareSlipButton> createState() => _ShareSlipButtonState();
}

class _ShareSlipButtonState extends State<ShareSlipButton> {
  bool _busy = false;

  Future<void> _share() async {
    final api = context.read<ApiService>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await shareCodSlip(api, await widget.load(), wanted: () => mounted);
    } catch (_) {
      if (!mounted) return;
      // The hand-in went through long before this: never let it look lost.
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
            content: Text('Could not share the slip. Your hand-in is not affected.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        style: OutlinedButton.styleFrom(foregroundColor: context.ez.textStrong),
        onPressed: _busy ? null : _share,
        icon: _busy
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.share, size: 18),
        label: const Text('Share slip'),
      );
}
