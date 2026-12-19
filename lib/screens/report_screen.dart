import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/order.dart';
import '../services/api_service.dart';
import '../services/report_service.dart';

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, required this.orders});
  final List<Order> orders;
  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  String _report = '';
  bool _loading = false;

  Future<void> _generate() async {
    setState(() { _loading = true; _report = ''; });
    final r = await ReportService(context.read<ApiService>()).generate(widget.orders);
    if (mounted) setState(() { _report = r; _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(16), children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Generate Report', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text('Summary of your ${widget.orders.length} completed deliveries.', style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _loading ? null : _generate,
              child: Text(_loading ? 'Generating...' : 'Generate Daily Summary'),
            ),
            if (_report.isNotEmpty) ...[
              const Divider(height: 32),
              SelectableText(_report),
            ],
          ]),
        ),
      ),
    ]);
  }
}
