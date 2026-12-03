import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/api_client.dart';
import '../services/auth_provider.dart';
import '../theme/gmu_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/stat_card.dart';

class DriverDashboardScreen extends StatefulWidget {
  const DriverDashboardScreen({super.key});

  @override
  State<DriverDashboardScreen> createState() => _DriverDashboardScreenState();
}

class _DriverDashboardScreenState extends State<DriverDashboardScreen> {
  Map<String, dynamic>? _assignedBus;
  List<Map<String, dynamic>> _tickets = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _fetchDriverData();
  }

  Future<void> _fetchDriverData() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        ApiClient.get('/buses/my-assigned').catchError((_) => <String, dynamic>{'bus': null}),
        ApiClient.get('/tickets').catchError((_) => <String, dynamic>{'tickets': []}),
      ]);
      if (mounted) {
        setState(() {
          _assignedBus = results[0]['bus'] as Map<String, dynamic>?;
          _tickets = (results[1]['tickets'] as List?)?.cast<Map<String, dynamic>>() ?? [];
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    if (_loading) {
      return const SizedBox(height: 260, child: Center(child: CircularProgressIndicator(color: GmuColors.maroon)));
    }

    final totalTickets = _tickets.length;
    final approvedCount = _tickets.where((t) => t['status'] == 'APPROVED' || t['status'] == 'BILL_SUBMITTED').length;
    final pendingCount = _tickets.where((t) => t['status'] == 'PENDING').length;
    final dispensedLitres = _tickets
        .where((t) => t['dispense_status'] == 'DISPENSED')
        .fold<double>(0, (s, t) => s + (double.tryParse((t['dispensed_litres'] ?? t['requested_litres'])?.toString() ?? '0') ?? 0));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(color: GmuColors.maroon, borderRadius: BorderRadius.circular(999)),
              child: const Text('DRIVER PORTAL', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: GmuColors.gold, letterSpacing: 0.8)),
            ),
            const SizedBox(width: 10),
            Text('Driver: ${user?.fullName ?? user?.username ?? ''}', style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace', color: GmuColors.slate400)),
          ],
        ),
        const SizedBox(height: 6),
        const Text('Driver Fuel Operations Dashboard', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, fontFamily: 'serif', color: GmuColors.slate900)),
        const SizedBox(height: 4),
        Text(
          _assignedBus != null
              ? 'Assigned Bus: ${_assignedBus!['bus_number']} (${_assignedBus!['registration_number']} • ${_assignedBus!['model_name'] ?? 'Campus Bus'})'
              : 'Logged in as ${user?.fullName ?? user?.username ?? ''} • Raise fuel tickets using the sidebar menu',
          style: const TextStyle(fontSize: 12.5, color: GmuColors.slate500),
        ),
        const SizedBox(height: 18),

        // 4 KPI Cards
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 820 ? 4 : 2;
            const gap = 12.0;
            final w = (constraints.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                SizedBox(width: w, child: StatCard(title: 'Total Tickets', value: '$totalTickets Tickets', subtitle: 'All fuel tickets raised', icon: Icons.confirmation_number_outlined, color: 'blue')),
                SizedBox(width: w, child: StatCard(title: 'Approved Tickets', value: '$approvedCount Tickets', subtitle: 'Authorized by Admin', icon: Icons.check_circle_outline, color: 'emerald')),
                SizedBox(width: w, child: StatCard(title: 'Fuel Dispensed', value: '${dispensedLitres.toStringAsFixed(1)} L', subtitle: 'Confirmed by fuel station', icon: Icons.local_gas_station, color: 'indigo')),
                SizedBox(width: w, child: StatCard(title: 'Pending Approval', value: '$pendingCount Tickets', subtitle: 'Awaiting admin review', icon: Icons.hourglass_top_rounded, color: 'amber')),
              ],
            );
          },
        ),
        const SizedBox(height: 20),

        // Assigned Bus Details
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: GmuColors.slate200)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(color: GmuColors.maroon.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
                    child: const Icon(Icons.directions_bus, color: GmuColors.maroon, size: 18),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Assigned Bus Information', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: GmuColors.slate900)),
                        Text('Current active bus assignment', style: TextStyle(fontSize: 11.5, color: GmuColors.slate400)),
                      ],
                    ),
                  ),
                  if (_assignedBus != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(color: GmuColors.emerald50, borderRadius: BorderRadius.circular(999), border: Border.all(color: GmuColors.emerald200)),
                      child: Text(_assignedBus!['status']?.toString() ?? 'ACTIVE', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: GmuColors.emerald800)),
                    ),
                ],
              ),
              const Divider(height: 24, color: GmuColors.slate100),
              if (_assignedBus == null)
                const Text('No dedicated bus assigned. Contact Administrator.', style: TextStyle(fontSize: 12.5, color: GmuColors.slate400, fontStyle: FontStyle.italic))
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final cols = constraints.maxWidth >= 720 ? 3 : 2;
                    const gap = 12.0;
                    final w = (constraints.maxWidth - gap * (cols - 1)) / cols;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        _busTile(w, 'BUS NUMBER', _assignedBus!['bus_number']?.toString() ?? '—', mono: true),
                        _busTile(w, 'REGISTRATION', _assignedBus!['registration_number']?.toString() ?? '—', mono: true),
                        _busTile(w, 'MODEL', _assignedBus!['model_name']?.toString() ?? 'Standard Bus'),
                        _busTile(w, 'FUEL TYPE', _assignedBus!['fuel_type']?.toString() ?? 'DIESEL'),
                        _busTile(w, 'CURRENT ODOMETER', '${IstFormatter.formatNumber(num.tryParse(_assignedBus!['current_odometer']?.toString() ?? '0'), decimals: 0)} km', mono: true),
                        _busTile(w, 'TANK CAPACITY', '${_assignedBus!['fuel_tank_capacity'] ?? 150} Litres', mono: true),
                      ],
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _busTile(double width, String label, String val, {bool mono = false}) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: GmuColors.slate50, borderRadius: BorderRadius.circular(10), border: Border.all(color: GmuColors.slate100)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: GmuColors.slate400)),
          const SizedBox(height: 4),
          Text(val, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, fontFamily: mono ? 'monospace' : null, color: GmuColors.slate900)),
        ],
      ),
    );
  }
}
