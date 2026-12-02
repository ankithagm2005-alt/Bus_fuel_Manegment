import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../theme/gmu_theme.dart';
import '../utils/date_utils.dart';

class SecureBillModal extends StatefulWidget {
  final Map<String, dynamic> record;

  const SecureBillModal({super.key, required this.record});

  static Future<void> show(BuildContext context, Map<String, dynamic> record) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => SecureBillModal(record: record),
    );
  }

  @override
  State<SecureBillModal> createState() => _SecureBillModalState();
}

class _SecureBillModalState extends State<SecureBillModal> {
  double _zoom = 1.0;
  bool _imgError = false;

  @override
  Widget build(BuildContext context) {
    final rec = widget.record;
    final filename = rec['bill_image_filename']?.toString() ?? '';
    final refCode = rec['reference_code']?.toString() ?? 'REF-N/A';
    final billUrl = filename.isNotEmpty ? ApiClient.billImageUrl(filename) : '';
    final isWide = MediaQuery.of(context).size.width >= 900;

    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1020, maxHeight: 740),
        child: Column(
          children: [
            // Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: const BoxDecoration(
                color: GmuColors.slate50,
                borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                border: Border(bottom: BorderSide(color: GmuColors.slate200)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.verified_user_outlined, color: GmuColors.maroon, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Fuel Receipt Inspection: $refCode',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: GmuColors.slate900),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          filename.isNotEmpty ? filename : 'Digital Fuel Dispensing Voucher',
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: GmuColors.slate500),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Zoom In',
                    onPressed: () => setState(() => _zoom = (_zoom + 0.25).clamp(0.5, 2.5)),
                    icon: const Icon(Icons.zoom_in, size: 19),
                  ),
                  IconButton(
                    tooltip: 'Zoom Out',
                    onPressed: () => setState(() => _zoom = (_zoom - 0.25).clamp(0.5, 2.5)),
                    icon: const Icon(Icons.zoom_out, size: 19),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
            ),

            // Body
            Expanded(
              child: Container(
                color: GmuColors.slate100,
                padding: const EdgeInsets.all(16),
                child: isWide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 2, child: _buildDocumentViewer(billUrl, filename, refCode, rec)),
                          const SizedBox(width: 16),
                          Expanded(flex: 1, child: _buildTransactionPanel(rec, refCode)),
                        ],
                      )
                    : ListView(
                        children: [
                          SizedBox(height: 360, child: _buildDocumentViewer(billUrl, filename, refCode, rec)),
                          const SizedBox(height: 16),
                          _buildTransactionPanel(rec, refCode),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDocumentViewer(String billUrl, String filename, String refCode, Map<String, dynamic> rec) {
    return Container(
      decoration: BoxDecoration(
        color: GmuColors.slate200.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: GmuColors.slate300),
      ),
      padding: const EdgeInsets.all(12),
      child: Center(
        child: SingleChildScrollView(
          scrollDirection: Axis.vertical,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Transform.scale(
              scale: _zoom,
              child: (filename.isNotEmpty && !_imgError && !filename.toLowerCase().endsWith('.pdf'))
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(
                        billUrl,
                        fit: BoxFit.contain,
                        height: 480,
                        errorBuilder: (context, error, stackTrace) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted && !_imgError) setState(() => _imgError = true);
                          });
                          return _buildDigitalVoucher(refCode, rec);
                        },
                      ),
                    )
                  : _buildDigitalVoucher(refCode, rec),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDigitalVoucher(String refCode, Map<String, dynamic> rec) {
    return Container(
      width: 380,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: GmuColors.slate300),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 12),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'GM UNIVERSITY • TRANSPORT DEPT',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: GmuColors.maroon, letterSpacing: 1.2),
          ),
          const SizedBox(height: 4),
          const Text(
            'FUEL DISPENSING VOUCHER',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, fontFamily: 'serif'),
          ),
          const SizedBox(height: 2),
          Text(
            rec['fuel_station_name']?.toString() ?? 'IOC DEALERS, DSS FUEL SOUK',
            style: const TextStyle(fontSize: 11, color: GmuColors.slate600),
            textAlign: TextAlign.center,
          ),
          const Divider(height: 24),
          _voucherRow('Ref Code:', refCode, bold: true),
          _voucherRow('Date:', IstFormatter.formatDateIST(rec['bill_date'])),
          _voucherRow('Bus Number:', rec['bus_number']?.toString() ?? 'Campus Bus', bold: true),
          _voucherRow('Fuel Type:', rec['fuel_type']?.toString() ?? 'DIESEL', valueColor: GmuColors.emerald800),
          if (rec['odometer_reading'] != null)
            _voucherRow('Odometer:', '${IstFormatter.formatNumber(num.tryParse(rec['odometer_reading'].toString()), decimals: 0)} km'),
          const Divider(height: 24),
          _voucherRow('Volume (Litres):', '${rec['fuel_litres'] ?? 0} L', bold: true),
          _voucherRow('Rate / Litre:', IstFormatter.formatInr(num.tryParse(rec['rate_per_litre']?.toString() ?? '0'), decimals: 2)),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Total Amount:', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: GmuColors.maroon)),
              Text(
                IstFormatter.formatInr(num.tryParse(rec['total_cost']?.toString() ?? '0'), decimals: 2),
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: GmuColors.maroon, fontFamily: 'monospace'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: GmuColors.emerald50,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: GmuColors.emerald200),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.check_circle, size: 14, color: GmuColors.emerald700),
                SizedBox(width: 6),
                Text('DIGITALLY STORED RECEIPT', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: GmuColors.emerald800)),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text('Status: ${rec['status'] ?? 'APPROVED'}', style: const TextStyle(fontSize: 10, color: GmuColors.slate400)),
        ],
      ),
    );
  }

  Widget _voucherRow(String label, String val, {bool bold = false, Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: GmuColors.slate500)),
          Text(
            val,
            style: TextStyle(
              fontSize: 12,
              fontFamily: 'monospace',
              fontWeight: bold ? FontWeight.bold : FontWeight.w600,
              color: valueColor ?? GmuColors.slate900,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionPanel(Map<String, dynamic> rec, String refCode) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: GmuColors.slate200),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('TRANSACTION DETAILS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600, letterSpacing: 0.6)),
            Text('Ref: $refCode', style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: GmuColors.slate400)),
            const Divider(height: 20),
            _detailRow('Fuel Station:', rec['fuel_station_name']?.toString() ?? 'IOC DEALERS, DSS FUEL SOUK'),
            _detailRow('Receipt Ref:', refCode, valueColor: GmuColors.maroon, mono: true),
            _detailRow('Receipt Date:', IstFormatter.formatDateTimeIST(rec['bill_date']), mono: true),
            _detailRow('Fuel Type:', rec['fuel_type']?.toString() ?? 'DIESEL'),
            _detailRow('Volume:', '${rec['fuel_litres'] ?? 0} L'),
            _detailRow('Rate / Unit:', IstFormatter.formatInr(num.tryParse(rec['rate_per_litre']?.toString() ?? '0'), decimals: 2)),
            _detailRow('Total Billed:', IstFormatter.formatInr(num.tryParse(rec['total_cost']?.toString() ?? '0'), decimals: 2), valueColor: GmuColors.maroon),
            _detailRow('Assigned Bus:', rec['bus_number']?.toString() ?? '—', mono: true),
            if (rec['odometer_reading'] != null)
              _detailRow('Odometer:', '${IstFormatter.formatNumber(num.tryParse(rec['odometer_reading'].toString()), decimals: 0)} km', mono: true),
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 8),
            const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.check_circle_outline, size: 15, color: GmuColors.emerald600),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Verified receipt stored in GM University encrypted institutional repository.',
                    style: TextStyle(fontSize: 11, color: GmuColors.slate500),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String val, {Color? valueColor, bool mono = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: GmuColors.slate100))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: GmuColors.slate500)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              val,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                fontFamily: mono ? 'monospace' : null,
                color: valueColor ?? GmuColors.slate900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
