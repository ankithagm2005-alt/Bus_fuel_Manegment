import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../theme/gmu_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/full_width_table.dart';
import '../widgets/page_header.dart';
import '../widgets/status_badge.dart';

class FuelTicketsScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const FuelTicketsScreen({super.key, this.onBack});

  @override
  State<FuelTicketsScreen> createState() => _FuelTicketsScreenState();
}

class _FuelTicketsScreenState extends State<FuelTicketsScreen> {
  List<Map<String, dynamic>> _tickets = [];
  bool _loading = true;
  String _activeTab = 'ALL';
  String _search = '';
  String _actionError = '';
  String _actionSuccess = '';

  @override
  void initState() {
    super.initState();
    _fetchTickets();
  }

  Future<void> _fetchTickets() async {
    setState(() => _loading = true);
    try {
      final res = await ApiClient.get('/tickets');
      final list = (res['tickets'] as List?)?.cast<Map<String, dynamic>>() ?? [];
      if (mounted) setState(() => _tickets = list);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _approve(Map<String, dynamic> ticket) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Approve Fuel Ticket', style: TextStyle(fontFamily: 'serif', fontWeight: FontWeight.bold)),
        content: Text('Are you sure you want to approve fuel ticket ${ticket['ticket_number']} for ${ticket['bus_number']} (${ticket['requested_litres']} L)?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: GmuColors.emerald600, foregroundColor: Colors.white),
            child: const Text('Confirm Approve'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() {
      _actionError = '';
      _actionSuccess = '';
    });
    try {
      final res = await ApiClient.post('/tickets/${ticket['id']}/approve');
      if (mounted) {
        setState(() => _actionSuccess = res['message']?.toString() ?? 'Fuel ticket approved.');
      }
      await _fetchTickets();
    } on ApiException catch (e) {
      if (mounted) setState(() => _actionError = e.message);
    }
  }

  Future<void> _reject(Map<String, dynamic> ticket) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Reject Ticket ${ticket['ticket_number']}', style: const TextStyle(fontFamily: 'serif', fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Rejection Reason (Required):', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            TextField(
              controller: reasonCtrl,
              maxLines: 3,
              decoration: const InputDecoration(hintText: 'Provide reason for rejecting this fuel ticket...'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: GmuColors.rose600, foregroundColor: Colors.white),
            child: const Text('Confirm Reject'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (reasonCtrl.text.trim().isEmpty) {
      setState(() => _actionError = 'Please specify a rejection reason.');
      return;
    }

    setState(() {
      _actionError = '';
      _actionSuccess = '';
    });
    try {
      final res = await ApiClient.post('/tickets/${ticket['id']}/reject', {'rejection_reason': reasonCtrl.text.trim()});
      if (mounted) setState(() => _actionSuccess = res['message']?.toString() ?? 'Fuel ticket rejected.');
      await _fetchTickets();
    } on ApiException catch (e) {
      if (mounted) setState(() => _actionError = e.message);
    }
  }

  void _showTicketDetail(Map<String, dynamic> t) {
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.confirmation_number, color: GmuColors.maroon),
            const SizedBox(width: 8),
            Text(t['ticket_number']?.toString() ?? 'Ticket', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.bold)),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StatusBadge(status: t['status']?.toString() ?? 'PENDING', ticketMode: true),
              const SizedBox(height: 12),
              _kv('Driver', '${t['driver_name']} (@${t['driver_username']})'),
              _kv('Bus', '${t['bus_number']} (${t['bus_registration'] ?? '—'})'),
              _kv('Fuel Type', t['fuel_type']?.toString() ?? 'DIESEL'),
              _kv('Requested Litres', '${t['requested_litres']} L'),
              _kv('Odometer', '${t['odometer_reading']} km'),
              _kv('Reason', t['reason']?.toString() ?? '—'),
              _kv('Fuel Station Scan', (t['is_scanned'] == true || t['scan_status'] == 'Scanned') ? 'Scanned' : 'Not Scanned'),
              _kv('Raised At', IstFormatter.formatDateTimeIST(t['created_at'])),
              if (t['dispense_status'] == 'DISPENSED') ...[
                const Divider(),
                _kv('Dispensed Litres', '${t['dispensed_litres']} L'),
                _kv('Dispensed Station', t['bunk_name']?.toString() ?? '—'),
                _kv('Dispensed At', IstFormatter.formatDateTimeIST(t['dispensed_at'])),
              ],
              if (t['rejection_reason'] != null && t['rejection_reason'].toString().isNotEmpty)
                _kv('Rejection Reason', t['rejection_reason'].toString()),
            ],
          ),
        ),
        actions: [
          if (t['status'] == 'PENDING') ...[
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _reject(t);
              },
              child: const Text('Reject', style: TextStyle(color: GmuColors.rose700)),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                _approve(t);
              },
              style: ElevatedButton.styleFrom(backgroundColor: GmuColors.emerald600, foregroundColor: Colors.white),
              child: const Text('Approve'),
            ),
          ],
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        ],
      ),
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 120, child: Text(k, style: const TextStyle(fontSize: 12, color: GmuColors.slate500, fontWeight: FontWeight.w600))),
          Expanded(child: Text(v, style: const TextStyle(fontSize: 12, color: GmuColors.slate900, fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _tickets.where((t) {
      if (_activeTab != 'ALL' && t['status'] != _activeTab) return false;
      if (_search.trim().isEmpty) return true;
      final q = _search.toLowerCase();
      return (t['ticket_number']?.toString().toLowerCase().contains(q) ?? false) ||
          (t['driver_name']?.toString().toLowerCase().contains(q) ?? false) ||
          (t['bus_number']?.toString().toLowerCase().contains(q) ?? false) ||
          (t['bus_registration']?.toString().toLowerCase().contains(q) ?? false);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Fuel Authorization Tickets',
          subtitle: 'Review pre-refuelling requests, approve QR authorizations, or reject invalid requests',
          onBack: widget.onBack,
          actions: [
            OutlinedButton.icon(
              onPressed: _fetchTickets,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Refresh', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
        const SizedBox(height: 16),

        if (_actionError.isNotEmpty)
          _banner(_actionError, GmuColors.rose50, GmuColors.rose200, GmuColors.rose700),
        if (_actionSuccess.isNotEmpty)
          _banner(_actionSuccess, GmuColors.emerald50, GmuColors.emerald200, GmuColors.emerald800),

        // Filter tabs & search
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: GmuColors.slate200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final tab in [
                    ('ALL', 'All Tickets (${_tickets.length})'),
                    ('PENDING', 'Pending (${_tickets.where((t) => t['status'] == 'PENDING').length})'),
                    ('APPROVED', 'Approved (${_tickets.where((t) => t['status'] == 'APPROVED').length})'),
                    ('BILL_SUBMITTED', 'Bill Submitted (${_tickets.where((t) => t['status'] == 'BILL_SUBMITTED').length})'),
                    ('REJECTED', 'Rejected (${_tickets.where((t) => t['status'] == 'REJECTED').length})'),
                  ])
                    ChoiceChip(
                      label: Text(tab.$2, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: _activeTab == tab.$1 ? GmuColors.gold : GmuColors.slate700)),
                      selected: _activeTab == tab.$1,
                      selectedColor: GmuColors.maroon,
                      backgroundColor: GmuColors.slate100,
                      onSelected: (_) => setState(() => _activeTab = tab.$1),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                onChanged: (v) => setState(() => _search = v),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search, size: 18, color: GmuColors.slate400),
                  hintText: 'Search ticket #, driver name, or bus number...',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Tickets Table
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
                      child: Center(child: Text('No fuel tickets match the current filter.', style: TextStyle(color: GmuColors.slate400, fontSize: 13))),
                    )
                  : FullWidthTable(
                      child: DataTable(
                        columns: const [
                          DataColumn(label: Text('TICKET #')),
                          DataColumn(label: Text('DRIVER & BUS')),
                          DataColumn(label: Text('VOLUME')),
                          DataColumn(label: Text('DISPENSE')),
                          DataColumn(label: Text('STATUS')),
                          DataColumn(label: Text('RAISED AT')),
                          DataColumn(label: Text('ACTIONS'), numeric: true),
                        ],
                        rows: filtered.map((t) {
                          final dispensed = t['dispense_status'] == 'DISPENSED';
                          final isPending = t['status'] == 'PENDING';
                          final isScanned = t['is_scanned'] == true || t['scan_status'] == 'Scanned' || dispensed;
                          return DataRow(
                            cells: [
                              DataCell(Text(t['ticket_number']?.toString() ?? '', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, color: GmuColors.maroon))),
                              DataCell(Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(t['driver_name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                                  Text('${t['bus_number']} • ${t['bus_registration'] ?? ''}', style: const TextStyle(fontSize: 11, color: GmuColors.slate500)),
                                ],
                              )),
                              DataCell(Text('${t['requested_litres']} L (${t['fuel_type']})', style: const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'monospace'))),
                              DataCell(Text(
                                dispensed ? 'Dispensed (${t['dispensed_litres']} L)' : (t['status'] == 'APPROVED' ? 'Awaiting Bunk' : '—'),
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: dispensed ? GmuColors.emerald700 : GmuColors.slate500),
                              )),
                              DataCell(StatusBadge(status: t['status']?.toString() ?? 'PENDING', ticketMode: true)),
                              DataCell(Text(IstFormatter.formatDateTimeIST(t['created_at']), style: const TextStyle(fontSize: 11.5, color: GmuColors.slate600))),
                              DataCell(
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    if (isPending) ...[
                                      ElevatedButton.icon(
                                        onPressed: () => _approve(t),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: GmuColors.emerald600,
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                          minimumSize: const Size(0, 32),
                                        ),
                                        icon: const Icon(Icons.check, size: 14),
                                        label: const Text('Accept', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                                      ),
                                      const SizedBox(width: 6),
                                      ElevatedButton.icon(
                                        onPressed: () => _reject(t),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: GmuColors.rose600,
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                          minimumSize: const Size(0, 32),
                                        ),
                                        icon: const Icon(Icons.close, size: 14),
                                        label: const Text('Reject', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                                      ),
                                      const SizedBox(width: 6),
                                    ],
                                    Tooltip(
                                      message: 'Updated automatically when Fuel Station scans QR code',
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: isScanned ? GmuColors.emerald50 : GmuColors.slate100,
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: isScanned ? GmuColors.emerald200 : GmuColors.slate200),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              isScanned ? Icons.qr_code_2 : Icons.qr_code_2_outlined,
                                              size: 14,
                                              color: isScanned ? GmuColors.emerald700 : GmuColors.slate500,
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              isScanned ? 'Scanned' : 'Not Scanned',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                                color: isScanned ? GmuColors.emerald700 : GmuColors.slate500,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    OutlinedButton.icon(
                                      onPressed: () => _showTicketDetail(t),
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        minimumSize: const Size(0, 32),
                                        side: const BorderSide(color: GmuColors.slate200),
                                      ),
                                      icon: const Icon(Icons.visibility_outlined, size: 15, color: GmuColors.slate700),
                                      label: const Text('View', style: TextStyle(fontSize: 11.5, color: GmuColors.slate700, fontWeight: FontWeight.w600)),
                                    ),
                                  ],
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

  Widget _banner(String msg, Color bg, Color border, Color fg) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10), border: Border.all(color: border)),
      child: Text(msg, style: TextStyle(fontSize: 12.5, color: fg, fontWeight: FontWeight.w600)),
    );
  }
}
