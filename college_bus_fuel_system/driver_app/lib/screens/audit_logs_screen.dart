import 'dart:convert';
import 'package:flutter/material.dart';
import '../constants/bus_routes.dart';
import '../services/api_client.dart';
import '../theme/gmu_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/full_width_table.dart';
import '../widgets/page_header.dart';

class AuditLogsScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const AuditLogsScreen({super.key, this.onBack});

  @override
  State<AuditLogsScreen> createState() => _AuditLogsScreenState();
}

class _AuditLogsScreenState extends State<AuditLogsScreen> {
  List<Map<String, dynamic>> _logs = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _fetchLogs();
  }

  Future<void> _fetchLogs() async {
    setState(() => _loading = true);
    try {
      final res = await ApiClient.get('/audit-logs');
      if (mounted) {
        setState(() => _logs = (res['audit_logs'] as List?)?.cast<Map<String, dynamic>>() ?? []);
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _formatStateValue(dynamic val) {
    if (val == null) return '—';
    if (val is Map) {
      if (val.isEmpty) return '—';
      return val.entries.map((e) => '${e.key}: ${e.value ?? '—'}').join(', ');
    }
    final str = val.toString().trim();
    if (str.isEmpty || str == 'null') return '—';
    try {
      final decoded = jsonDecode(str);
      if (decoded is Map && decoded.isNotEmpty) {
        return decoded.entries.map((e) => '${e.key}: ${e.value ?? '—'}').join(', ');
      }
    } catch (_) {}
    return str;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Regulatory Audit Trail',
          subtitle: 'Permanent MySQL log of all administrative actions, role updates, fleet routes, and fuel ticket scans',
          onBack: widget.onBack,
          actions: [
            OutlinedButton.icon(onPressed: _fetchLogs, icon: const Icon(Icons.refresh, size: 16), label: const Text('Refresh Trail', style: TextStyle(fontSize: 12))),
          ],
        ),
        const SizedBox(height: 16),

        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: GmuColors.slate200)),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Official Audit Log Records (Latest First)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: GmuColors.slate700)),
              Text('Showing latest ${_logs.length} system events', style: const TextStyle(fontSize: 12, fontFamily: 'monospace', color: GmuColors.slate400)),
            ],
          ),
        ),
        const SizedBox(height: 16),

        Container(
          width: double.infinity,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: GmuColors.slate200)),
          clipBehavior: Clip.antiAlias,
          child: _loading
              ? const Padding(padding: EdgeInsets.all(36), child: Center(child: CircularProgressIndicator(color: GmuColors.maroon)))
              : _logs.isEmpty
                  ? const Padding(padding: EdgeInsets.all(36), child: Center(child: Text('No audit records found.', style: TextStyle(color: GmuColors.slate400))))
                  : FullWidthTable(
                      child: DataTable(
                        dataRowMinHeight: 52,
                        dataRowMaxHeight: 84,
                        columns: const [
                          DataColumn(label: Text('ID')),
                          DataColumn(label: Text('DATE & TIME')),
                          DataColumn(label: Text('USER / ADMIN')),
                          DataColumn(label: Text('ROLE')),
                          DataColumn(label: Text('MODULE')),
                          DataColumn(label: Text('ACTIVITY DESCRIPTION')),
                          DataColumn(label: Text('PREVIOUS VALUE')),
                          DataColumn(label: Text('NEW VALUE')),
                          DataColumn(label: Text('BUS ROUTE')),
                        ],
                        rows: _logs.map((log) {
                          final routeName = BusRouteCatalog.normalizeRoute(log['bus_route']?.toString()) ?? log['bus_route']?.toString();
                          final routeStops = routeName != null ? BusRouteCatalog.stopsFor(routeName) : null;
                          final prevText = _formatStateValue(log['previous_state']);
                          final newText = _formatStateValue(log['new_state']);
                          return DataRow(
                            cells: [
                              DataCell(Text('#${log['id'] ?? ''}', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, color: GmuColors.slate600))),
                              DataCell(Text(IstFormatter.formatDateTimeIST(log['created_at']), style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: GmuColors.slate500))),
                              DataCell(Text(log['actor_name']?.toString() ?? 'System', style: const TextStyle(fontWeight: FontWeight.w600))),
                              DataCell(Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(color: GmuColors.slate100, borderRadius: BorderRadius.circular(4), border: Border.all(color: GmuColors.slate200)),
                                child: Text(log['actor_role']?.toString() ?? 'SYSTEM', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, fontFamily: 'monospace')),
                              )),
                              DataCell(Text(log['module_name']?.toString() ?? log['entity_type']?.toString() ?? 'System', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: GmuColors.maroon))),
                              DataCell(ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 280),
                                child: Text(log['details']?.toString() ?? '—', overflow: TextOverflow.ellipsis, maxLines: 2, style: const TextStyle(fontSize: 12)),
                              )),
                              DataCell(ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 190),
                                child: Text(prevText, overflow: TextOverflow.ellipsis, maxLines: 2, style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: GmuColors.slate500)),
                              )),
                              DataCell(ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 190),
                                child: Text(newText, overflow: TextOverflow.ellipsis, maxLines: 2, style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: GmuColors.emerald700)),
                              )),
                              DataCell(
                                ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 240),
                                  child: (routeName == null || routeName.isEmpty)
                                      ? const Text('—', style: TextStyle(color: GmuColors.slate400))
                                      : Tooltip(
                                          message: routeStops ?? routeName,
                                          child: Text(
                                            routeName,
                                            overflow: TextOverflow.ellipsis,
                                            maxLines: 2,
                                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: GmuColors.maroon),
                                          ),
                                        ),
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
