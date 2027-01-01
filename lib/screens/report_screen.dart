import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/order.dart';
import '../services/api_service.dart';
import '../services/report_service.dart';
import '../theme.dart';
import '../widgets/fleet/fleet_widgets.dart';
import '../widgets/fmt.dart';

/// The driver's report for today or yesterday. It is made on opening; Copy puts
/// it on the clipboard to send to the office.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, required this.orders});

  /// Finished orders, for when the server cannot be reached.
  final List<Order> orders;
  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  int _daysAgo = 0;
  String _report = '';
  bool _loading = true;
  int _asked = 0;

  DateTime get _day {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day - _daysAgo);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    final asked = ++_asked;
    setState(() => _loading = true);
    String text;
    try {
      text = await ReportService(context.read<ApiService>()).generate(widget.orders, day: _day);
    } catch (_) {
      text = 'Could not make the report. Please try again.';
    }
    // The other day may have been picked meanwhile.
    if (mounted && asked == _asked) {
      setState(() {
        _report = text;
        _loading = false;
      });
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _report));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Report copied')));
  }

  @override
  Widget build(BuildContext context) {
    final ez = context.ez;
    return ListView(padding: const EdgeInsets.all(16), children: [
      SegmentedButton<int>(
        segments: const [
          ButtonSegment(value: 0, label: Text('Today')),
          ButtonSegment(value: 1, label: Text('Yesterday')),
        ],
        selected: {_daysAgo},
        showSelectedIcon: false,
        onSelectionChanged: (s) {
          _daysAgo = s.first;
          _load();
        },
      ),
      const SizedBox(height: 16),
      FleetCard(
        title: shortDate(_day),
        icon: Icons.summarize_outlined,
        child: _loading
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()))
            : SelectableText(_report, style: TextStyle(height: 1.5, color: ez.textStrong)),
      ),
      const SizedBox(height: 16),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
            label: const Text('Refresh'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.icon(
            onPressed: _loading ? null : _copy,
            icon: const Icon(Icons.copy),
            label: const Text('Copy'),
          ),
        ),
      ]),
    ]);
  }
}
