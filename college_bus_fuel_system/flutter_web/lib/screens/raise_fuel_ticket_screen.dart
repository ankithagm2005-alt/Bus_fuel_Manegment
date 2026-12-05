import 'dart:async';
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
  Map<String, dynamic>? _activeTicket;
  double? _previousOdometer;
  bool _loading = true;
  bool _fetching = false;
  bool _submitting = false;
  bool _userEditedOdo = false;
  Timer? _pollTimer;
  Timer? _expiryTimer;

  final _litresCtrl = TextEditingController();
  final _odoCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();
  String _errorMsg = '';
  String _successMsg = '';

  @override
  void initState() {
    super.initState();
    _loadData();
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (_activeTicket != null) {
        _loadData(silent: true, preserveMessages: true);
      }
    });
  }

  bool _isBlockingTicket(Map<String, dynamic> t, DateTime nowUtc) {
    final status = (t['status']?.toString() ?? '').toUpperCase();
    if (status == 'PENDING') return true;
    if (status != 'APPROVED') return false;
    if (t['is_expired'] == true) return false;
    final qrToken = (t['qr_token']?.toString() ?? '').trim();
    final dispenseStatus = (t['dispense_status']?.toString() ?? 'NOT_DISPENSED').toUpperCase();
    if (qrToken.isEmpty || dispenseStatus == 'DISPENSED') return false;
    final rawExp = t['qr_expires_at']?.toString();
    if (rawExp != null && rawExp.isNotEmpty) {
      final exp = DateTime.tryParse(rawExp);
      if (exp != null && !nowUtc.isBefore(exp.toUtc())) return false;
    }
    return true;
  }

  void _scheduleExpiryTimer(Map<String, dynamic>? blocking) {
    _expiryTimer?.cancel();
    if (blocking == null) return;
    final rawExp = blocking['qr_expires_at']?.toString();
    if (rawExp == null || rawExp.isEmpty) return;
    final exp = DateTime.tryParse(rawExp)?.toUtc();
    if (exp == null) return;
    final diff = exp.difference(DateTime.now().toUtc());
    if (diff.isNegative) return;
    _expiryTimer = Timer(diff + const Duration(milliseconds: 300), () {
      if (mounted) _loadData(silent: true, preserveMessages: true);
    });
  }

  String _blockingMessage(Map<String, dynamic> ticket) {
    final tn = ticket['ticket_number']?.toString() ?? '';
    final isApproved = (ticket['status']?.toString() ?? '').toUpperCase() == 'APPROVED';
    if (isApproved) {
      return 'You already have an active QR code for Ticket $tn. Please use your existing QR code at the petrol bunk until the transaction is completed before raising a new fuel ticket.';
    }
    return 'You already have a pending fuel ticket ($tn) awaiting Administrator approval. Only one active fuel ticket is allowed until the current process is completed.';
  }

  double? _resolvePreviousOdometer(Map<String, dynamic>? bus, List<Map<String, dynamic>> tickets) {
    final prevFromApi = double.tryParse(bus?['previous_odometer']?.toString() ?? '');
    if (prevFromApi != null && prevFromApi > 0) return prevFromApi;

    final busId = bus?['id']?.toString();
    for (final t in tickets) {
      if (busId != null && t['bus_id']?.toString() != busId) continue;
      final ticketOdo = double.tryParse(t['odometer_reading']?.toString() ?? '');
      if (ticketOdo != null && ticketOdo > 0) return ticketOdo;
    }

    final busCurrent = double.tryParse(bus?['current_odometer']?.toString() ?? '');
    if (busCurrent != null && busCurrent >= 0) return busCurrent;
    return null;
  }

  String _formatOdoInput(double val) {
    return val == val.roundToDouble() ? val.round().toString() : val.toString();
  }

  Future<void> _loadData({bool preserveMessages = false, bool silent = false}) async {
    if (_fetching) return;
    _fetching = true;
    if (!silent) {
      setState(() {
        _loading = true;
        if (!preserveMessages) {
          _errorMsg = '';
        }
      });
    }
    try {
      final results = await Future.wait([
        ApiClient.get('/buses/my-assigned').catchError((_) => <String, dynamic>{'bus': null}),
        ApiClient.get('/tickets').catchError((_) => <String, dynamic>{'tickets': []}),
      ]);
      if (mounted) {
        final bus = results[0]['bus'] as Map<String, dynamic>?;
        final tickets = (results[1]['tickets'] as List?)?.cast<Map<String, dynamic>>() ?? [];
        final nowUtc = DateTime.now().toUtc();
        Map<String, dynamic>? blocking;
        for (final t in tickets) {
          if (_isBlockingTicket(t, nowUtc)) {
            blocking = t;
            break;
          }
        }
        final prevOdo = _resolvePreviousOdometer(bus, tickets);

        setState(() {
          _assignedBus = bus;
          _activeTicket = blocking;
          _previousOdometer = prevOdo;
          if (blocking != null && _successMsg.isEmpty) {
            _errorMsg = _blockingMessage(blocking);
          } else if (blocking == null && silent) {
            _errorMsg = '';
          }
          if (prevOdo != null && (!_userEditedOdo || _odoCtrl.text.trim().isEmpty)) {
            _odoCtrl.text = _formatOdoInput(prevOdo);
          }
        });
        _scheduleExpiryTimer(blocking);
      }
    } finally {
      _fetching = false;
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  Future<void> _submitTicket() async {
    setState(() {
      _errorMsg = '';
      _successMsg = '';
    });

    if (_activeTicket != null) {
      setState(() => _errorMsg = _blockingMessage(_activeTicket!));
      return;
    }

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
      _userEditedOdo = false;
      setState(() => _successMsg = res['message']?.toString() ?? 'Fuel ticket raised successfully!');
      await _loadData(preserveMessages: true);
    } on ApiException catch (e) {
      setState(() => _errorMsg = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _expiryTimer?.cancel();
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
          actions: [
            OutlinedButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Refresh', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
            ),
          ],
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
                            onChanged: (_) => _userEditedOdo = true,
                            decoration: InputDecoration(
                              labelText: 'Current Odometer Reading (km)',
                              hintText: 'e.g. 42500',
                              helperText: _previousOdometer != null
                                  ? 'Previous reading: ${IstFormatter.formatNumber(_previousOdometer, decimals: 0)} km'
                                  : null,
                            ),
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
                        onPressed: (_submitting || _activeTicket != null) ? null : _submitTicket,
                        style: ElevatedButton.styleFrom(backgroundColor: GmuColors.maroon, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14)),
                        icon: const Icon(Icons.send, size: 16, color: GmuColors.gold),
                        label: Text(
                          _submitting ? 'Submitting Ticket...' : 'Submit Fuel Ticket Request',
                          style: const TextStyle(fontWeight: FontWeight.bold),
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
