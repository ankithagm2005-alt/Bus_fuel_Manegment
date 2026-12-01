import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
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
  List<Map<String, dynamic>> _records = [];
  Map<String, dynamic>? _ticketStatus;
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
        ApiClient.get('/fuel/records').catchError((_) => <String, dynamic>{'records': []}),
        ApiClient.get('/tickets/driver-status').catchError((_) => <String, dynamic>{}),
      ]);
      if (mounted) {
        setState(() {
          _assignedBus = results[0]['bus'] as Map<String, dynamic>?;
          _records = (results[1]['records'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _ticketStatus = results[2];
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openQrModal(Map<String, dynamic> ticket) {
    bool copied = false;
    showDialog<void>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setLocal) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(colors: [GmuColors.maroon, GmuColors.maroonDeep]),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                        child: const Icon(Icons.qr_code_2, color: GmuColors.gold, size: 24),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Petrol Bunk QR Code', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16, fontFamily: 'serif')),
                            Text('Authorized Fuel Dispensing Voucher', style: TextStyle(color: Color(0xFFFDE68A), fontSize: 11.5)),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close, color: Colors.white),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: GmuColors.slate50, borderRadius: BorderRadius.circular(12), border: Border.all(color: GmuColors.slate200)),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(child: _qrMeta('TICKET NUMBER', ticket['ticket_number']?.toString() ?? '', mono: true)),
                                Expanded(child: _qrMeta('VEHICLE', ticket['bus_number']?.toString() ?? '', mono: true)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(child: _qrMeta('APPROVED VOLUME', '${ticket['approved_litres'] ?? ticket['requested_litres']} L Diesel', highlight: GmuColors.maroon)),
                                Expanded(child: _qrMeta('VALID UNTIL', IstFormatter.formatDateTimeIST(ticket['qr_expires_at']))),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: GmuColors.slate200, width: 2),
                        ),
                        child: Column(
                          children: [
                            QrImageView(
                              data: ticket['qr_token']?.toString() ?? '',
                              version: QrVersions.auto,
                              size: 200,
                            ),
                            const SizedBox(height: 8),
                            const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.verified_user, size: 15, color: GmuColors.emerald600),
                                SizedBox(width: 6),
                                Text('Present to Bunk Member for Scanning', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: GmuColors.slate600)),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: GmuColors.slate50, borderRadius: BorderRadius.circular(10), border: Border.all(color: GmuColors.slate200)),
                        child: Row(
                          children: [
                            Expanded(
                              child: SelectableText(
                                ticket['qr_token']?.toString() ?? '',
                                style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: GmuColors.slate700),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: ticket['qr_token']?.toString() ?? ''));
                                setLocal(() => copied = true);
                              },
                              icon: Icon(copied ? Icons.check : Icons.copy, size: 14, color: copied ? GmuColors.emerald600 : GmuColors.slate600),
                              label: Text(copied ? 'Copied!' : 'Copy', style: TextStyle(fontSize: 11.5, color: copied ? GmuColors.emerald600 : GmuColors.slate700)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  color: GmuColors.slate50,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _qrMeta(String label, String val, {bool mono = false, Color? highlight}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: GmuColors.slate400)),
        const SizedBox(height: 2),
        Text(val, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, fontFamily: mono ? 'monospace' : null, color: highlight ?? GmuColors.slate900)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    if (_loading) {
      return const SizedBox(height: 260, child: Center(child: CircularProgressIndicator(color: GmuColors.maroon)));
    }

    final approvedTickets = (_ticketStatus?['approved_tickets'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    final activeTicket = approvedTickets.firstWhere(
      (t) => t['qr_token'] != null && t['dispense_status'] != 'DISPENSED',
      orElse: () => approvedTickets.isNotEmpty ? approvedTickets.first : <String, dynamic>{},
    );
    final hasActiveTicket = activeTicket.isNotEmpty;

    final totalLitres = _records.fold<double>(0, (s, r) => s + (double.tryParse(r['fuel_litres']?.toString() ?? '0') ?? 0));
    final totalCost = _records.fold<double>(0, (s, r) => s + (double.tryParse(r['total_cost']?.toString() ?? '0') ?? 0));
    final approvedCount = _records.where((r) => r['status'] == 'APPROVED').length;
    final pendingCount = _records.where((r) => r['status'] == 'PENDING').length;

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
              : 'Logged in as ${user?.fullName ?? user?.username ?? ''} • Select vehicle when logging fuel refills',
          style: const TextStyle(fontSize: 12.5, color: GmuColors.slate500),
        ),
        const SizedBox(height: 18),

        // Approved Fuel Ticket Banner
        if (hasActiveTicket) ...[
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFFFFFBEB), Colors.white, Color(0xFFFFFBEB)]),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: GmuColors.amber200),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final infoSection = Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(color: GmuColors.maroon, borderRadius: BorderRadius.circular(10)),
                      child: const Icon(Icons.local_gas_station, color: GmuColors.gold),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              const Text('Approved Fuel Authorization', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, fontFamily: 'serif')),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(color: GmuColors.maroon.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(6)),
                                child: Text(activeTicket['ticket_number']?.toString() ?? '', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, fontSize: 11.5, color: GmuColors.maroon)),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: activeTicket['dispense_status'] == 'DISPENSED' ? GmuColors.emerald50 : GmuColors.amber50,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: activeTicket['dispense_status'] == 'DISPENSED' ? GmuColors.emerald200 : GmuColors.amber200),
                                ),
                                child: Text(
                                  activeTicket['dispense_status'] == 'DISPENSED'
                                      ? 'Dispensed (${activeTicket['dispensed_litres'] ?? activeTicket['approved_litres']} L)'
                                      : 'Ready for Dispensing',
                                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: activeTicket['dispense_status'] == 'DISPENSED' ? GmuColors.emerald800 : GmuColors.amber800),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Bus: ${activeTicket['bus_number']} • Approved: ${activeTicket['approved_litres'] ?? activeTicket['requested_litres']} L Diesel • Expires: ${IstFormatter.formatDateTimeIST(activeTicket['qr_expires_at'])}',
                            style: const TextStyle(fontSize: 12, color: GmuColors.slate600),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
                final rightActions = Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (activeTicket['qr_token'] != null && activeTicket['dispense_status'] != 'DISPENSED')
                      ElevatedButton.icon(
                        onPressed: () => _openQrModal(activeTicket),
                        style: ElevatedButton.styleFrom(backgroundColor: GmuColors.maroon, foregroundColor: GmuColors.gold),
                        icon: const Icon(Icons.qr_code_2, size: 18),
                        label: const Text('Show Petrol Bunk QR Code', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                      ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: _fetchDriverData,
                      icon: const Icon(Icons.refresh, size: 18),
                      style: IconButton.styleFrom(backgroundColor: Colors.white, side: const BorderSide(color: GmuColors.slate200)),
                    ),
                  ],
                );

                if (constraints.maxWidth >= 720) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: infoSection),
                      const SizedBox(width: 16),
                      rightActions,
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    infoSection,
                    const SizedBox(height: 12),
                    Align(alignment: Alignment.centerRight, child: rightActions),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 18),
        ],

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
                SizedBox(width: w, child: StatCard(title: 'Diesel Spend', value: IstFormatter.formatInr(totalCost, decimals: 2), subtitle: 'My total submitted fuel spend', icon: Icons.currency_rupee, color: 'blue')),
                SizedBox(width: w, child: StatCard(title: 'Diesel Consumed', value: '${totalLitres.toStringAsFixed(1)} L', subtitle: 'Total volume filled', icon: Icons.local_gas_station, color: 'emerald')),
                SizedBox(width: w, child: StatCard(title: 'Total Claims', value: '${_records.length} Bills', subtitle: 'All submitted fuel entries', icon: Icons.description_outlined, color: 'indigo')),
                SizedBox(width: w, child: StatCard(title: 'Approved Claims', value: '$approvedCount Bills', subtitle: '$pendingCount pending review', icon: Icons.check_circle_outline, color: 'amber')),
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
