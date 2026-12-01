import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../theme/gmu_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/full_width_table.dart';

class FleetManagementScreen extends StatefulWidget {
  const FleetManagementScreen({super.key});

  @override
  State<FleetManagementScreen> createState() => _FleetManagementScreenState();
}

class _FleetManagementScreenState extends State<FleetManagementScreen> {
  List<Map<String, dynamic>> _buses = [];
  List<Map<String, dynamic>> _drivers = [];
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
      final res = await ApiClient.get('/buses');
      final usrRes = await ApiClient.get('/users', params: {'role': 'DRIVER'});
      if (mounted) {
        setState(() {
          _buses = (res['buses'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _drivers = (usrRes['users'] as List?)?.cast<Map<String, dynamic>>() ?? [];
        });
      }
    } catch (_) {
      if (mounted) setState(() => _errorMsg = 'Failed to load fleet and driver data.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openBusDialog([Map<String, dynamic>? bus]) async {
    final isEdit = bus != null;
    final numCtrl = TextEditingController(text: bus?['bus_number']?.toString() ?? '');
    final regCtrl = TextEditingController(text: bus?['registration_number']?.toString() ?? '');
    final modelCtrl = TextEditingController(text: bus?['model_name']?.toString() ?? '');
    final capCtrl = TextEditingController(text: (bus?['fuel_tank_capacity'] ?? 150).toString());
    final odoCtrl = TextEditingController(text: (bus?['current_odometer'] ?? 0).toString());
    final startCtrl = TextEditingController(text: bus?['starting_point']?.toString() ?? '');
    final endCtrl = TextEditingController(text: bus?['ending_point']?.toString() ?? '');

    String driverId = bus?['assigned_driver_id']?.toString() ?? '';
    String status = bus?['status']?.toString() ?? 'ACTIVE';
    String fuelType = bus?['fuel_type']?.toString() ?? 'DIESEL';

    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(isEdit ? 'Edit Bus: ${bus['bus_number']}' : 'Register New College Bus', style: const TextStyle(fontFamily: 'serif', fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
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
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _input('Starting Point', startCtrl, 'Campus North Gate')),
                      const SizedBox(width: 10),
                      Expanded(child: _input('Ending Point', endCtrl, 'City Central Depot')),
                    ],
                  ),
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
        'starting_point': startCtrl.text.trim().isEmpty ? null : startCtrl.text.trim(),
        'ending_point': endCtrl.text.trim().isEmpty ? null : endCtrl.text.trim(),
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
                Text('College Bus Fleet Inventory', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, fontFamily: 'serif', color: GmuColors.slate900)),
                SizedBox(height: 2),
                Text('Configure buses, monitor fuel tank ratings, and manage permanent driver assignments', style: TextStyle(fontSize: 12.5, color: GmuColors.slate500)),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton.icon(onPressed: _fetchData, icon: const Icon(Icons.refresh, size: 16), label: const Text('Refresh', style: TextStyle(fontSize: 12))),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: () => _openBusDialog(),
                  style: ElevatedButton.styleFrom(backgroundColor: GmuColors.maroon, foregroundColor: Colors.white),
                  icon: const Icon(Icons.add, size: 17, color: GmuColors.goldMuted),
                  label: const Text('Add Vehicle', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                ),
              ],
            ),
          ],
          ),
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
                    headingRowColor: WidgetStateProperty.all(GmuColors.slate50),
                    columns: const [
                      DataColumn(label: Text('BUS LABEL', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                      DataColumn(label: Text('REGISTRATION #', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                      DataColumn(label: Text('MODEL & FUEL', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                      DataColumn(label: Text('ROUTE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                      DataColumn(label: Text('TANK', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                      DataColumn(label: Text('ODOMETER', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                      DataColumn(label: Text('ASSIGNED DRIVER', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                      DataColumn(label: Text('STATUS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                      DataColumn(label: Text('ACTIONS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                    ],
                    rows: _buses.map((b) {
                      final active = b['status'] == 'ACTIVE';
                      final route = (b['starting_point'] != null || b['ending_point'] != null)
                          ? '${b['starting_point'] ?? 'Start'} → ${b['ending_point'] ?? 'End'}'
                          : 'Not set';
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
                          DataCell(Text(route, style: const TextStyle(fontSize: 12))),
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
                            IconButton(
                              tooltip: 'Edit Bus',
                              onPressed: () => _openBusDialog(b),
                              icon: const Icon(Icons.edit_outlined, size: 17, color: GmuColors.slate600),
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
