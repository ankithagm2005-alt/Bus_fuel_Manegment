import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../theme/gmu_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/full_width_table.dart';

class AuditLogsScreen extends StatefulWidget {
  const AuditLogsScreen({super.key});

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

  @override
  Widget build(BuildContext context) {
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
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Regulatory Audit Trail', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, fontFamily: 'serif', color: GmuColors.slate900)),
                SizedBox(height: 2),
                Text('Immutable log of all administrative actions, status transitions, and data submissions', style: TextStyle(fontSize: 12.5, color: GmuColors.slate500)),
              ],
            ),
            OutlinedButton.icon(onPressed: _fetchLogs, icon: const Icon(Icons.refresh, size: 16), label: const Text('Refresh Trail', style: TextStyle(fontSize: 12))),
          ],
          ),
        ),
        const SizedBox(height: 16),

        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: GmuColors.slate200)),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Official Audit Log Records', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: GmuColors.slate700)),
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
                        headingRowColor: WidgetStateProperty.all(GmuColors.slate100),
                        columns: const [
                          DataColumn(label: Text('TIMESTAMP', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate700))),
                          DataColumn(label: Text('ACTOR', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate700))),
                          DataColumn(label: Text('ROLE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate700))),
                          DataColumn(label: Text('ACTION', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate700))),
                          DataColumn(label: Text('ENTITY', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate700))),
                          DataColumn(label: Text('EVENT DETAILS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate700))),
                          DataColumn(label: Text('IP ADDRESS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate700))),
                        ],
                        rows: _logs.map((log) {
                          return DataRow(
                            cells: [
                              DataCell(Text(IstFormatter.formatDateTimeIST(log['created_at']), style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: GmuColors.slate500))),
                              DataCell(Text(log['actor_name']?.toString() ?? 'System', style: const TextStyle(fontWeight: FontWeight.w600))),
                              DataCell(Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(color: GmuColors.slate100, borderRadius: BorderRadius.circular(4), border: Border.all(color: GmuColors.slate200)),
                                child: Text(log['actor_role']?.toString() ?? 'SYSTEM', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, fontFamily: 'monospace')),
                              )),
                              DataCell(Text(log['action']?.toString() ?? '', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, color: GmuColors.blue700))),
                              DataCell(Text('${log['entity_type'] ?? ''} ${log['entity_id'] != null ? '#${log['entity_id']}' : ''}', style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5))),
                              DataCell(SizedBox(width: 320, child: Text(log['details']?.toString() ?? '—', overflow: TextOverflow.ellipsis, maxLines: 2, style: const TextStyle(fontSize: 12)))),
                              DataCell(Text(log['ip_address']?.toString() ?? '127.0.0.1', style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: GmuColors.slate400))),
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
