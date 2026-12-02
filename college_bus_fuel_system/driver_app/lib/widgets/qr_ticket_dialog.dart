import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../theme/gmu_theme.dart';
import '../utils/date_utils.dart';

/// Shared modal showing the driver's approved Petrol Bunk QR code and token.
class QrTicketDialog {
  static void show(BuildContext context, Map<String, dynamic> ticket) {
    bool copied = false;
    showDialog<void>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setLocal) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [GmuColors.maroon, GmuColors.maroonDeep],
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.qr_code_2, color: GmuColors.gold, size: 24),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Petrol Bunk QR Code',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                fontFamily: 'serif',
                              ),
                            ),
                            Text(
                              'Authorized Fuel Dispensing Voucher',
                              style: TextStyle(color: Color(0xFFFDE68A), fontSize: 11.5),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close, color: Colors.white),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: GmuColors.slate50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: GmuColors.slate200),
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: _meta(
                                    'TICKET NUMBER',
                                    ticket['ticket_number']?.toString() ?? '',
                                    mono: true,
                                  ),
                                ),
                                Expanded(
                                  child: _meta(
                                    'VEHICLE',
                                    ticket['bus_number']?.toString() ?? '',
                                    mono: true,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: _meta(
                                    'APPROVED VOLUME',
                                    '${ticket['approved_litres'] ?? ticket['requested_litres']} L Diesel',
                                    highlight: GmuColors.maroon,
                                  ),
                                ),
                                Expanded(
                                  child: _meta(
                                    'VALID UNTIL',
                                    IstFormatter.formatDateTimeIST(ticket['qr_expires_at']),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: GmuColors.slate200, width: 2),
                        ),
                        child: Column(
                          children: [
                            QrImageView(
                              data: ticket['qr_token']?.toString() ?? '',
                              version: QrVersions.auto,
                              size: 200,
                            ),
                            const SizedBox(height: 8),
                            const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.verified_user, size: 15, color: GmuColors.emerald600),
                                SizedBox(width: 6),
                                Text(
                                  'Present to Bunk Member for Scanning',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: GmuColors.slate600,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: GmuColors.slate50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: GmuColors.slate200),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: SelectableText(
                                ticket['qr_token']?.toString() ?? '',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11.5,
                                  color: GmuColors.slate700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: () {
                                Clipboard.setData(
                                  ClipboardData(text: ticket['qr_token']?.toString() ?? ''),
                                );
                                setLocal(() => copied = true);
                              },
                              icon: Icon(
                                copied ? Icons.check : Icons.copy,
                                size: 14,
                                color: copied ? GmuColors.emerald600 : GmuColors.slate600,
                              ),
                              label: Text(
                                copied ? 'Copied!' : 'Copy',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: copied ? GmuColors.emerald600 : GmuColors.slate700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  color: GmuColors.slate50,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Close'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget _meta(String label, String val, {bool mono = false, Color? highlight}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
            color: GmuColors.slate400,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          val,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            fontFamily: mono ? 'monospace' : null,
            color: highlight ?? GmuColors.slate900,
          ),
        ),
      ],
    );
  }
}
