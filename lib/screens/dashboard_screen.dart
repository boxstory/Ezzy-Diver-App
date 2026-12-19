import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/auth_provider.dart';
import '../state/orders_provider.dart';
import '../widgets/task_card.dart';
import '../widgets/ezzy_logo.dart';
import 'report_screen.dart';
import 'info_screens.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _tab = 0; // 0 Assigned, 1 Completed, 2 Report

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<OrdersProvider>().fetch());
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final ordersP = context.watch<OrdersProvider>();

    Widget body;
    if (ordersP.isLoading && ordersP.orders.isEmpty) {
      body = const Center(child: CircularProgressIndicator());
    } else if (ordersP.error != null) {
      body = Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(ordersP.error!, style: const TextStyle(color: Colors.red)),
        TextButton(onPressed: ordersP.fetch, child: const Text('Retry')),
      ]));
    } else if (_tab == 2) {
      body = ReportScreen(orders: ordersP.completed);
    } else {
      final list = _tab == 0 ? ordersP.assigned : ordersP.completed;
      body = RefreshIndicator(
        onRefresh: ordersP.fetch,
        child: list.isEmpty
            ? ListView(children: const [
                SizedBox(height: 120),
                Center(child: Text('No orders to display for this filter.', style: TextStyle(color: Colors.black54))),
              ])
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: list.length + 1,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (_, i) => i == list.length ? const _Footer() : TaskCard(order: list[i]),
              ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Row(children: [
          Icon(Icons.local_shipping, color: Color(0xFFEAB308)),
          SizedBox(width: 8),
          Text('EZZY Delivery', style: TextStyle(fontWeight: FontWeight.bold)),
        ]),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.account_circle),
            onSelected: (v) {
              if (v == 'about') Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutScreen()));
              if (v == 'terms') Navigator.push(context, MaterialPageRoute(builder: (_) => const TermsScreen()));
              if (v == 'logout') auth.logout();
            },
            itemBuilder: (_) => [
              PopupMenuItem(enabled: false, child: ListTile(
                  title: Text(auth.user?.name ?? ''), subtitle: Text(auth.user?.email ?? ''))),
              const PopupMenuDivider(),
              const PopupMenuItem(value: 'about', child: Text('About')),
              const PopupMenuItem(value: 'terms', child: Text('Terms')),
              const PopupMenuItem(value: 'logout', child: Text('Logout')),
            ],
          ),
        ],
      ),
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.assignment), label: 'Assigned'),
          NavigationDestination(icon: Icon(Icons.task_alt), label: 'Completed'),
          NavigationDestination(icon: Icon(Icons.summarize), label: 'Report'),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();
  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Column(children: [
          EzzyLogo(size: 32),
          SizedBox(height: 6),
          Text('EZZY Delivery | WAY WISHES REACH YOU', style: TextStyle(fontSize: 11, color: Colors.black38)),
        ]),
      );
}
