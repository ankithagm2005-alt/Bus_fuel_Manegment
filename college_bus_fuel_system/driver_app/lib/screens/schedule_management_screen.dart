import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../theme/gmu_theme.dart';
import '../widgets/full_width_table.dart';
import '../widgets/page_header.dart';

class ScheduleManagementScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const ScheduleManagementScreen({super.key, this.onBack});

  @override
  State<ScheduleManagementScreen> createState() => _ScheduleManagementScreenState();
}

class _ScheduleManagementScreenState extends State<ScheduleManagementScreen> {
  List<Map<String, dynamic>> _routes = [];
  List<Map<String, dynamic>> _buses = [];
  List<Map<String, dynamic>> _schedules = [];
  bool _loading = true;
  String _errorMsg = '';
  String _successMsg = '';

  @override
  void initState() {
    super.initState();
    _fetchAll();
  }

  Future<void> _fetchAll() async {
    setState(() => _loading = true);
    try {
      final res = await ApiClient.get('/schedules');
      if (mounted) {
        setState(() {
          _routes = (res['routes'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _buses = (res['buses'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _schedules = (res['schedules'] as List?)?.cast<Map<String, dynamic>>() ?? [];
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorMsg = e.message);
    } catch (_) {
      if (mounted) setState(() => _errorMsg = 'Failed to load bus schedules.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openScheduleDialog([Map<String, dynamic>? existing]) async {
    if (_buses.isEmpty || _routes.isEmpty) {
      setState(() => _errorMsg = 'Register at least one active bus and route before creating a schedule.');
      return;
    }

    final isEdit = existing != null;
    int selectedBusId = isEdit
        ? int.parse(existing['bus_id'].toString())
        : int.parse(_buses.first['id'].toString());
    int selectedRouteId = isEdit
        ? int.parse(existing['route_id'].toString())
        : int.parse(_routes.first['id'].toString());
    String shiftPeriod = isEdit ? existing['shift_period'].toString() : 'MORNING';
    int shiftNumber = isEdit ? int.parse(existing['shift_number'].toString()) : 1;
    bool isActive = isEdit ? (existing['is_active'] == true || existing['is_active'] == 1) : true;

    String toDisplayClock(String raw24) {
      final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(raw24.trim());
      if (m == null) return raw24.trim();
      var h = int.parse(m.group(1)!);
      final mm = m.group(2)!;
      if (h == 0) {
        h = 12;
      } else if (h > 12) {
        h -= 12;
      }
      return '${h.toString().padLeft(2, '0')}:$mm';
    }

    bool isValidClockInput(String raw) {
      final t = raw.trim();
      if (t.isEmpty) return false;
      final m = RegExp(r'^(\d{1,2})[:.](\d{2})(?:\s*(?:AM|PM))?$', caseSensitive: false).firstMatch(t);
      if (m == null) return false;
      final h = int.parse(m.group(1)!);
      final min = int.parse(m.group(2)!);
      return h >= 0 && h <= 23 && min >= 0 && min <= 59;
    }

    final existingStopTimes = <int, String>{};
    if (isEdit) {
      final stList = (existing['stop_times'] as List?)?.cast<Map<String, dynamic>>() ?? [];
      for (final st in stList) {
        final sid = int.tryParse(st['route_stop_id'].toString());
        final tm = st['arrival_time_24h']?.toString() ?? '';
        if (sid != null && tm.isNotEmpty) existingStopTimes[sid] = toDisplayClock(tm);
      }
    }

    final timeCtrls = <int, TextEditingController>{};
    String dialogError = '';

    List<Map<String, dynamic>> stopsForRoute(int rid) {
      final r = _routes.firstWhere(
        (item) => int.parse(item['id'].toString()) == rid,
        orElse: () => <String, dynamic>{},
      );
      return (r['stops'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    }

    void syncControllers(int rid, {bool overwriteDefaults = false}) {
      final stops = stopsForRoute(rid);
      for (final s in stops) {
        final sid = int.parse(s['id'].toString());
        if (!timeCtrls.containsKey(sid) || overwriteDefaults) {
          final existingVal = existingStopTimes[sid] ?? '';
          final defaultVal = (shiftPeriod == 'MORNING' && shiftNumber == 1)
              ? (s['default_time_24h']?.toString() ?? '')
              : '';
          timeCtrls[sid]?.dispose();
          timeCtrls[sid] = TextEditingController(text: existingVal.isNotEmpty ? existingVal : defaultVal);
        }
      }
    }

    syncControllers(selectedRouteId);

    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final currentStops = stopsForRoute(selectedRouteId);
          final maxShift = shiftPeriod == 'MORNING' ? 3 : 2;
          if (shiftNumber > maxShift) shiftNumber = 1;

          return AlertDialog(
            title: Text(
              isEdit ? 'Edit Bus Schedule' : 'Add Fixed Bus Schedule',
              style: const TextStyle(fontFamily: 'serif', fontWeight: FontWeight.bold),
            ),
            content: SizedBox(
              width: 520,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<int>(
                      initialValue: selectedBusId,
                      decoration: const InputDecoration(labelText: 'Bus'),
                      items: _buses.map((b) {
                        final bid = int.parse(b['id'].toString());
                        return DropdownMenuItem(
                          value: bid,
                          child: Text('${b['bus_number']} (${b['registration_number']})'),
                        );
                      }).toList(),
                      onChanged: isEdit ? null : (v) => setLocal(() => selectedBusId = v ?? selectedBusId),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int>(
                      initialValue: selectedRouteId,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Route'),
                      items: _routes.map((r) {
                        final rid = int.parse(r['id'].toString());
                        return DropdownMenuItem(
                          value: rid,
                          child: Text(r['route_name']?.toString() ?? '', overflow: TextOverflow.ellipsis),
                        );
                      }).toList(),
                      onChanged: (v) {
                        if (v == null) return;
                        setLocal(() {
                          selectedRouteId = v;
                          syncControllers(v, overwriteDefaults: true);
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: shiftPeriod,
                            decoration: const InputDecoration(labelText: 'Shift Period'),
                            items: const [
                              DropdownMenuItem(value: 'MORNING', child: Text('MORNING')),
                              DropdownMenuItem(value: 'EVENING', child: Text('EVENING')),
                            ],
                            onChanged: (v) {
                              if (v == null) return;
                              setLocal(() {
                                shiftPeriod = v;
                                if (shiftPeriod == 'EVENING' && shiftNumber > 2) shiftNumber = 1;
                                syncControllers(selectedRouteId, overwriteDefaults: !isEdit);
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            initialValue: shiftNumber,
                            decoration: const InputDecoration(labelText: 'Shift Number'),
                            items: [
                              for (var i = 1; i <= maxShift; i++)
                                DropdownMenuItem(value: i, child: Text('Shift $i')),
                            ],
                            onChanged: (v) {
                              if (v == null) return;
                              setLocal(() {
                                shiftNumber = v;
                                syncControllers(selectedRouteId, overwriteDefaults: !isEdit);
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<bool>(
                      initialValue: isActive,
                      decoration: const InputDecoration(labelText: 'Route Status'),
                      items: const [
                        DropdownMenuItem(value: true, child: Text('Active')),
                        DropdownMenuItem(value: false, child: Text('Deactive')),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setLocal(() => isActive = v);
                      },
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'STOP-WISE ARRIVAL TIMES ($shiftPeriod • ${shiftPeriod == 'MORNING' ? 'AM' : 'PM'} AUTO-APPLIED)',
                            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: GmuColors.slate500),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    for (final s in currentStops) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: Text(
                                '${s['stop_order']}. ${s['stop_name']}',
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: timeCtrls[int.parse(s['id'].toString())],
                                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
                                      onChanged: (_) {
                                        if (dialogError.isNotEmpty) setLocal(() => dialogError = '');
                                      },
                                      decoration: InputDecoration(
                                        hintText: shiftPeriod == 'MORNING' ? '07:15' : '04:15',
                                        isDense: true,
                                        suffixIcon: IconButton(
                                          tooltip: 'Pick Time',
                                          icon: const Icon(Icons.access_time, size: 17),
                                          onPressed: () async {
                                            final picked = await showTimePicker(
                                              context: ctx,
                                              initialTime: TimeOfDay(hour: shiftPeriod == 'MORNING' ? 7 : 16, minute: 0),
                                            );
                                            if (picked != null) {
                                              final displayH = picked.hourOfPeriod == 0 ? 12 : picked.hourOfPeriod;
                                              final hh = displayH.toString().padLeft(2, '0');
                                              final mm = picked.minute.toString().padLeft(2, '0');
                                              timeCtrls[int.parse(s['id'].toString())]!.text = '$hh:$mm';
                                              if (dialogError.isNotEmpty) setLocal(() => dialogError = '');
                                            }
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: GmuColors.maroon.withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: GmuColors.maroon.withValues(alpha: 0.2)),
                                    ),
                                    child: Text(
                                      shiftPeriod == 'MORNING' ? 'AM' : 'PM',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: GmuColors.maroon,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (dialogError.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF1F2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFFECDD3)),
                        ),
                        child: Text(
                          dialogError,
                          style: const TextStyle(fontSize: 12, color: GmuColors.rose600, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              ElevatedButton(
                onPressed: () {
                  for (final s in currentStops) {
                    final sid = int.parse(s['id'].toString());
                    final val = timeCtrls[sid]?.text ?? '';
                    if (!isValidClockInput(val)) {
                      setLocal(() {
                        dialogError =
                            'Please enter arrival time (e.g. ${shiftPeriod == 'MORNING' ? '07:15' : '04:15'}) for stop "${s['stop_name']}".';
                      });
                      return;
                    }
                  }
                  Navigator.pop(ctx, true);
                },
                style: ElevatedButton.styleFrom(backgroundColor: GmuColors.maroon, foregroundColor: Colors.white),
                child: Text(isEdit ? 'Save Schedule' : 'Create Schedule'),
              ),
            ],
          );
        },
      ),
    );

    final selectedStops = stopsForRoute(selectedRouteId);
    final payloadStopTimes = selectedStops.map((s) {
      final sid = int.parse(s['id'].toString());
      return {
        'route_stop_id': sid,
        'arrival_time': timeCtrls[sid]?.text.trim() ?? '',
      };
    }).toList();

    for (final c in timeCtrls.values) {
      c.dispose();
    }

    if (saved != true) return;

    setState(() {
      _errorMsg = '';
      _successMsg = '';
    });

    try {
      final payload = {
        'bus_id': selectedBusId,
        'route_id': selectedRouteId,
        'shift_period': shiftPeriod,
        'shift_number': shiftNumber,
        'is_active': isActive,
        'stop_times': payloadStopTimes,
      };
      if (isEdit) {
        final res = await ApiClient.put('/schedules/${existing['id']}', payload);
        _successMsg = res['message']?.toString() ?? 'Schedule updated.';
      } else {
        final res = await ApiClient.post('/schedules', payload);
        _successMsg = res['message']?.toString() ?? 'Schedule created.';
      }
      await _fetchAll();
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorMsg = e.message);
    }
  }

  Future<void> _toggleScheduleStatus(Map<String, dynamic> sc) async {
    final currentlyActive = sc['is_active'] == true || sc['is_active'] == 1;
    final nextActive = !currentlyActive;

    setState(() {
      _errorMsg = '';
      _successMsg = '';
    });
    try {
      final res = await ApiClient.put('/schedules/${sc['id']}', {'is_active': nextActive});
      if (mounted) {
        setState(() {
          _successMsg = res['message']?.toString() ??
              (nextActive ? 'Route schedule activated.' : 'Route schedule deactivated.');
        });
      }
      await _fetchAll();
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorMsg = e.message);
    }
  }

  Future<void> _deleteSchedule(Map<String, dynamic> s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Bus Schedule', style: TextStyle(fontFamily: 'serif', fontWeight: FontWeight.bold)),
        content: Text('Delete ${s['shift_label']} schedule for ${s['bus_number']} (${s['route_name']})?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: GmuColors.rose600, foregroundColor: Colors.white),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() {
      _errorMsg = '';
      _successMsg = '';
    });
    try {
      final res = await ApiClient.delete('/schedules/${s['id']}');
      if (mounted) setState(() => _successMsg = res['message']?.toString() ?? 'Schedule deleted.');
      await _fetchAll();
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorMsg = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Bus Shift Schedules',
          subtitle: 'Configure fixed Morning (Shifts 1–3) & Evening (Shifts 1–2) stop timetables for Student Portal',
          onBack: widget.onBack,
          actions: [
            OutlinedButton.icon(onPressed: _fetchAll, icon: const Icon(Icons.refresh, size: 16), label: const Text('Refresh', style: TextStyle(fontSize: 12))),
            ElevatedButton.icon(
              onPressed: () => _openScheduleDialog(),
              style: ElevatedButton.styleFrom(backgroundColor: GmuColors.maroon, foregroundColor: Colors.white),
              icon: const Icon(Icons.add, size: 17, color: GmuColors.goldMuted),
              label: const Text('Add Bus Schedule', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
            ),
          ],
        ),
        const SizedBox(height: 16),

        if (_errorMsg.isNotEmpty) _banner(_errorMsg, GmuColors.rose50, GmuColors.rose200, GmuColors.rose700),
        if (_successMsg.isNotEmpty) _banner(_successMsg, GmuColors.emerald50, GmuColors.emerald200, GmuColors.emerald800),

        Container(
          width: double.infinity,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: GmuColors.slate200)),
          clipBehavior: Clip.antiAlias,
          child: _loading
              ? const Padding(padding: EdgeInsets.all(36), child: Center(child: CircularProgressIndicator(color: GmuColors.maroon)))
              : _schedules.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(36),
                      child: Center(
                        child: Text(
                          'No fixed bus shift schedules configured yet. Click "Add Bus Schedule" to assign real shift arrival times.',
                          style: TextStyle(color: GmuColors.slate500, fontSize: 13),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : FullWidthTable(
                      child: DataTable(
                        columns: const [
                          DataColumn(label: Text('SHIFT')),
                          DataColumn(label: Text('BUS')),
                          DataColumn(label: Text('ROUTE')),
                          DataColumn(label: Text('FIRST -> LAST STOP')),
                          DataColumn(label: Text('STATUS')),
                          DataColumn(label: Text('ACTIONS'), numeric: true),
                        ],
                        rows: _schedules.map((sc) {
                          final stops = (sc['stop_times'] as List?)?.cast<Map<String, dynamic>>() ?? [];
                          final isActive = sc['is_active'] == true || sc['is_active'] == 1;
                          final span = stops.isNotEmpty
                              ? '${stops.first['arrival_time_formatted']} -> ${stops.last['arrival_time_formatted']} (${stops.length} stops)'
                              : '—';
                          return DataRow(
                            cells: [
                              DataCell(
                                Text(
                                  sc['shift_label']?.toString() ?? '',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: isActive ? GmuColors.maroon : GmuColors.slate400,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  '${sc['bus_number']} (${sc['registration_number']})',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontWeight: FontWeight.w600,
                                    color: isActive ? GmuColors.slate900 : GmuColors.slate400,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  sc['route_name']?.toString() ?? '',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: isActive ? GmuColors.slate900 : GmuColors.slate400,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  span,
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 12,
                                    color: isActive ? GmuColors.slate700 : GmuColors.slate400,
                                  ),
                                ),
                              ),
                              DataCell(
                                Tooltip(
                                  message: isActive ? 'Click to Deactivate' : 'Click to Activate',
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(999),
                                    onTap: () => _toggleScheduleStatus(sc),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: isActive ? GmuColors.emerald50 : GmuColors.rose50,
                                        borderRadius: BorderRadius.circular(999),
                                        border: Border.all(
                                          color: isActive ? GmuColors.emerald200 : GmuColors.rose200,
                                        ),
                                      ),
                                      child: Text(
                                        isActive ? 'Active' : 'Deactive',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: isActive ? GmuColors.emerald700 : GmuColors.rose700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              DataCell(Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  IconButton(
                                    tooltip: 'Edit Schedule',
                                    onPressed: () => _openScheduleDialog(sc),
                                    icon: const Icon(Icons.edit_outlined, size: 17, color: GmuColors.slate600),
                                  ),
                                  IconButton(
                                    tooltip: 'Delete Schedule',
                                    onPressed: () => _deleteSchedule(sc),
                                    icon: const Icon(Icons.delete_outline, size: 17, color: GmuColors.rose600),
                                  ),
                                ],
                              )),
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
