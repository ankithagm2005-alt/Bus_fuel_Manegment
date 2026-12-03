import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/api_client.dart';
import '../services/auth_provider.dart';
import '../theme/gmu_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/page_header.dart';

class RaiseFuelTicketScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const RaiseFuelTicketScreen({super.key, this.onBack});

  @override
  State<RaiseFuelTicketScreen> createState() => _RaiseFuelTicketScreenState();
}

class _RaiseFuelTicketScreenState extends State<RaiseFuelTicketScreen> {
  Map<String, dynamic>? _assignedBus;
  bool _loading = true;
  bool _submitting = false;

  final _litresCtrl = TextEditingController();
  final _odoCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();
  String _errorMsg = '';
  String _successMsg = '';

  @override
  void initState() {
    super.initState();
    _loadBus();
  }

  Future<void> _loadBus() async {
    setState(() => _loading = true);
    try {
      final res = await ApiClient.get('/buses/my-assigned').catchError((_) => <String, dynamic>{'bus': null});
      if (mounted) {
        setState(() {
          _assignedBus = res['bus'] as Map<String, dynamic>?;
          if (_assignedBus != null && _odoCtrl.text.isEmpty) {
            _odoCtrl.text = (_assignedBus!['current_odometer'] ?? '').toString();
          }
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitTicket() async {
    setState(() {
      _errorMsg = '';
      _successMsg = '';
    });

    if (_assignedBus == null) {
      setState(() => _errorMsg = 'No active bus is assigned to your profile. Please contact the administrator.');
      return;
    }

    final litres = double.tryParse(_litresCtrl.text.trim());
    if (litres == null || litres <= 0) {
      setState(() => _errorMsg = 'Please enter a valid fuel quantity greater than 0 litres.');
      return;
    }

    final tankCap = double.tryParse(_assignedBus!['fuel_tank_capacity']?.toString() ?? '200') ?? 200;
    if (litres > tankCap) {
      setState(() => _errorMsg = 'Requested quantity (${litres}L) exceeds tank capacity of Bus #${_assignedBus!['bus_number']} (${tankCap}L).');
      return;
    }

    final reason = _reasonCtrl.text.trim();

    final odo = double.tryParse(_odoCtrl.text.trim());
    if (odo == null || odo < 0) {
      setState(() => _errorMsg = 'Please enter a valid current odometer reading.');
      return;
    }

    setState(() => _submitting = true);
    try {
      final res = await ApiClient.post('/tickets', {
        'bus_id': _assignedBus!['id'],
        'fuel_type': _assignedBus!['fuel_type'] ?? 'DIESEL',
        'requested_litres': litres,
        'reason': reason,
        'odometer_reading': odo,
      });
      _litresCtrl.clear();
      _reasonCtrl.clear();
      setState(() => _successMsg = res['message']?.toString() ?? 'Fuel ticket raised successfully!');
    } on ApiException catch (e) {
      setState(() => _errorMsg = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  void dispose() {
    _litresCtrl.dispose();
    _odoCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    if (_loading) {
      return const SizedBox(height: 260, child: Center(child: CircularProgressIndicator(color: GmuColors.maroon)));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Raise Fuel Ticket',
          subtitle: 'Submit pre-refuelling authorization request for Administrator approval',
          onBack: widget.onBack,
          leadingIcon: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: GmuColors.maroon, borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.confirmation_number, color: GmuColors.goldMuted, size: 20),
          ),
        ),
        const SizedBox(height: 16),

        // Info Banner
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: GmuColors.blue50, borderRadius: BorderRadius.circular(12), border: Border.all(color: GmuColors.blue200)),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, color: GmuColors.blue600, size: 18),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Mandatory Authorization Protocol', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: GmuColors.blue950)),
                    SizedBox(height: 2),
                    Text(
                      'Institutional policy requires all refuelling requests to be approved by the Administrator before visiting the petrol station. Once approved, your QR code will appear in the My QR Code section in the sidebar.',
                      style: TextStyle(fontSize: 12, color: GmuColors.blue800),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Form Card
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: GmuColors.slate200)),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                color: GmuColors.slate50,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 4,
                  children: [
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.send, size: 16, color: GmuColors.maroon),
                        SizedBox(width: 8),
                        Text('New Fuel Ticket Request', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                      ],
                    ),
                    Text(IstFormatter.currentIstDateTime(), style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace', color: GmuColors.slate500)),
                  ],
                ),
              ),
              const Divider(height: 1, color: GmuColors.slate200),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_errorMsg.isNotEmpty) _banner(_errorMsg, GmuColors.rose50, GmuColors.rose200, GmuColors.rose700),
                    if (_successMsg.isNotEmpty) _banner(_successMsg, GmuColors.emerald50, GmuColors.emerald200, GmuColors.emerald800),

                    Row(
                      children: [
                        Expanded(
                          child: _readOnlyBox('DRIVER NAME (ACCOUNT)', user?.fullName ?? user?.username ?? ''),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _readOnlyBox(
                            'ASSIGNED BUS',
                            _assignedBus != null
                                ? '${_assignedBus!['bus_number']} (${_assignedBus!['registration_number']}) • Cap: ${_assignedBus!['fuel_tank_capacity']}L'
                                : 'No active bus assigned',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _litresCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'Requested Fuel Quantity (Litres)',
                              hintText: 'e.g. 45',
                              helperText: _assignedBus != null ? 'Max capacity: ${_assignedBus!['fuel_tank_capacity']} L (${_assignedBus!['fuel_type']})' : null,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: TextField(
                            controller: _odoCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Current Odometer Reading (km)', hintText: 'e.g. 42500'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _reasonCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Reason / Trip Purpose (Optional)',
                        hintText: 'Optional: e.g. Daily morning & evening campus shuttle route refill',
                      ),
                    ),
                    const SizedBox(height: 18),
                    Align(
                      alignment: Alignment.centerRight,
                      child: ElevatedButton.icon(
                        onPressed: _submitting ? null : _submitTicket,
                        style: ElevatedButton.styleFrom(backgroundColor: GmuColors.maroon, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14)),
                        icon: const Icon(Icons.send, size: 16, color: GmuColors.gold),
                        label: Text(_submitting ? 'Submitting Ticket...' : 'Submit Fuel Ticket Request', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _readOnlyBox(String label, String val) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: GmuColors.slate700)),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(color: GmuColors.slate100, borderRadius: BorderRadius.circular(10), border: Border.all(color: GmuColors.slate200)),
          child: Text(val, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: GmuColors.slate700)),
        ),
      ],
    );
  }

  Widget _banner(String msg, Color bg, Color border, Color fg) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10), border: Border.all(color: border)),
      child: Text(msg, style: TextStyle(fontSize: 12.5, color: fg, fontWeight: FontWeight.w600)),
    );
  }
}
