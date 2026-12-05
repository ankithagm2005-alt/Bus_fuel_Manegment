import 'package:flutter/material.dart';
import '../constants/bus_routes.dart';
import '../services/api_client.dart';
import '../theme/gmu_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/full_width_table.dart';
import '../widgets/page_header.dart';

class FleetManagementScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const FleetManagementScreen({super.key, this.onBack});

  @override
  State<FleetManagementScreen> createState() => _FleetManagementScreenState();
}

class _FleetManagementScreenState extends State<FleetManagementScreen> {
  List<Map<String, dynamic>> _buses = [];
  List<Map<String, dynamic>> _drivers = [];
  List<Map<String, dynamic>> _routesCatalog = [];
  bool _loading = true;
  String _errorMsg = '';
  String _successMsg = '';

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        ApiClient.get('/buses'),
        ApiClient.get('/users', params: {'role': 'DRIVER'}),
        ApiClient.get('/buses/routes').catchError((_) => <String, dynamic>{'routes': []}),
      ]);
      if (mounted) {
        setState(() {
          _buses = (results[0]['buses'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _drivers = (results[1]['users'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _routesCatalog = (results[2]['routes'] as List?)?.cast<Map<String, dynamic>>() ?? [];
        });
      }
    } catch (_) {
      if (mounted) setState(() => _errorMsg = 'Failed to load fleet and driver data.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> _stopsForRouteName(String? routeName) {
    if (routeName == null || routeName.trim().isEmpty) return [];
    final norm = BusRouteCatalog.normalizeRoute(routeName) ?? routeName.trim();
    for (final r in _routesCatalog) {
      if ((r['route_name']?.toString().trim() ?? '').toLowerCase() == norm.toLowerCase()) {
        return (r['stops'] as List?)?.cast<Map<String, dynamic>>() ?? [];
      }
    }
    final fallback = BusRouteCatalog.stopsFor(norm);
    if (fallback == null) return [];
    final parts = fallback.split('→').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    return [
      for (var i = 0; i < parts.length; i++)
        {'stop_order': i + 1, 'stop_name': parts[i]},
    ];
  }

  Future<void> _showRouteStopsDialog(String busNumber, String routeName) async {
    final stops = _stopsForRouteName(routeName);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          '$busNumber • Assigned Route Stops',
          style: const TextStyle(fontFamily: 'serif', fontWeight: FontWeight.bold, fontSize: 17),
        ),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  routeName,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: GmuColors.maroon),
                ),
                const SizedBox(height: 12),
                for (var i = 0; i < stops.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: i == 0
                                ? GmuColors.emerald600
                                : (i == stops.length - 1 ? GmuColors.maroon : GmuColors.slate100),
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${stops[i]['stop_order'] ?? i + 1}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: (i == 0 || i == stops.length - 1) ? Colors.white : GmuColors.slate700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            stops[i]['stop_name']?.toString() ?? '',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: (i == 0 || i == stops.length - 1) ? FontWeight.w700 : FontWeight.w500,
                              color: GmuColors.slate900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  Future<void> _openBusDialog([Map<String, dynamic>? bus]) async {
    final isEdit = bus != null;
    final numCtrl = TextEditingController(text: bus?['bus_number']?.toString() ?? '');
    final regCtrl = TextEditingController(text: bus?['registration_number']?.toString() ?? '');
    final modelCtrl = TextEditingController(text: bus?['model_name']?.toString() ?? '');
    final capCtrl = TextEditingController(text: (bus?['fuel_tank_capacity'] ?? 150).toString());
    final odoCtrl = TextEditingController(text: (bus?['current_odometer'] ?? 0).toString());

    String driverId = bus?['assigned_driver_id']?.toString() ?? '';
    String status = bus?['status']?.toString() ?? 'ACTIVE';
    String fuelType = bus?['fuel_type']?.toString() ?? 'DIESEL';
    String? selectedRoute = BusRouteCatalog.normalizeRoute(bus?['bus_route']?.toString());

    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(isEdit ? 'Edit Bus: ${bus['bus_number']}' : 'Register New College Bus', style: const TextStyle(fontFamily: 'serif', fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(top: 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _input('Bus Number / Label', numCtrl, 'e.g., bus11'),
                  _input('Vehicle Registration Number', regCtrl, 'e.g., KA-01-AB-1234'),
                  _input('Model Name', modelCtrl, 'Tata Starbus Ultra'),
                  Row(
                    children: [
                      Expanded(child: _input('Tank Capacity (L)', capCtrl, '150', number: true)),
                      const SizedBox(width: 10),
                      Expanded(child: _input('Current Odometer (km)', odoCtrl, '0', number: true)),
                    ],
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: driverId,
                    decoration: const InputDecoration(labelText: 'Assign Regular Driver'),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('No Driver Assigned')),
                      ..._drivers.map((d) => DropdownMenuItem(value: d['id'].toString(), child: Text('${d['full_name']} (${d['username']})'))),
                    ],
                    onChanged: (v) => setLocal(() => driverId = v ?? ''),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: fuelType,
                          decoration: const InputDecoration(labelText: 'Fuel Type'),
                          items: const [
                            DropdownMenuItem(value: 'DIESEL', child: Text('DIESEL')),
                            DropdownMenuItem(value: 'CNG', child: Text('CNG')),
                            DropdownMenuItem(value: 'PETROL', child: Text('PETROL')),
                          ],
                          onChanged: (v) => setLocal(() => fuelType = v ?? 'DIESEL'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: status,
                          decoration: const InputDecoration(labelText: 'Status'),
                          items: const [
                            DropdownMenuItem(value: 'ACTIVE', child: Text('ACTIVE')),
                            DropdownMenuItem(value: 'MAINTENANCE', child: Text('MAINTENANCE')),
                            DropdownMenuItem(value: 'INACTIVE', child: Text('INACTIVE')),
                          ],
                          onChanged: (v) => setLocal(() => status = v ?? 'ACTIVE'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedRoute,
                    isExpanded: true,
                    itemHeight: null,
                    menuMaxHeight: 420,
                    decoration: const InputDecoration(
                      labelText: 'Select Bus Route',
                      hintText: 'Select Bus Route',
                    ),
                    selectedItemBuilder: (_) => BusRouteCatalog.items
                        .map(
                          (r) => Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              r.name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                            ),
                          ),
                        )
                        .toList(),
                    items: BusRouteCatalog.items.map((r) {
                      return DropdownMenuItem<String>(
                        value: r.name,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(r.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: GmuColors.maroon)),
                              const SizedBox(height: 2),
                              Text(r.stops, style: const TextStyle(fontSize: 11, color: GmuColors.slate600, height: 1.3)),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                    onChanged: (v) => setLocal(() => selectedRoute = v),
                  ),
                  if (selectedRoute != null && selectedRoute!.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: GmuColors.slate50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: GmuColors.slate200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ORDERED STOPS (${_stopsForRouteName(selectedRoute).length})',
                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: GmuColors.slate500),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _stopsForRouteName(selectedRoute)
                                .map((s) => '${s['stop_order']}. ${s['stop_name']}')
                                .join('  →  '),
                            style: const TextStyle(fontSize: 11.5, color: GmuColors.slate700, height: 1.4),
                          ),
                        ],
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
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: GmuColors.maroon, foregroundColor: Colors.white),
              child: Text(isEdit ? 'Save Changes' : 'Register Vehicle'),
            ),
          ],
        ),
      ),
    );

    if (saved != true) return;
    if (selectedRoute == null || selectedRoute!.isEmpty) {
      setState(() => _errorMsg = 'Please select a Bus Route from the dropdown.');
      return;
    }

    setState(() {
      _errorMsg = '';
      _successMsg = '';
    });

    try {
      final payload = {
        'bus_number': numCtrl.text.trim(),
        'registration_number': regCtrl.text.trim().toUpperCase(),
        'model_name': modelCtrl.text.trim(),
        'fuel_tank_capacity': double.tryParse(capCtrl.text.trim()) ?? 150.0,
        'fuel_type': fuelType,
        'current_odometer': double.tryParse(odoCtrl.text.trim()) ?? 0.0,
        'assigned_driver_id': driverId.isEmpty ? null : int.tryParse(driverId),
        'status': status,
        'bus_route': selectedRoute,
      };
      if (isEdit) {
        await ApiClient.put('/buses/${bus['id']}', payload);
        _successMsg = 'Bus ${numCtrl.text.trim()} updated successfully.';
      } else {
        await ApiClient.post('/buses', payload);
        _successMsg = 'Bus ${numCtrl.text.trim()} registered successfully.';
      }
      await _fetchData();
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorMsg = e.message);
    }
  }

  Future<void> _deleteBus(Map<String, dynamic> bus) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Bus', style: TextStyle(fontFamily: 'serif', fontWeight: FontWeight.bold)),
        content: Text('Delete college bus ${bus['bus_number']} (${bus['registration_number']})? This action will be logged in the Audit Trail.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: GmuColors.rose600, foregroundColor: Colors.white),
            child: const Text('Delete Bus'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() {
      _errorMsg = '';
      _successMsg = '';
    });
    try {
      final res = await ApiClient.delete('/buses/${bus['id']}');
      if (mounted) setState(() => _successMsg = res['message']?.toString() ?? 'Bus deleted.');
      await _fetchData();
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorMsg = e.message);
    }
  }

  Widget _input(String label, TextEditingController ctrl, String hint, {bool number = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: ctrl,
        keyboardType: number ? TextInputType.number : TextInputType.text,
        decoration: InputDecoration(labelText: label, hintText: hint),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'College Bus Fleet Inventory',
          subtitle: 'Configure buses, assign institutional routes, and manage driver assignments',
          onBack: widget.onBack,
          actions: [
            OutlinedButton.icon(onPressed: _fetchData, icon: const Icon(Icons.refresh, size: 16), label: const Text('Refresh', style: TextStyle(fontSize: 12))),
            ElevatedButton.icon(
              onPressed: () => _openBusDialog(),
              style: ElevatedButton.styleFrom(backgroundColor: GmuColors.maroon, foregroundColor: Colors.white),
              icon: const Icon(Icons.add, size: 17, color: GmuColors.goldMuted),
              label: const Text('Add Vehicle', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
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
              : FullWidthTable(
                  child: DataTable(
                    dataRowMinHeight: 56,
                    dataRowMaxHeight: 84,
                    columns: const [
                      DataColumn(label: Text('BUS LABEL')),
                      DataColumn(label: Text('REGISTRATION #')),
                      DataColumn(label: Text('MODEL & FUEL')),
                      DataColumn(label: Text('BUS ROUTE')),
                      DataColumn(label: Text('TANK'), numeric: true),
                      DataColumn(label: Text('ODOMETER'), numeric: true),
                      DataColumn(label: Text('ASSIGNED DRIVER')),
                      DataColumn(label: Text('STATUS')),
                      DataColumn(label: Text('ACTIONS'), numeric: true),
                    ],
                    rows: _buses.map((b) {
                      final active = b['status'] == 'ACTIVE';
                      final routeName = BusRouteCatalog.normalizeRoute(b['bus_route']?.toString());
                      final routeStops = routeName != null ? BusRouteCatalog.stopsFor(routeName) : null;
                      return DataRow(
                        cells: [
                          DataCell(Text(b['bus_number']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700))),
                          DataCell(Text(b['registration_number']?.toString() ?? '', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600))),
                          DataCell(Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(b['model_name']?.toString() ?? 'Standard Bus', style: const TextStyle(fontWeight: FontWeight.w600)),
                              Text(b['fuel_type']?.toString() ?? 'DIESEL', style: const TextStyle(fontSize: 10.5, color: GmuColors.slate500)),
                            ],
                          )),
                          DataCell(
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 320),
                              child: routeName == null
                                  ? const Text('Not assigned', style: TextStyle(fontSize: 12, color: GmuColors.slate400))
                                  : Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                routeName,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: GmuColors.maroon),
                                              ),
                                            ),
                                            InkWell(
                                              onTap: () => _showRouteStopsDialog(b['bus_number']?.toString() ?? 'Bus', routeName),
                                              child: Padding(
                                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                                child: Text(
                                                  'View Stops (${_stopsForRouteName(routeName).length})',
                                                  style: const TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: GmuColors.maroon,
                                                    decoration: TextDecoration.underline,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (routeStops != null)
                                          Text(
                                            routeStops,
                                            overflow: TextOverflow.ellipsis,
                                            maxLines: 2,
                                            style: const TextStyle(fontSize: 10.5, color: GmuColors.slate500),
                                          ),
                                      ],
                                    ),
                            ),
                          ),
                          DataCell(Text('${b['fuel_tank_capacity']} L')),
                          DataCell(Text('${IstFormatter.formatNumber(num.tryParse(b['current_odometer']?.toString() ?? '0'), decimals: 0)} km', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700))),
                          DataCell(Text(b['assigned_driver_name']?.toString() ?? 'Unassigned', style: TextStyle(fontWeight: FontWeight.w600, color: b['assigned_driver_name'] != null ? GmuColors.slate800 : GmuColors.slate400))),
                          DataCell(Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: active ? GmuColors.emerald50 : GmuColors.slate100,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: active ? GmuColors.emerald200 : GmuColors.slate200),
                            ),
                            child: Text(b['status']?.toString() ?? '', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: active ? GmuColors.emerald700 : GmuColors.slate600)),
                          )),
                          DataCell(
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                IconButton(
                                  tooltip: 'Edit Bus',
                                  onPressed: () => _openBusDialog(b),
                                  icon: const Icon(Icons.edit_outlined, size: 17, color: GmuColors.slate600),
                                ),
                                IconButton(
                                  tooltip: 'Delete Bus',
                                  onPressed: () => _deleteBus(b),
                                  icon: const Icon(Icons.delete_outline, size: 17, color: GmuColors.rose600),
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
