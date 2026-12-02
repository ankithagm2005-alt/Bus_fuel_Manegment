import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../theme/gmu_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/full_width_table.dart';
import '../widgets/page_header.dart';

class BunkScannedBillsScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const BunkScannedBillsScreen({super.key, this.onBack});

  @override
  State<BunkScannedBillsScreen> createState() => _BunkScannedBillsScreenState();
}

class _BunkScannedBillsScreenState extends State<BunkScannedBillsScreen> {
  final _searchCtrl = TextEditingController();
  List<Map<String, dynamic>> _bills = [];
  bool _loading = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _fetchBills();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchBills() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final res = await ApiClient.get('/bunk/scanned-bills');
      if (mounted) {
        setState(() {
          _bills = (res['scanned_bills'] as List?)?.cast<Map<String, dynamic>>() ?? [];
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Failed to load scanned bills from MySQL.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showBillDetailsDialog(Map<String, dynamic> b) {
    final status = (b['status']?.toString() ?? 'SCANNED').toUpperCase();
    final isDispensed = status == 'DISPENSED';

    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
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
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.receipt_long, color: GmuColors.gold, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Scanned Fuel Bill • ${b['bill_number'] ?? ''}',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15.5, fontFamily: 'serif'),
                          ),
                          Text(
                            'Fuel Ticket ID: ${b['ticket_number'] ?? ''}',
                            style: const TextStyle(color: Color(0xFFFDE68A), fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: isDispensed ? GmuColors.emerald50 : GmuColors.amber50,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        status,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: isDispensed ? GmuColors.emerald800 : GmuColors.amber800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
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
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: GmuColors.slate50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: GmuColors.slate200),
                      ),
                      child: Column(
                        children: [
                          _detailRow('Driver Name', b['driver_name']?.toString() ?? '—'),
                          _detailRow('Driver ID', '#${b['driver_id'] ?? '—'}', mono: true),
                          _detailRow('Bus Number', '${b['bus_number'] ?? '—'}${(b['bus_registration']?.toString().isNotEmpty == true) ? ' (${b['bus_registration']})' : ''}', mono: true),
                          _detailRow('Fuel Ticket ID', b['ticket_number']?.toString() ?? '—', mono: true),
                          _detailRow('Fuel Station Name', b['fuel_station_name']?.toString() ?? '—'),
                          _detailRow('Fuel Type', b['fuel_type']?.toString() ?? 'DIESEL'),
                          _detailRow('Fuel Quantity', '${(num.tryParse(b['fuel_quantity']?.toString() ?? '0') ?? 0).toStringAsFixed(2)} Litres', highlight: GmuColors.emerald700),
                          _detailRow('Rate per Litre', '${IstFormatter.formatInr(num.tryParse(b['rate_per_litre']?.toString() ?? '0') ?? 0, decimals: 2)} / L'),
                          _detailRow('Fuel Amount', IstFormatter.formatInr(num.tryParse(b['fuel_amount']?.toString() ?? '0') ?? 0, decimals: 2), highlight: GmuColors.maroon),
                          _detailRow('Scanned Date & Time', b['scanned_at_ist']?.toString() ?? '—', mono: true),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'BILL DETAILS',
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: GmuColors.slate400, letterSpacing: 0.6),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: GmuColors.slate200),
                      ),
                      child: Text(
                        (b['bill_details']?.toString().trim().isNotEmpty == true)
                            ? b['bill_details'].toString()
                            : 'Verified QR fueling transaction.',
                        style: const TextStyle(fontSize: 12.5, color: GmuColors.slate700, height: 1.4),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Align(
                      alignment: Alignment.centerRight,
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: ElevatedButton.styleFrom(backgroundColor: GmuColors.maroon, foregroundColor: Colors.white),
                        child: const Text('Close', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailRow(String k, String v, {bool mono = false, Color? highlight}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: const TextStyle(fontSize: 12, color: GmuColors.slate500)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              v,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                fontFamily: mono ? 'monospace' : null,
                color: highlight ?? GmuColors.slate900,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = _bills.where((b) {
      if (q.isEmpty) return true;
      final hay = [
        b['driver_name'],
        b['driver_id'],
        b['bus_number'],
        b['ticket_number'],
        b['bill_number'],
        b['fuel_station_name'],
        b['fuel_type'],
        b['status'],
      ].map((e) => (e ?? '').toString().toLowerCase()).join(' ');
      return hay.contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Driver Scanned Bills',
          subtitle: 'Permanent MySQL record of all driver QR vouchers scanned at this fuel station',
          onBack: widget.onBack,
          leadingIcon: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: GmuColors.maroon, borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.receipt_long_outlined, color: GmuColors.goldMuted, size: 20),
          ),
          actions: [
            OutlinedButton.icon(
              onPressed: _loading ? null : _fetchBills,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Refresh', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
        const SizedBox(height: 16),

        if (_error.isNotEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: GmuColors.rose50, borderRadius: BorderRadius.circular(12), border: Border.all(color: GmuColors.rose200)),
            child: Text(_error, style: const TextStyle(color: GmuColors.rose700, fontWeight: FontWeight.w600)),
          ),

        // Search Bar
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: GmuColors.slate200)),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search, size: 18, color: GmuColors.slate400),
                    hintText: 'Search by Driver Name, Driver ID, Bus Number, Ticket ID, or Fuel Type...',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: GmuColors.slate100, borderRadius: BorderRadius.circular(8)),
                child: Text(
                  '${filtered.length} Scanned Bills',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, fontFamily: 'monospace', color: GmuColors.slate700),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        Container(
          width: double.infinity,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: GmuColors.slate200)),
          clipBehavior: Clip.antiAlias,
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(48),
                  child: Center(child: CircularProgressIndicator(color: GmuColors.maroon)),
                )
              : filtered.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(40),
                      child: Center(
                        child: Text(
                          'No driver scanned bills recorded yet. Scan a Driver QR voucher to save the bill automatically.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: GmuColors.slate400),
                        ),
                      ),
                    )
                  : FullWidthTable(
                      child: DataTable(
                        headingRowColor: WidgetStateProperty.all(GmuColors.slate100),
                        columns: const [
                          DataColumn(label: Text('DRIVER NAME', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                          DataColumn(label: Text('DRIVER ID', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                          DataColumn(label: Text('BUS NUMBER', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                          DataColumn(label: Text('FUEL TICKET ID', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                          DataColumn(label: Text('FUEL STATION NAME', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                          DataColumn(label: Text('FUEL QUANTITY', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)), numeric: true),
                          DataColumn(label: Text('FUEL AMOUNT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)), numeric: true),
                          DataColumn(label: Text('FUEL TYPE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                          DataColumn(label: Text('SCANNED DATE & TIME', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                          DataColumn(label: Text('BILL DETAILS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)), numeric: true),
                        ],
                        rows: filtered.map((b) {
                          final qty = num.tryParse(b['fuel_quantity']?.toString() ?? '0') ?? 0;
                          final amt = num.tryParse(b['fuel_amount']?.toString() ?? '0') ?? 0;
                          final fuelType = (b['fuel_type']?.toString() ?? 'DIESEL').toUpperCase();
                          return DataRow(
                            cells: [
                              DataCell(Text(b['driver_name']?.toString() ?? '—', style: const TextStyle(fontWeight: FontWeight.w600))),
                              DataCell(Text('#${b['driver_id'] ?? ''}', style: const TextStyle(fontFamily: 'monospace', color: GmuColors.slate600))),
                              DataCell(Text(b['bus_number']?.toString() ?? '—', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700))),
                              DataCell(Text(b['ticket_number']?.toString() ?? '—', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, color: GmuColors.maroon))),
                              DataCell(Text(b['fuel_station_name']?.toString() ?? '—')),
                              DataCell(Text('${qty.toStringAsFixed(2)} L', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.bold, color: GmuColors.emerald700))),
                              DataCell(Text(IstFormatter.formatInr(amt, decimals: 2), style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.bold, color: GmuColors.slate900))),
                              DataCell(
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: fuelType == 'PETROL' ? GmuColors.amber50 : GmuColors.blue50,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    fuelType,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: fuelType == 'PETROL' ? GmuColors.amber800 : GmuColors.blue800,
                                    ),
                                  ),
                                ),
                              ),
                              DataCell(Text(b['scanned_at_ist']?.toString() ?? '—', style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: GmuColors.slate500))),
                              DataCell(
                                OutlinedButton.icon(
                                  onPressed: () => _showBillDetailsDialog(b),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: GmuColors.maroon,
                                    side: const BorderSide(color: GmuColors.maroon),
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  ),
                                  icon: const Icon(Icons.visibility_outlined, size: 15),
                                  label: const Text('View Details', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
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
