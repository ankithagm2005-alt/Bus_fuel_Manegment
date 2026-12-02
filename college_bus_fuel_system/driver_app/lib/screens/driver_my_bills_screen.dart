import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/api_client.dart';
import '../services/auth_provider.dart';
import '../theme/gmu_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/full_width_table.dart';
import '../widgets/page_header.dart';
import '../widgets/secure_bill_modal.dart';
import '../widgets/status_badge.dart';

class DriverMyBillsScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const DriverMyBillsScreen({super.key, this.onBack});

  @override
  State<DriverMyBillsScreen> createState() => _DriverMyBillsScreenState();
}

class _DriverMyBillsScreenState extends State<DriverMyBillsScreen> {
  List<Map<String, dynamic>> _records = [];
  bool _loading = true;
  String _statusFilter = 'ALL';
  String _search = '';

  @override
  void initState() {
    super.initState();
    _fetchRecords();
  }

  Future<void> _fetchRecords() async {
    setState(() => _loading = true);
    try {
      final res = await ApiClient.get('/fuel/records');
      if (mounted) {
        setState(() => _records = (res['records'] as List?)?.cast<Map<String, dynamic>>() ?? []);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final filtered = _records.where((r) {
      if (_statusFilter != 'ALL' && r['status'] != _statusFilter) return false;
      if (_search.trim().isEmpty) return true;
      final q = _search.toLowerCase();
      return (r['reference_code']?.toString().toLowerCase().contains(q) ?? false) ||
          (r['bus_number']?.toString().toLowerCase().contains(q) ?? false) ||
          (r['fuel_station_name']?.toString().toLowerCase().contains(q) ?? false);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Fuel Receipts',
          subtitle: 'Browse, search, and inspect your submitted fuel bills, payment details, and receipt photos',
          onBack: widget.onBack,
          badge: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(color: GmuColors.maroon, borderRadius: BorderRadius.circular(999)),
            child: Text('FUEL LOGS • ${user?.fullName ?? user?.username ?? ''}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: GmuColors.gold)),
          ),
          actions: [
            OutlinedButton.icon(onPressed: _fetchRecords, icon: const Icon(Icons.refresh, size: 16), label: const Text('Refresh', style: TextStyle(fontSize: 12))),
          ],
        ),
        const SizedBox(height: 16),

        // Filter & Search Bar
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: GmuColors.slate200)),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final statusDrop = DropdownButtonFormField<String>(
                initialValue: _statusFilter,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Status'),
                items: [
                  DropdownMenuItem(value: 'ALL', child: Text('All Statuses (${_records.length})')),
                  DropdownMenuItem(value: 'APPROVED', child: Text('Approved (${_records.where((r) => r['status'] == 'APPROVED').length})')),
                  DropdownMenuItem(value: 'PENDING', child: Text('Pending Review (${_records.where((r) => r['status'] == 'PENDING').length})')),
                  DropdownMenuItem(value: 'CORRECTION_REQUIRED', child: Text('Correction Needed (${_records.where((r) => r['status'] == 'CORRECTION_REQUIRED').length})')),
                  DropdownMenuItem(value: 'REJECTED', child: Text('Rejected (${_records.where((r) => r['status'] == 'REJECTED').length})')),
                ],
                onChanged: (v) => setState(() => _statusFilter = v ?? 'ALL'),
              );
              final searchField = TextField(
                onChanged: (v) => setState(() => _search = v),
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search, size: 18), hintText: 'Search ref code, bus, station...'),
              );

              if (constraints.maxWidth >= 640) {
                return Row(
                  children: [
                    Expanded(flex: 2, child: statusDrop),
                    const SizedBox(width: 12),
                    Expanded(flex: 3, child: searchField),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  statusDrop,
                  const SizedBox(height: 10),
                  searchField,
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 16),

        Container(
          width: double.infinity,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: GmuColors.slate200)),
          clipBehavior: Clip.antiAlias,
          child: _loading
              ? const Padding(padding: EdgeInsets.all(36), child: Center(child: CircularProgressIndicator(color: GmuColors.maroon)))
              : filtered.isEmpty
                  ? const Padding(padding: EdgeInsets.all(36), child: Center(child: Text('No fuel receipts found.', style: TextStyle(color: GmuColors.slate400))))
                  : FullWidthTable(
                      child: DataTable(
                        columns: const [
                          DataColumn(label: Text('REF CODE')),
                          DataColumn(label: Text('BUS')),
                          DataColumn(label: Text('STATION')),
                          DataColumn(label: Text('DATE')),
                          DataColumn(label: Text('LITRES'), numeric: true),
                          DataColumn(label: Text('TOTAL'), numeric: true),
                          DataColumn(label: Text('STATUS')),
                          DataColumn(label: Text('RECEIPT'), numeric: true),
                        ],
                        rows: filtered.map((r) {
                          return DataRow(
                            cells: [
                              DataCell(Text(r['reference_code']?.toString() ?? '', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, color: GmuColors.maroon))),
                              DataCell(Text(r['bus_number']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700))),
                              DataCell(Text(r['fuel_station_name']?.toString() ?? '')),
                              DataCell(Text(IstFormatter.formatDateIST(r['bill_date']))),
                              DataCell(Text('${r['fuel_litres']} L', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700))),
                              DataCell(Text(IstFormatter.formatInr(num.tryParse(r['total_cost']?.toString() ?? '0'), decimals: 2), style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, color: GmuColors.maroon))),
                              DataCell(StatusBadge(status: r['status']?.toString() ?? 'PENDING')),
                              DataCell(
                                OutlinedButton.icon(
                                  onPressed: () => SecureBillModal.show(context, r),
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    minimumSize: const Size(0, 32),
                                    side: const BorderSide(color: GmuColors.slate200),
                                  ),
                                  icon: const Icon(Icons.visibility_outlined, size: 15, color: GmuColors.slate700),
                                  label: const Text('Inspect', style: TextStyle(fontSize: 11.5, color: GmuColors.slate700, fontWeight: FontWeight.w600)),
                                ),
                              ),
                            ],
                          );
                        }).toList(),
                      ),
                    ),
        ),
      ],
    );
  }
}
