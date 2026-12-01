import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../theme/gmu_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/full_width_table.dart';
import '../widgets/status_badge.dart';

class FuelRequestsScreen extends StatefulWidget {
  final ValueChanged<int> onReviewRecord;

  const FuelRequestsScreen({super.key, required this.onReviewRecord});

  @override
  State<FuelRequestsScreen> createState() => _FuelRequestsScreenState();
}

class _FuelRequestsScreenState extends State<FuelRequestsScreen> {
  List<Map<String, dynamic>> _records = [];
  bool _loading = true;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _fetchRecords();
  }

  Future<void> _fetchRecords() async {
    setState(() => _loading = true);
    try {
      final res = await ApiClient.get('/fuel/records', params: {'status': 'PENDING'});
      final list = (res['records'] as List?)?.cast<Map<String, dynamic>>() ?? [];
      if (mounted) setState(() => _records = list.where((r) => r['status'] == 'PENDING').toList());
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _records.where((r) {
      if (_search.trim().isEmpty) return true;
      final q = _search.toLowerCase();
      return (r['reference_code']?.toString().toLowerCase().contains(q) ?? false) ||
          (r['bus_number']?.toString().toLowerCase().contains(q) ?? false) ||
          (r['driver_name']?.toString().toLowerCase().contains(q) ?? false) ||
          (r['fuel_station_name']?.toString().toLowerCase().contains(q) ?? false);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Fuel Submission Queue', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, fontFamily: 'serif', color: GmuColors.slate900)),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: GmuColors.amber200),
                      ),
                      child: Text(
                        'PENDING REVIEW ONLY (${_records.length})',
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: GmuColors.amber950),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                const Text('Review pending driver fuel bills and approve or reject submissions', style: TextStyle(fontSize: 12.5, color: GmuColors.slate500)),
              ],
            ),
            OutlinedButton.icon(
              onPressed: _fetchRecords,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Refresh', style: TextStyle(fontSize: 12)),
            ),
          ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: GmuColors.slate200),
          ),
          child: TextField(
            onChanged: (v) => setState(() => _search = v),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search, size: 18, color: GmuColors.slate400),
              hintText: 'Search ref, bus, driver, fuel station...',
            ),
          ),
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: GmuColors.slate200),
          ),
          clipBehavior: Clip.antiAlias,
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(36),
                  child: Center(child: CircularProgressIndicator(color: GmuColors.maroon)),
                )
              : filtered.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(36),
                      child: Center(child: Text('No pending fuel submissions requiring review.', style: TextStyle(color: GmuColors.slate400, fontSize: 13))),
                    )
                  : FullWidthTable(
                      child: DataTable(
                        headingRowColor: WidgetStateProperty.all(GmuColors.slate50),
                        columns: const [
                          DataColumn(label: Text('REF CODE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                          DataColumn(label: Text('BUS & FUEL', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                          DataColumn(label: Text('DRIVER', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                          DataColumn(label: Text('DATE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                          DataColumn(label: Text('VOLUME & RATE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                          DataColumn(label: Text('TOTAL COST', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                          DataColumn(label: Text('ODOMETER', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                          DataColumn(label: Text('STATUS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                          DataColumn(label: Text('ACTIONS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                        ],
                        rows: filtered.map((r) {
                          final id = int.tryParse(r['id']?.toString() ?? '0') ?? 0;
                          return DataRow(
                            cells: [
                              DataCell(Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(r['reference_code']?.toString() ?? '', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, color: GmuColors.maroon)),
                                  if (r['ticket_number'] != null)
                                    Text('Ticket: ${r['ticket_number']}', style: const TextStyle(fontSize: 10, color: GmuColors.emerald700, fontWeight: FontWeight.w600)),
                                ],
                              )),
                              DataCell(Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(r['bus_number']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                                  Text('${r['bus_registration'] ?? ''} • ${r['fuel_type'] ?? 'DIESEL'}', style: const TextStyle(fontSize: 10.5, color: GmuColors.slate500)),
                                ],
                              )),
                              DataCell(Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(r['driver_name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                                  Text(r['fuel_station_name']?.toString() ?? '', style: const TextStyle(fontSize: 10.5, color: GmuColors.slate400)),
                                ],
                              )),
                              DataCell(Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(IstFormatter.formatDateIST(r['bill_date']), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                  Text(IstFormatter.formatTimeIST(r['bill_date']), style: const TextStyle(fontSize: 10, color: GmuColors.slate400, fontFamily: 'monospace')),
                                ],
                              )),
                              DataCell(Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${r['fuel_litres']} L', style: const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'monospace')),
                                  Text('${IstFormatter.formatInr(num.tryParse(r['rate_per_litre']?.toString() ?? '0'), decimals: 2)} / L', style: const TextStyle(fontSize: 10.5, color: GmuColors.slate500, fontFamily: 'monospace')),
                                ],
                              )),
                              DataCell(Text(IstFormatter.formatInr(num.tryParse(r['total_cost']?.toString() ?? '0'), decimals: 2), style: const TextStyle(fontWeight: FontWeight.w700, color: GmuColors.maroon, fontFamily: 'monospace'))),
                              DataCell(Text('${IstFormatter.formatNumber(num.tryParse(r['odometer_reading']?.toString() ?? '0'), decimals: 0)} km', style: const TextStyle(fontFamily: 'monospace'))),
                              DataCell(StatusBadge(status: r['status']?.toString() ?? 'PENDING')),
                              DataCell(
                                OutlinedButton.icon(
                                  onPressed: () => widget.onReviewRecord(id),
                                  icon: const Icon(Icons.visibility_outlined, size: 15),
                                  label: const Text('Review', style: TextStyle(fontSize: 12)),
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
