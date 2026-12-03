import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../theme/gmu_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/full_width_table.dart';
import '../widgets/page_header.dart';
import '../widgets/status_badge.dart';

class DriverTicketHistoryScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const DriverTicketHistoryScreen({super.key, this.onBack});

  @override
  State<DriverTicketHistoryScreen> createState() => _DriverTicketHistoryScreenState();
}

class _DriverTicketHistoryScreenState extends State<DriverTicketHistoryScreen> {
  List<Map<String, dynamic>> _tickets = [];
  bool _loading = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _loadTickets();
  }

  Future<void> _loadTickets() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final res = await ApiClient.get('/tickets');
      if (mounted) {
        setState(() {
          _tickets = (res['tickets'] as List?)?.cast<Map<String, dynamic>>() ?? [];
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Failed to load fuel ticket history.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'My Fuel Ticket History',
          subtitle: 'View all raised fuel tickets, approval status, and fuel station dispensing logs',
          onBack: widget.onBack,
          leadingIcon: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: GmuColors.maroon, borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.history, color: GmuColors.goldMuted, size: 20),
          ),
          actions: [
            OutlinedButton.icon(
              onPressed: _loading ? null : _loadTickets,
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

        Container(
          width: double.infinity,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: GmuColors.slate200)),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('My Fuel Ticket History', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    Text('${_tickets.length} Tickets', style: const TextStyle(fontSize: 12, fontFamily: 'monospace', color: GmuColors.slate400)),
                  ],
                ),
              ),
              const Divider(height: 1, color: GmuColors.slate200),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(42),
                  child: Center(child: CircularProgressIndicator(color: GmuColors.maroon)),
                )
              else if (_tickets.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: Text('No fuel tickets raised yet.', style: TextStyle(color: GmuColors.slate400))),
                )
              else
                FullWidthTable(
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('TICKET #')),
                      DataColumn(label: Text('BUS')),
                      DataColumn(label: Text('LITRES'), numeric: true),
                      DataColumn(label: Text('REASON')),
                      DataColumn(label: Text('STATUS')),
                      DataColumn(label: Text('STATION SCAN')),
                      DataColumn(label: Text('RAISED AT')),
                    ],
                    rows: _tickets.map((t) {
                      final reasonText = (t['reason']?.toString().trim() ?? '');
                      final isDispensed = t['dispense_status'] == 'DISPENSED';
                      final isScanned = t['is_scanned'] == true || t['scan_status'] == 'Scanned' || isDispensed;
                      return DataRow(
                        cells: [
                          DataCell(Text(t['ticket_number']?.toString() ?? '', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, color: GmuColors.maroon))),
                          DataCell(Text(t['bus_number']?.toString() ?? '')),
                          DataCell(Text('${t['requested_litres']} L', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700))),
                          DataCell(ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 260),
                            child: Text(reasonText.isEmpty ? '—' : reasonText, overflow: TextOverflow.ellipsis, maxLines: 2),
                          )),
                          DataCell(StatusBadge(status: t['status']?.toString() ?? 'PENDING', ticketMode: true)),
                          DataCell(Text(
                            isDispensed
                                ? 'Dispensed (${t['dispensed_litres']} L)'
                                : (isScanned ? 'Scanned' : 'Not Scanned'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: isScanned ? GmuColors.emerald700 : GmuColors.slate500,
                            ),
                          )),
                          DataCell(Text(IstFormatter.formatDateTimeIST(t['created_at']), style: const TextStyle(fontSize: 11.5, color: GmuColors.slate500))),
                        ],
                      );
                    }).toList(),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
