import 'dart:async';
import 'package:flutter/material.dart';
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
  bool _isRefreshing = false;
  bool _hadActiveQr = false;
  String _error = '';
  Timer? _pollTimer;
  Timer? _expiryTimer;

  @override
  void initState() {
    super.initState();
    _loadTickets();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _loadTickets(silent: true);
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _expiryTimer?.cancel();
    super.dispose();
  }

  DateTime? _parseExpiryUtc(Map<String, dynamic> t) {
    final rawExp = t['qr_expires_at']?.toString();
    if (rawExp != null && rawExp.isNotEmpty) {
      final parsed = DateTime.tryParse(rawExp);
      if (parsed != null) return parsed.toUtc();
    }
    final rawBase = (t['reviewed_at'] ?? t['created_at'])?.toString();
    if (rawBase != null && rawBase.isNotEmpty) {
      final parsedBase = DateTime.tryParse(rawBase);
      if (parsedBase != null) return parsedBase.toUtc().add(const Duration(hours: 48));
    }
    return null;
  }

  bool _isExpiredQr(Map<String, dynamic> t, DateTime nowUtc) {
    if (t['is_expired'] == true) return true;
    final status = (t['status']?.toString() ?? '').toUpperCase();
    final dispenseStatus = (t['dispense_status']?.toString() ?? 'NOT_DISPENSED').toUpperCase();
    if (status != 'APPROVED' || dispenseStatus == 'DISPENSED') return false;
    final exp = _parseExpiryUtc(t);
    if (exp == null) return false;
    return !nowUtc.isBefore(exp);
  }

  bool _isActiveQr(Map<String, dynamic> t, DateTime nowUtc) {
    if (t['is_expired'] == true || t['is_scanned'] == true) return false;
    final status = (t['status']?.toString() ?? '').toUpperCase();
    final qrToken = (t['qr_token']?.toString() ?? '').trim();
    final dispenseStatus = (t['dispense_status']?.toString() ?? 'NOT_DISPENSED').toUpperCase();
    if (status != 'APPROVED' || qrToken.isEmpty || dispenseStatus == 'DISPENSED') return false;
    final exp = _parseExpiryUtc(t);
    if (exp != null && !nowUtc.isBefore(exp)) return false;
    return true;
  }

  void _scheduleExpiryTimer(List<Map<String, dynamic>> tickets) {
    _expiryTimer?.cancel();
    final nowUtc = DateTime.now().toUtc();
    Duration? soonest;
    for (final t in tickets) {
      if (!_isActiveQr(t, nowUtc)) continue;
      final exp = _parseExpiryUtc(t);
      if (exp == null) continue;
      final diff = exp.difference(nowUtc);
      if (diff.isNegative) continue;
      if (soonest == null || diff < soonest) {
        soonest = diff;
      }
    }
    if (soonest != null) {
      // Trigger right after the expiry timestamp so UI clears and re-syncs automatically
      _expiryTimer = Timer(soonest + const Duration(milliseconds: 300), () {
        if (!mounted) return;
        setState(() {});
        _loadTickets(silent: true);
      });
    }
  }

  Future<void> _loadTickets({bool silent = false}) async {
    if (_isRefreshing) return;
    _isRefreshing = true;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = '';
      });
    }
    try {
      final res = await ApiClient.get('/tickets');
      if (mounted) {
        final loaded = (res['tickets'] as List?)?.cast<Map<String, dynamic>>() ?? [];
        final nowUtc = DateTime.now().toUtc();
        final hasActiveNow = loaded.any((t) => _isActiveQr(t, nowUtc));
        setState(() {
          _tickets = loaded;
          if (hasActiveNow) _hadActiveQr = true;
        });
        _scheduleExpiryTimer(loaded);
      }
    } on ApiException catch (e) {
      if (mounted && !silent) setState(() => _error = e.message);
    } catch (_) {
      if (mounted && !silent) setState(() => _error = 'Failed to fetch QR authorization status.');
    } finally {
      _isRefreshing = false;
      if (mounted && !silent) setState(() => _loading = false);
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

    final nowUtc = DateTime.now().toUtc();
    final activeQrTickets = _tickets.where((t) => _isActiveQr(t, nowUtc)).toList();

    final pendingTickets = _tickets.where((t) => (t['status']?.toString() ?? '').toUpperCase() == 'PENDING').toList();
    final scannedPendingDispenseTickets = _tickets.where((t) =>
        (t['status']?.toString() ?? '').toUpperCase() == 'APPROVED' &&
        t['is_scanned'] == true &&
        (t['dispense_status']?.toString() ?? 'NOT_DISPENSED').toUpperCase() != 'DISPENSED').toList();
    final dispensedTickets = _tickets.where((t) => (t['dispense_status']?.toString() ?? '').toUpperCase() == 'DISPENSED').toList();
    final expiredTickets = _tickets.where((t) => _isExpiredQr(t, nowUtc)).toList();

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
          _buildUnavailableState(pendingTickets, scannedPendingDispenseTickets, dispensedTickets, expiredTickets)
        else
          _buildQrVoucherCard(
            activeQrTickets.first,
            user?.fullName ?? user?.username ?? 'Driver',
          ),
      ],
    );
  }

  Widget _buildUnavailableState(
    List<Map<String, dynamic>> pendingTickets,
    List<Map<String, dynamic>> scannedPendingDispenseTickets,
    List<Map<String, dynamic>> dispensedTickets,
    List<Map<String, dynamic>> expiredTickets,
  ) {
    final hasPending = pendingTickets.isNotEmpty;
    final latestPending = hasPending ? pendingTickets.first : null;
    final hasScanned = !hasPending && scannedPendingDispenseTickets.isNotEmpty;
    final latestScanned = hasScanned ? scannedPendingDispenseTickets.first : null;
    final justCompleted = !hasPending && !hasScanned && _hadActiveQr && dispensedTickets.isNotEmpty;
    final latestDispensed = justCompleted ? dispensedTickets.first : null;
    final justExpired = !hasPending && !hasScanned && !justCompleted && _hadActiveQr && expiredTickets.isNotEmpty;
    final latestExpired = justExpired ? expiredTickets.first : null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: (hasPending || hasScanned)
              ? GmuColors.amber200
              : (justCompleted
                  ? GmuColors.emerald200
                  : (justExpired ? GmuColors.rose200 : GmuColors.slate200)),
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: (hasPending || hasScanned)
                  ? GmuColors.amber50
                  : (justCompleted
                      ? GmuColors.emerald50
                      : (justExpired ? GmuColors.rose50 : GmuColors.slate100)),
              shape: BoxShape.circle,
            ),
            child: Icon(
              hasPending
                  ? Icons.hourglass_top_rounded
                  : (hasScanned
                      ? Icons.local_gas_station
                      : (justCompleted
                          ? Icons.check_circle_outline
                          : (justExpired ? Icons.timer_off_outlined : Icons.qr_code_2_outlined))),
              size: 34,
              color: (hasPending || hasScanned)
                  ? GmuColors.amber800
                  : (justCompleted
                      ? GmuColors.emerald600
                      : (justExpired ? GmuColors.rose600 : GmuColors.slate400)),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            hasPending
                ? 'QR Code Awaiting Admin Approval'
                : (hasScanned
                    ? 'QR Code Scanned at Petrol Bunk'
                    : (justCompleted
                        ? 'QR Code Processed & Removed'
                        : (justExpired ? 'QR Code Expired & Removed' : 'No Active QR Code Available'))),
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
                : (hasScanned
                    ? 'Ticket ${latestScanned!['ticket_number']} was scanned at the petrol bunk and is awaiting fuel dispense confirmation. The QR code has been removed so it cannot be reused.'
                    : (justCompleted
                        ? 'Ticket ${latestDispensed!['ticket_number']} was scanned and completed at the petrol bunk. The old QR code has been automatically removed and can no longer be used.'
                        : (justExpired
                            ? 'Ticket ${latestExpired!['ticket_number']} expired on ${IstFormatter.formatDateTimeIST(latestExpired['qr_expires_at'])} and has been automatically removed. Please raise a new fuel ticket.'
                            : 'Your QR Code will become available here only after you raise a fuel ticket and it is accepted by the Administrator.'))),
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
    final expUtc = _parseExpiryUtc(ticket);
    final expiresIst = IstFormatter.formatDateTimeIST(expUtc?.toIso8601String() ?? ticket['qr_expires_at']);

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
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: GmuColors.amber50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: GmuColors.amber200),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.schedule, size: 15, color: GmuColors.amber800),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'Expires: $expiresIst',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: GmuColors.amber950,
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
