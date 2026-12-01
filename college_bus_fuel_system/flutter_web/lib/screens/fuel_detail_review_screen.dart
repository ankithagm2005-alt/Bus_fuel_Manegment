import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/api_client.dart';
import '../services/auth_provider.dart';
import '../theme/gmu_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/secure_bill_modal.dart';
import '../widgets/status_badge.dart';

class FuelDetailReviewScreen extends StatefulWidget {
  final int recordId;
  final VoidCallback onBack;

  const FuelDetailReviewScreen({
    super.key,
    required this.recordId,
    required this.onBack,
  });

  @override
  State<FuelDetailReviewScreen> createState() => _FuelDetailReviewScreenState();
}

class _FuelDetailReviewScreenState extends State<FuelDetailReviewScreen> {
  Map<String, dynamic>? _record;
  bool _loading = true;
  bool _actionLoading = false;
  String _errorMsg = '';
  String _successMsg = '';

  @override
  void initState() {
    super.initState();
    _fetchDetail();
  }

  Future<void> _fetchDetail() async {
    setState(() => _loading = true);
    try {
      final res = await ApiClient.get('/fuel/records/${widget.recordId}');
      if (mounted) setState(() => _record = res['fuel_record'] as Map<String, dynamic>?);
    } catch (_) {
      if (mounted) setState(() => _errorMsg = 'Failed to load fuel submission detail.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _performAction(String mode) async {
    final ctrl = TextEditingController();
    final isApprove = mode == 'APPROVE';
    final isCorr = mode == 'CORRECTION';

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(
          isApprove ? 'Confirm Fuel Approval' : isCorr ? 'Request Driver Correction' : 'Reject Submission',
          style: const TextStyle(fontFamily: 'serif', fontWeight: FontWeight.bold),
        ),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isApprove
                    ? 'Approving #${_record?['reference_code']} will finalize ${IstFormatter.formatInr(num.tryParse(_record?['total_cost']?.toString() ?? '0'), decimals: 2)} expenditure and update Bus #${_record?['bus_number']} odometer.'
                    : isCorr
                        ? 'Provide instructions explaining what the driver needs to correct.'
                        : 'Rejection marks this claim invalid. Please explain the justification.',
                style: const TextStyle(fontSize: 12.5, color: GmuColors.slate600),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: isApprove
                      ? 'Optional approval remarks...'
                      : isCorr
                          ? 'Correction instructions (required)...'
                          : 'Rejection reason (required)...',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: isApprove ? GmuColors.emerald600 : isCorr ? GmuColors.amber600 : GmuColors.rose600,
              foregroundColor: Colors.white,
            ),
            child: Text(isApprove ? 'Confirm Approval' : isCorr ? 'Send to Driver' : 'Confirm Rejection'),
          ),
        ],
      ),
    );

    if (ok != true) return;
    final text = ctrl.text.trim();
    if (!isApprove && text.isEmpty) {
      setState(() => _errorMsg = isCorr ? 'Correction notes are required.' : 'Rejection reason is required.');
      return;
    }

    setState(() {
      _actionLoading = true;
      _errorMsg = '';
      _successMsg = '';
    });

    try {
      if (isApprove) {
        await ApiClient.post('/approvals/${widget.recordId}/approve', {'remarks': text});
        _successMsg = 'Record approved and bus odometer updated!';
      } else if (isCorr) {
        await ApiClient.post('/approvals/${widget.recordId}/request-correction', {'correction_notes': text});
        _successMsg = 'Correction requested. Driver has been prompted to resubmit.';
      } else {
        await ApiClient.post('/approvals/${widget.recordId}/reject', {'rejection_reason': text});
        _successMsg = 'Record has been marked as rejected.';
      }
      await _fetchDetail();
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorMsg = e.message);
    } finally {
      if (mounted) setState(() => _actionLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (_loading) {
      return const SizedBox(height: 260, child: Center(child: CircularProgressIndicator(color: GmuColors.maroon)));
    }
    final rec = _record;
    if (rec == null) {
      return Column(
        children: [
          const Text('Record not found.', style: TextStyle(color: GmuColors.slate500)),
          TextButton(onPressed: widget.onBack, child: const Text('Back to Queue')),
        ],
      );
    }

    final isWide = MediaQuery.of(context).size.width >= 960;
    final isCng = (rec['fuel_type'] ?? rec['bus_fuel_type']) == 'CNG';
    final unit = isCng ? 'kg' : 'Litres';
    final econUnit = isCng ? 'km/kg' : 'km/L';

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
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  onPressed: widget.onBack,
                  icon: const Icon(Icons.arrow_back),
                  style: IconButton.styleFrom(backgroundColor: Colors.white, side: const BorderSide(color: GmuColors.slate200)),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(rec['reference_code']?.toString() ?? '', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, fontFamily: 'monospace')),
                        const SizedBox(width: 10),
                        StatusBadge(status: rec['status']?.toString() ?? 'PENDING'),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Submitted by ${rec['driver_name']} for ${rec['bus_number']} on ${IstFormatter.formatDateTimeIST(rec['bill_date'])}',
                      style: const TextStyle(fontSize: 12, color: GmuColors.slate500),
                    ),
                  ],
                ),
              ],
            ),
            ElevatedButton.icon(
              onPressed: () => SecureBillModal.show(context, rec),
              style: ElevatedButton.styleFrom(backgroundColor: GmuColors.blue700, foregroundColor: Colors.white),
              icon: const Icon(Icons.receipt_long, size: 17),
              label: const Text('Inspect Receipt Document', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
            ),
          ],
          ),
        ),
        const SizedBox(height: 16),

        if (_errorMsg.isNotEmpty)
          _alert(_errorMsg, GmuColors.rose50, GmuColors.rose200, GmuColors.rose700),
        if (_successMsg.isNotEmpty)
          _alert(_successMsg, GmuColors.emerald50, GmuColors.emerald200, GmuColors.emerald800),

        isWide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 2, child: _leftColumn(rec, unit, econUnit)),
                  const SizedBox(width: 20),
                  Expanded(flex: 1, child: _rightColumn(rec, auth.isAdmin)),
                ],
              )
            : Column(
                children: [
                  _leftColumn(rec, unit, econUnit),
                  const SizedBox(height: 16),
                  _rightColumn(rec, auth.isAdmin),
                ],
              ),
      ],
    );
  }

  Widget _leftColumn(Map<String, dynamic> rec, String unit, String econUnit) {
    final bunkLitres = num.tryParse(rec['bunk_dispensed_litres']?.toString() ?? '');
    final billedLitres = num.tryParse(rec['fuel_litres']?.toString() ?? '0') ?? 0;

    return Column(
      children: [
        if (bunkLitres != null) ...[
          _card(
            title: 'Petrol Bunk Dispense Verification',
            icon: Icons.verified_user_outlined,
            child: Row(
              children: [
                Expanded(child: _metricBox('Approved Limit', '${rec['ticket_requested_litres'] ?? '—'} L')),
                const SizedBox(width: 10),
                Expanded(child: _metricBox('Bunk Confirmed', '$bunkLitres L', highlight: GmuColors.emerald700)),
                const SizedBox(width: 10),
                Expanded(child: _metricBox('Driver Billed', '$billedLitres L', highlight: GmuColors.blue700)),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        _card(
          title: 'Fuel & Financial Specifications',
          icon: Icons.local_gas_station,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: _metricBox('Fuel Quantity', '$billedLitres $unit')),
                  const SizedBox(width: 10),
                  Expanded(child: _metricBox('Rate / Unit', IstFormatter.formatInr(num.tryParse(rec['rate_per_litre']?.toString() ?? '0'), decimals: 2))),
                  const SizedBox(width: 10),
                  Expanded(child: _metricBox('Total Cost', IstFormatter.formatInr(num.tryParse(rec['total_cost']?.toString() ?? '0'), decimals: 2), highlight: GmuColors.blue700)),
                  const SizedBox(width: 10),
                  Expanded(child: _metricBox('Current Odo', '${IstFormatter.formatNumber(num.tryParse(rec['odometer_reading']?.toString() ?? '0'), decimals: 0)} km')),
                ],
              ),
              const Divider(height: 24),
              Text('Fuel Station: ${rec['fuel_station_name'] ?? '—'}', style: const TextStyle(fontSize: 12.5, color: GmuColors.slate700)),
              const SizedBox(height: 4),
              Text('Bill Date: ${IstFormatter.formatDateTimeIST(rec['bill_date'])}', style: const TextStyle(fontSize: 12.5, color: GmuColors.slate700)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _card(
          title: 'Odometer Progression & Fuel Economy',
          icon: Icons.speed,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: _metricBox('Previous Odo', rec['previous_odometer'] != null ? '${rec['previous_odometer']} km' : 'None')),
                  const SizedBox(width: 10),
                  Expanded(child: _metricBox('Current Odo', '${rec['odometer_reading']} km')),
                  const SizedBox(width: 10),
                  Expanded(child: _metricBox('Distance (Δ)', rec['distance_travelled_km'] != null ? '+${rec['distance_travelled_km']} km' : '—', highlight: GmuColors.blue700)),
                ],
              ),
              const SizedBox(height: 12),
              if (rec['calculated_kmpl'] != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: GmuColors.emerald50, borderRadius: BorderRadius.circular(10), border: Border.all(color: GmuColors.emerald200)),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Calculated Fuel Economy:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: GmuColors.emerald950)),
                      Text('${rec['calculated_kmpl']} $econUnit', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, fontFamily: 'monospace', color: GmuColors.emerald800)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _rightColumn(Map<String, dynamic> rec, bool isAdmin) {
    return Column(
      children: [
        _card(
          title: 'Assigned Vehicle Details',
          icon: Icons.directions_bus,
          child: Column(
            children: [
              _kv('Bus Identifier:', rec['bus_number']?.toString() ?? '—'),
              _kv('Registration:', rec['bus_registration']?.toString() ?? '—'),
              _kv('Configured Fuel:', rec['bus_fuel_type']?.toString() ?? 'DIESEL'),
              _kv('Submitting Driver:', rec['driver_name']?.toString() ?? '—'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _card(
          title: 'Approval Action Center',
          icon: Icons.gavel,
          child: !isAdmin
              ? const Text('Only Administrator can perform review actions.', style: TextStyle(fontSize: 12, color: GmuColors.amber800))
              : rec['status'] == 'APPROVED'
                  ? Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: GmuColors.emerald50, borderRadius: BorderRadius.circular(8), border: Border.all(color: GmuColors.emerald200)),
                      child: const Row(
                        children: [
                          Icon(Icons.check_circle, color: GmuColors.emerald600, size: 18),
                          SizedBox(width: 8),
                          Expanded(child: Text('This fuel entry has already been verified and approved.', style: TextStyle(fontSize: 12, color: GmuColors.emerald800))),
                        ],
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ElevatedButton.icon(
                          onPressed: _actionLoading ? null : () => _performAction('APPROVE'),
                          style: ElevatedButton.styleFrom(backgroundColor: GmuColors.emerald600, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 12)),
                          icon: const Icon(Icons.check_circle, size: 17),
                          label: const Text('Approve & Update Odometer', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                        ),
                        const SizedBox(height: 10),
                        ElevatedButton.icon(
                          onPressed: _actionLoading ? null : () => _performAction('CORRECTION'),
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF59E0B), foregroundColor: GmuColors.slate900, padding: const EdgeInsets.symmetric(vertical: 12)),
                          icon: const Icon(Icons.error_outline, size: 17),
                          label: const Text('Request Driver Correction', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                        ),
                        const SizedBox(height: 10),
                        ElevatedButton.icon(
                          onPressed: _actionLoading ? null : () => _performAction('REJECT'),
                          style: ElevatedButton.styleFrom(backgroundColor: GmuColors.rose600, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 12)),
                          icon: const Icon(Icons.cancel, size: 17),
                          label: const Text('Reject Submission', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                        ),
                      ],
                    ),
        ),
      ],
    );
  }

  Widget _card({required String title, required IconData icon, required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: GmuColors.slate200)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: GmuColors.maroon),
              const SizedBox(width: 8),
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: GmuColors.slate900)),
            ],
          ),
          const Divider(height: 20, color: GmuColors.slate100),
          child,
        ],
      ),
    );
  }

  Widget _metricBox(String label, String value, {Color? highlight}) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: GmuColors.slate50, borderRadius: BorderRadius.circular(8), border: Border.all(color: GmuColors.slate100)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 10.5, color: GmuColors.slate500)),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, fontFamily: 'monospace', color: highlight ?? GmuColors.slate900)),
        ],
      ),
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: const TextStyle(fontSize: 12, color: GmuColors.slate500)),
          Text(v, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: GmuColors.slate900)),
        ],
      ),
    );
  }

  Widget _alert(String msg, Color bg, Color border, Color fg) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10), border: Border.all(color: border)),
      child: Text(msg, style: TextStyle(fontSize: 12.5, color: fg, fontWeight: FontWeight.w600)),
    );
  }
}
