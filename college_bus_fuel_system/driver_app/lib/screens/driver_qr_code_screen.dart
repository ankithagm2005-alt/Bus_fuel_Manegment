import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../services/api_client.dart';
import '../services/auth_provider.dart';
import '../theme/gmu_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/page_header.dart';

class DriverQrCodeScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final VoidCallback? onGoRaiseTicket;

  const DriverQrCodeScreen({
    super.key,
    this.onBack,
    this.onGoRaiseTicket,
  });

  @override
  State<DriverQrCodeScreen> createState() => _DriverQrCodeScreenState();
}

class _DriverQrCodeScreenState extends State<DriverQrCodeScreen> {
  List<Map<String, dynamic>> _tickets = [];
  bool _loading = true;
  String _error = '';
  int _selectedIndex = 0;
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    _loadTickets();
  }

  Future<void> _loadTickets() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final res = await ApiClient.get('/tickets');
      if (mounted) {
        setState(() {
          _tickets = (res['tickets'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _selectedIndex = 0;
          _copied = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Failed to fetch QR authorization status.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;

    if (_loading) {
      return const SizedBox(
        height: 280,
        child: Center(child: CircularProgressIndicator(color: GmuColors.maroon)),
      );
    }

    final activeQrTickets = _tickets.where((t) {
      final status = (t['status']?.toString() ?? '').toUpperCase();
      final qrToken = (t['qr_token']?.toString() ?? '').trim();
      final dispenseStatus = (t['dispense_status']?.toString() ?? 'NOT_DISPENSED').toUpperCase();
      return status == 'APPROVED' && qrToken.isNotEmpty && dispenseStatus != 'DISPENSED';
    }).toList();

    final pendingTickets = _tickets.where((t) => (t['status']?.toString() ?? '').toUpperCase() == 'PENDING').toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'My QR Code',
          subtitle: 'Authorized fuel dispensing voucher linked to your approved fuel ticket',
          onBack: widget.onBack,
          leadingIcon: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: GmuColors.maroon, borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.qr_code_2, color: GmuColors.goldMuted, size: 22),
          ),
          actions: [
            OutlinedButton.icon(
              onPressed: _loadTickets,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Refresh', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
            ),
          ],
        ),
        const SizedBox(height: 18),

        if (_error.isNotEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: GmuColors.rose50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: GmuColors.rose200),
            ),
            child: Text(_error, style: const TextStyle(fontSize: 12.5, color: GmuColors.rose700, fontWeight: FontWeight.w600)),
          ),

        if (activeQrTickets.isEmpty)
          _buildUnavailableState(pendingTickets)
        else ...[
          if (activeQrTickets.length > 1) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: GmuColors.slate200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'SELECT APPROVED TICKET',
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: GmuColors.slate500, letterSpacing: 0.6),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: List.generate(activeQrTickets.length, (i) {
                      final t = activeQrTickets[i];
                      final isSelected = i == _selectedIndex;
                      return ChoiceChip(
                        selected: isSelected,
                        onSelected: (_) => setState(() {
                          _selectedIndex = i;
                          _copied = false;
                        }),
                        selectedColor: GmuColors.maroon,
                        label: Text(
                          '${t['ticket_number']} • ${t['requested_litres']} L',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isSelected ? GmuColors.gold : GmuColors.slate700,
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),
          ],
          _buildQrVoucherCard(
            activeQrTickets[_selectedIndex.clamp(0, activeQrTickets.length - 1)],
            user?.fullName ?? user?.username ?? 'Driver',
          ),
        ],
      ],
    );
  }

  Widget _buildUnavailableState(List<Map<String, dynamic>> pendingTickets) {
    final hasPending = pendingTickets.isNotEmpty;
    final latestPending = hasPending ? pendingTickets.first : null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: hasPending ? GmuColors.amber200 : GmuColors.slate200),
      ),
      child: Column(
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: hasPending ? GmuColors.amber50 : GmuColors.slate100,
              shape: BoxShape.circle,
            ),
            child: Icon(
              hasPending ? Icons.hourglass_top_rounded : Icons.qr_code_2_outlined,
              size: 34,
              color: hasPending ? GmuColors.amber800 : GmuColors.slate400,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            hasPending ? 'QR Code Awaiting Admin Approval' : 'No Active QR Code Available',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              fontFamily: 'serif',
              color: GmuColors.slate900,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            hasPending
                ? 'Ticket ${latestPending!['ticket_number']} (${latestPending['requested_litres']} L) is currently PENDING. Once the Administrator accepts your fuel ticket, your scannable QR Code will appear here automatically.'
                : 'Your QR Code will become available here only after you raise a fuel ticket and it is accepted by the Administrator.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: GmuColors.slate500, height: 1.45),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: [
              if (widget.onGoRaiseTicket != null)
                ElevatedButton.icon(
                  onPressed: widget.onGoRaiseTicket,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: GmuColors.maroon,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  ),
                  icon: const Icon(Icons.confirmation_number_outlined, size: 16, color: GmuColors.gold),
                  label: const Text('Raise Fuel Ticket', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              OutlinedButton.icon(
                onPressed: _loadTickets,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Check Approval Status', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQrVoucherCard(Map<String, dynamic> ticket, String fallbackDriverName) {
    final qrToken = ticket['qr_token']?.toString() ?? '';
    final driverName = ticket['driver_name']?.toString() ?? fallbackDriverName;
    final ticketNumber = ticket['ticket_number']?.toString() ?? '';
    final busNumber = ticket['bus_number']?.toString() ?? '';
    final busReg = ticket['bus_registration']?.toString() ?? '';
    final volume = ticket['approved_litres'] ?? ticket['requested_litres'];
    final fuelType = ticket['fuel_type']?.toString() ?? 'DIESEL';
    final expiresIst = IstFormatter.formatDateTimeIST(ticket['qr_expires_at']);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: GmuColors.slate200),
            boxShadow: const [BoxShadow(color: Color(0x0F000000), blurRadius: 14, offset: Offset(0, 4))],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(colors: [GmuColors.maroon, GmuColors.maroonDeep]),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.qr_code_2, color: GmuColors.gold, size: 26),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Authorized Petrol Bunk QR Code',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16.5, fontFamily: 'serif'),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Linked Ticket: $ticketNumber • Driver: $driverName',
                            style: const TextStyle(color: Color(0xFFFDE68A), fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: GmuColors.emerald50,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: GmuColors.emerald200),
                      ),
                      child: const Text(
                        'APPROVED',
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: GmuColors.emerald800),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: GmuColors.slate50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: GmuColors.slate200),
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final wide = constraints.maxWidth >= 420;
                          final w = wide ? (constraints.maxWidth - 12) / 2 : constraints.maxWidth;
                          return Wrap(
                            spacing: 12,
                            runSpacing: 10,
                            children: [
                              _metaCell(w, 'DRIVER', driverName),
                              _metaCell(w, 'TICKET NUMBER', ticketNumber, mono: true),
                              _metaCell(w, 'VEHICLE', busReg.isNotEmpty ? '$busNumber ($busReg)' : busNumber, mono: true),
                              _metaCell(w, 'APPROVED QUANTITY', '$volume L $fuelType', highlight: GmuColors.maroon),
                              _metaCell(constraints.maxWidth, 'VALID UNTIL', expiresIst),
                            ],
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 22),
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: GmuColors.slate200, width: 2),
                      ),
                      child: Column(
                        children: [
                          QrImageView(
                            data: qrToken,
                            version: QrVersions.auto,
                            size: 230,
                          ),
                          const SizedBox(height: 10),
                          const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.verified_user, size: 15, color: GmuColors.emerald600),
                              SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Present this QR Code at the Fuel Station for scanning',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: GmuColors.slate600),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: GmuColors.slate50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: GmuColors.slate200),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: SelectableText(
                              qrToken,
                              style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: GmuColors.slate700),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: qrToken));
                              setState(() => _copied = true);
                            },
                            icon: Icon(_copied ? Icons.check : Icons.copy, size: 14, color: _copied ? GmuColors.emerald600 : GmuColors.slate600),
                            label: Text(
                              _copied ? 'Copied!' : 'Copy Token',
                              style: TextStyle(fontSize: 11.5, color: _copied ? GmuColors.emerald600 : GmuColors.slate700),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _metaCell(double width, String label, String value, {bool mono = false, Color? highlight}) {
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: GmuColors.slate400, letterSpacing: 0.4),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              fontFamily: mono ? 'monospace' : null,
              color: highlight ?? GmuColors.slate800,
            ),
          ),
        ],
      ),
    );
  }
}
