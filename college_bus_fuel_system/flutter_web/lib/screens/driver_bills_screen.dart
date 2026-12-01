import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../theme/gmu_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/full_width_table.dart';
import '../widgets/page_header.dart';
import '../widgets/secure_bill_modal.dart';
import '../widgets/stat_card.dart';
import '../widgets/status_badge.dart';

class DriverBillsScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const DriverBillsScreen({super.key, this.onBack});

  @override
  State<DriverBillsScreen> createState() => _DriverBillsScreenState();
}

class _DriverBillsScreenState extends State<DriverBillsScreen> {
  List<Map<String, dynamic>> _records = [];
  List<Map<String, dynamic>> _drivers = [];
  bool _loading = true;
  String _selectedDriverId = '';
  String _statusFilter = '';
  String _search = '';

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        ApiClient.get('/fuel/records'),
        ApiClient.get('/drivers'),
      ]);
      if (mounted) {
        setState(() {
          _records = (results[0]['records'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _drivers = (results[1]['drivers'] as List?)?.cast<Map<String, dynamic>>() ?? [];
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final processed = _records.where((r) => ['APPROVED', 'REJECTED', 'CORRECTION_REQUIRED'].contains(r['status'])).toList();
    final approved = processed.where((r) => r['status'] == 'APPROVED').toList();
    final rejected = processed.where((r) => r['status'] == 'REJECTED').toList();
    final correction = processed.where((r) => r['status'] == 'CORRECTION_REQUIRED').toList();
    final approvedSpend = approved.fold<double>(0, (s, r) => s + (double.tryParse(r['total_cost']?.toString() ?? '0') ?? 0));
    final totalVol = processed.fold<double>(0, (s, r) => s + (double.tryParse(r['fuel_litres']?.toString() ?? '0') ?? 0));

    final filtered = processed.where((r) {
      if (_selectedDriverId.isNotEmpty && r['driver_id']?.toString() != _selectedDriverId) return false;
      if (_statusFilter.isNotEmpty && r['status'] != _statusFilter) return false;
      if (_search.trim().isNotEmpty) {
        final q = _search.toLowerCase();
        return (r['reference_code']?.toString().toLowerCase().contains(q) ?? false) ||
            (r['driver_name']?.toString().toLowerCase().contains(q) ?? false) ||
            (r['bus_number']?.toString().toLowerCase().contains(q) ?? false) ||
            (r['fuel_station_name']?.toString().toLowerCase().contains(q) ?? false);
      }
      return true;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Driver Bills & Fuel Receipts',
          subtitle: 'Browse, inspect, and verify fuel claims, scanned bill receipts, and odometer readings',
          onBack: widget.onBack,
          badge: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(color: GmuColors.goldMuted, borderRadius: BorderRadius.circular(999)),
            child: const Text('AUDIT PORTAL', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: GmuColors.maroonDeep)),
          ),
          actions: [
            OutlinedButton.icon(
              onPressed: _fetchData,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Refresh Bills', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
        const SizedBox(height: 16),

        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 820 ? 4 : 2;
            const gap = 12.0;
            final w = (constraints.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                SizedBox(width: w, child: StatCard(title: 'Total Bills', value: '${processed.length} Bills', subtitle: 'Across ${_drivers.length} drivers', icon: Icons.receipt_long, color: 'blue')),
                SizedBox(width: w, child: StatCard(title: 'Approved Value', value: IstFormatter.formatInr(approvedSpend), subtitle: 'Verified institutional spend', icon: Icons.currency_rupee, color: 'emerald')),
                SizedBox(width: w, child: StatCard(title: 'Exceptions', value: '${rejected.length + correction.length} Bills', subtitle: '${rejected.length} Rejected • ${correction.length} Correction', icon: Icons.warning_amber_rounded, color: 'rose')),
                SizedBox(width: w, child: StatCard(title: 'Fuel Drawn', value: '${IstFormatter.formatNumber(totalVol, decimals: 1)} L', subtitle: 'Diesel volume issued', icon: Icons.local_gas_station, color: 'amber')),
              ],
            );
          },
        ),
        const SizedBox(height: 16),

        // Filters
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: GmuColors.slate200)),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final searchField = TextField(
                onChanged: (v) => setState(() => _search = v),
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search, size: 18), hintText: 'Search ref, driver, bus, station...'),
              );
              final driverDrop = DropdownButtonFormField<String>(
                initialValue: _selectedDriverId,
                isExpanded: true,
                decoration: const InputDecoration(contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10)),
                items: [
                  DropdownMenuItem(value: '', child: Text('All Drivers (${_drivers.length})', style: const TextStyle(fontSize: 12.5), overflow: TextOverflow.ellipsis)),
                  ..._drivers.map((d) => DropdownMenuItem(value: d['id'].toString(), child: Text('${d['full_name']}', style: const TextStyle(fontSize: 12.5), overflow: TextOverflow.ellipsis))),
                ],
                onChanged: (v) => setState(() => _selectedDriverId = v ?? ''),
              );
              final statusDrop = DropdownButtonFormField<String>(
                initialValue: _statusFilter,
                isExpanded: true,
                decoration: const InputDecoration(contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10)),
                items: [
                  DropdownMenuItem(value: '', child: Text('All Processed (${processed.length})', style: const TextStyle(fontSize: 12.5), overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 'APPROVED', child: Text('Approved (${approved.length})', style: const TextStyle(fontSize: 12.5), overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 'REJECTED', child: Text('Rejected (${rejected.length})', style: const TextStyle(fontSize: 12.5), overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 'CORRECTION_REQUIRED', child: Text('Correction Needed (${correction.length})', style: const TextStyle(fontSize: 12.5), overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _statusFilter = v ?? ''),
              );

              if (constraints.maxWidth >= 720) {
                return Row(
                  children: [
                    Expanded(flex: 3, child: searchField),
                    const SizedBox(width: 12),
                    Expanded(flex: 2, child: driverDrop),
                    const SizedBox(width: 12),
                    Expanded(flex: 2, child: statusDrop),
                    if (_selectedDriverId.isNotEmpty || _statusFilter.isNotEmpty || _search.isNotEmpty) ...[
                      const SizedBox(width: 10),
                      TextButton(
                        onPressed: () => setState(() {
                          _selectedDriverId = '';
                          _statusFilter = '';
                          _search = '';
                        }),
                        child: const Text('Clear', style: TextStyle(color: GmuColors.rose700, fontWeight: FontWeight.w700, fontSize: 12)),
                      ),
                    ],
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  searchField,
                  const SizedBox(height: 10),
                  driverDrop,
                  const SizedBox(height: 10),
                  statusDrop,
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
                  ? const Padding(padding: EdgeInsets.all(36), child: Center(child: Text('No processed fuel bills match the filter.', style: TextStyle(color: GmuColors.slate400))))
                  : FullWidthTable(
                      child: DataTable(
                        columns: const [
                          DataColumn(label: Text('REF CODE')),
                          DataColumn(label: Text('DRIVER')),
                          DataColumn(label: Text('BUS')),
                          DataColumn(label: Text('DATE')),
                          DataColumn(label: Text('VOLUME'), numeric: true),
                          DataColumn(label: Text('TOTAL'), numeric: true),
                          DataColumn(label: Text('STATUS')),
                          DataColumn(label: Text('RECEIPT'), numeric: true),
                        ],
                        rows: filtered.map((r) {
                          return DataRow(
                            cells: [
                              DataCell(Text(r['reference_code']?.toString() ?? '', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, color: GmuColors.maroon))),
                              DataCell(Text(r['driver_name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w600))),
                              DataCell(Text('${r['bus_number']}', style: const TextStyle(fontWeight: FontWeight.w700))),
                              DataCell(Text(IstFormatter.formatDateIST(r['bill_date']), style: const TextStyle(fontSize: 12))),
                              DataCell(Text('${r['fuel_litres']} L', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700))),
                              DataCell(Text(IstFormatter.formatInr(num.tryParse(r['total_cost']?.toString() ?? '0'), decimals: 2), style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, color: GmuColors.maroon))),
                              DataCell(StatusBadge(status: r['status']?.toString() ?? 'APPROVED')),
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
