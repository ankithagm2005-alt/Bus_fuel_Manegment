import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../services/api_client.dart';
import '../theme/gmu_theme.dart';
import '../widgets/page_header.dart';
import '../widgets/qr_ticket_dialog.dart';

class SubmitFuelBillScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final int? preselectedTicketId;
  final VoidCallback onSuccessNavigateToBills;
  final VoidCallback onGoRaiseTicket;

  const SubmitFuelBillScreen({
    super.key,
    this.onBack,
    this.preselectedTicketId,
    required this.onSuccessNavigateToBills,
    required this.onGoRaiseTicket,
  });

  @override
  State<SubmitFuelBillScreen> createState() => _SubmitFuelBillScreenState();
}

class _SubmitFuelBillScreenState extends State<SubmitFuelBillScreen> {
  List<Map<String, dynamic>> _approvedTickets = [];
  Map<String, dynamic>? _ticketStatus;
  Map<String, dynamic>? _selectedTicket;
  String _selectedTicketId = '';
  String _selectedBusId = '';
  String _fuelType = 'DIESEL';
  String _receiptFilename = '';

  final _litresCtrl = TextEditingController();
  final _rateCtrl = TextEditingController();
  final _costCtrl = TextEditingController();
  final _odoCtrl = TextEditingController();
  final _stationCtrl = TextEditingController(text: 'IOC DEALERS, DSS FUEL SOUK');

  bool _loading = true;
  bool _uploading = false;
  bool _submitting = false;
  String _errorMsg = '';
  String _successMsg = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final statusRes = await ApiClient.get('/tickets/driver-status');
      final approved = (statusRes['approved_tickets'] as List?)?.cast<Map<String, dynamic>>() ?? [];
      if (mounted) {
        setState(() {
          _ticketStatus = statusRes;
          _approvedTickets = approved;
          if (approved.isNotEmpty) {
            var chosen = approved.first;
            if (widget.preselectedTicketId != null) {
              final m = approved.where((t) => t['id'].toString() == widget.preselectedTicketId.toString());
              if (m.isNotEmpty) chosen = m.first;
            }
            _applyTicket(chosen);
          }
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _applyTicket(Map<String, dynamic> t) {
    _selectedTicket = t;
    _selectedTicketId = t['id'].toString();
    _selectedBusId = t['bus_id'].toString();
    _fuelType = t['fuel_type']?.toString() ?? 'DIESEL';
    _odoCtrl.text = (t['odometer_reading'] ?? '').toString();
    final qty = t['dispensed_litres'] ?? t['requested_litres'] ?? '';
    _litresCtrl.text = qty.toString();
    _recalcCost();
  }

  void _recalcCost() {
    final l = double.tryParse(_litresCtrl.text.trim());
    final r = double.tryParse(_rateCtrl.text.trim());
    if (l != null && r != null) {
      _costCtrl.text = (l * r).toStringAsFixed(2);
    }
  }

  Future<void> _pickAndUploadReceipt() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;

    setState(() {
      _uploading = true;
      _errorMsg = '';
    });
    try {
      final bytes = await picked.readAsBytes();
      final res = await ApiClient.uploadMultipart(
        '/fuel/scan-receipt',
        fieldName: 'bill_image',
        bytes: bytes,
        filename: picked.name,
      );
      if (mounted) {
        setState(() => _receiptFilename = res['bill_image_filename']?.toString() ?? '');
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorMsg = e.message);
    } catch (_) {
      if (mounted) setState(() => _errorMsg = 'Failed to upload receipt image.');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _submitBill() async {
    setState(() {
      _errorMsg = '';
      _successMsg = '';
    });

    if (_selectedTicketId.isEmpty) {
      setState(() => _errorMsg = 'An approved fuel ticket is required before submitting a bill.');
      return;
    }
    if (_receiptFilename.isEmpty) {
      setState(() => _errorMsg = 'Please upload a clear photo of the fuel receipt.');
      return;
    }
    final litres = double.tryParse(_litresCtrl.text.trim());
    final rate = double.tryParse(_rateCtrl.text.trim());
    final odo = double.tryParse(_odoCtrl.text.trim());
    if (litres == null || litres <= 0) {
      setState(() => _errorMsg = 'Please enter valid fuel litres.');
      return;
    }
    if (rate == null || rate <= 0) {
      setState(() => _errorMsg = 'Please enter a valid rate per litre.');
      return;
    }
    if (odo == null || odo <= 0) {
      setState(() => _errorMsg = 'Please enter the current odometer reading.');
      return;
    }

    setState(() => _submitting = true);
    try {
      final res = await ApiClient.post('/fuel/submit', {
        'ticket_id': int.parse(_selectedTicketId),
        'bus_id': int.parse(_selectedBusId),
        'fuel_litres': litres,
        'rate_per_litre': rate,
        'total_cost': double.tryParse(_costCtrl.text.trim()) ?? (litres * rate),
        'odometer_reading': odo,
        'fuel_station_name': _stationCtrl.text.trim().isEmpty ? 'IOC DEALERS, DSS FUEL SOUK' : _stationCtrl.text.trim(),
        'fuel_type': _fuelType,
        'bill_image_filename': _receiptFilename,
        'bill_date': DateTime.now().toUtc().toIso8601String(),
      });
      setState(() => _successMsg = res['message']?.toString() ?? 'Fuel bill submitted successfully!');
      await Future.delayed(const Duration(milliseconds: 1200));
      if (mounted) widget.onSuccessNavigateToBills();
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorMsg = e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  void dispose() {
    _litresCtrl.dispose();
    _rateCtrl.dispose();
    _costCtrl.dispose();
    _odoCtrl.dispose();
    _stationCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const SizedBox(height: 260, child: Center(child: CircularProgressIndicator(color: GmuColors.maroon)));
    }

    return Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: double.infinity,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeader(
            title: 'Submit Fuel Bill',
            subtitle: 'Record refuelling voucher, attach printed pump slip photo, and log odometer',
            onBack: widget.onBack,
          ),
          const SizedBox(height: 18),

          if (_approvedTickets.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: GmuColors.amber200)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.warning_amber_rounded, color: GmuColors.amber600, size: 22),
                      const SizedBox(width: 10),
                      Text(
                        _ticketStatus?['has_pending'] == true
                            ? 'Ticket Awaiting Administrator Approval'
                            : 'Approved Fuel Ticket Required',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: GmuColors.slate900),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _ticketStatus?['has_pending'] == true
                        ? 'Your fuel ticket request is currently pending Administrator approval. Once approved and dispensed at the bunk, you can submit the bill here.'
                        : 'You must raise a fuel ticket, get Administrator approval, and dispense fuel at the petrol bunk before submitting a fuel bill.',
                    style: const TextStyle(fontSize: 12.5, color: GmuColors.slate600),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: widget.onGoRaiseTicket,
                    style: ElevatedButton.styleFrom(backgroundColor: GmuColors.maroon, foregroundColor: GmuColors.gold),
                    icon: const Icon(Icons.confirmation_number_outlined, size: 17),
                    label: const Text('Go to Raise Fuel Ticket', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: GmuColors.slate200)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_errorMsg.isNotEmpty) _banner(_errorMsg, GmuColors.rose50, GmuColors.rose200, GmuColors.rose700),
                  if (_successMsg.isNotEmpty) _banner(_successMsg, GmuColors.emerald50, GmuColors.emerald200, GmuColors.emerald800),

                  DropdownButtonFormField<String>(
                    initialValue: _selectedTicketId,
                    decoration: const InputDecoration(labelText: 'Approved Fuel Ticket'),
                    items: _approvedTickets.map((t) {
                      final disp = t['dispense_status'] == 'DISPENSED' ? 'Dispensed ${t['dispensed_litres']}L' : 'Awaiting Bunk Scan';
                      return DropdownMenuItem(
                        value: t['id'].toString(),
                        child: Text('${t['ticket_number']} • ${t['bus_number']} (${t['requested_litres']} L) [$disp]'),
                      );
                    }).toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      final chosen = _approvedTickets.firstWhere((t) => t['id'].toString() == v);
                      setState(() => _applyTicket(chosen));
                    },
                  ),
                  if (_selectedTicket != null &&
                      _selectedTicket!['qr_token'] != null &&
                      _selectedTicket!['qr_token'].toString().trim().isNotEmpty &&
                      _selectedTicket!['dispense_status'] != 'DISPENSED') ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: GmuColors.amber50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: GmuColors.amber200),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.qr_code_2, color: GmuColors.maroon, size: 22),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Awaiting Petrol Bunk QR Scan',
                                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: GmuColors.amber950),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Show this QR code to the Petrol Bunk Operator to confirm fuel dispensing before submitting your bill.',
                                  style: TextStyle(fontSize: 11.5, color: GmuColors.amber800),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          ElevatedButton.icon(
                            onPressed: () => QrTicketDialog.show(context, _selectedTicket!),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: GmuColors.maroon,
                              foregroundColor: GmuColors.gold,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            ),
                            icon: const Icon(Icons.qr_code_2, size: 16),
                            label: const Text('View QR Code', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),

                  // Upload Receipt Photo Box
                  InkWell(
                    onTap: _uploading ? null : _pickAndUploadReceipt,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: _receiptFilename.isNotEmpty ? GmuColors.emerald50 : GmuColors.slate50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _receiptFilename.isNotEmpty ? GmuColors.emerald200 : GmuColors.slate300),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _receiptFilename.isNotEmpty ? Icons.check_circle : Icons.camera_alt_outlined,
                            color: _receiptFilename.isNotEmpty ? GmuColors.emerald600 : GmuColors.maroon,
                            size: 26,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _uploading
                                      ? 'Uploading receipt photo...'
                                      : _receiptFilename.isNotEmpty
                                          ? 'Receipt Uploaded: $_receiptFilename'
                                          : 'Click to Upload Printed Pump Receipt Photo',
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                ),
                                const Text('Supports PNG, JPG, JPEG, WEBP (max 16 MB)', style: TextStyle(fontSize: 11, color: GmuColors.slate500)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _litresCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => _recalcCost(),
                          decoration: const InputDecoration(labelText: 'Fuel Litres'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _rateCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => _recalcCost(),
                          decoration: const InputDecoration(labelText: 'Rate per Litre (₹)', hintText: 'e.g. 89.50'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _costCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Total Cost (₹)'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _odoCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Current Odometer (km)'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _stationCtrl,
                    decoration: const InputDecoration(labelText: 'Fuel Station Name'),
                  ),
                  const SizedBox(height: 20),

                  SizedBox(
                    height: 46,
                    child: ElevatedButton.icon(
                      onPressed: _submitting ? null : _submitBill,
                      style: ElevatedButton.styleFrom(backgroundColor: GmuColors.maroon, foregroundColor: Colors.white),
                      icon: const Icon(Icons.check_circle_outline, size: 18, color: GmuColors.gold),
                      label: Text(_submitting ? 'Submitting Fuel Bill...' : 'Submit Fuel Bill for Approval', style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      ),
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
