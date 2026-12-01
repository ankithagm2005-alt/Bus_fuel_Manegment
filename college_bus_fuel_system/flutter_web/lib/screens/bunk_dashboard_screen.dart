import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:web/web.dart' as web;
import '../services/api_client.dart';
import '../services/auth_provider.dart';
import '../services/qr_scanner_bridge.dart';
import '../theme/gmu_theme.dart';
import '../widgets/full_width_table.dart';

class BunkDashboardScreen extends StatefulWidget {
  const BunkDashboardScreen({super.key});

  @override
  State<BunkDashboardScreen> createState() => _BunkDashboardScreenState();
}

class _BunkDashboardScreenState extends State<BunkDashboardScreen> {
  static bool _viewRegistered = false;

  final _tokenCtrl = TextEditingController();
  final _dispensedCtrl = TextEditingController();

  bool _verifying = false;
  bool _confirming = false;
  bool _cameraActive = false;
  bool _scanningFile = false;
  bool _loadingHistory = false;

  Map<String, dynamic>? _ticketData;
  Map<String, dynamic>? _confirmedReceipt;
  List<Map<String, dynamic>> _history = [];

  String _errorMsg = '';
  String _successMsg = '';

  @override
  void initState() {
    super.initState();
    if (!_viewRegistered) {
      ui_web.platformViewRegistry.registerViewFactory('gmu-qr-reader', (int viewId) {
        final div = web.document.createElement('div') as web.HTMLDivElement;
        div.id = 'qr-reader';
        div.style.width = '100%';
        div.style.minHeight = '280px';
        return div;
      });
      _viewRegistered = true;
    }
    _fetchHistory();
  }

  @override
  void dispose() {
    QrScannerBridge.stopCamera();
    _tokenCtrl.dispose();
    _dispensedCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchHistory() async {
    setState(() => _loadingHistory = true);
    try {
      final res = await ApiClient.get('/bunk/history');
      if (mounted) {
        setState(() => _history = (res['history'] as List?)?.cast<Map<String, dynamic>>() ?? []);
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingHistory = false);
    }
  }

  Future<void> _startCamera() async {
    setState(() {
      _errorMsg = '';
      _cameraActive = true;
    });
    await Future.delayed(const Duration(milliseconds: 200));
    await QrScannerBridge.startCamera(
      elementId: 'qr-reader',
      onSuccess: (decoded) {
        if (!mounted) return;
        setState(() {
          _cameraActive = false;
          _tokenCtrl.text = decoded.trim();
        });
        _verifyToken(decoded.trim());
      },
      onError: (err) {
        if (!mounted) return;
        setState(() {
          _cameraActive = false;
          _errorMsg = 'Camera error: $err. You can use "Take Photo to Scan" or enter the token manually.';
        });
      },
    );
  }

  Future<void> _stopCamera() async {
    await QrScannerBridge.stopCamera();
    if (mounted) setState(() => _cameraActive = false);
  }

  Future<void> _scanPhotoFile() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery);
    if (file == null) return;

    setState(() {
      _scanningFile = true;
      _errorMsg = '';
    });
    try {
      final bytes = await file.readAsBytes();
      final decoded = await QrScannerBridge.scanImageBytes(bytes, file.name);
      if (decoded.trim().isNotEmpty && mounted) {
        _tokenCtrl.text = decoded.trim();
        await _verifyToken(decoded.trim());
      }
    } catch (_) {
      if (mounted) {
        setState(() => _errorMsg = 'Could not detect a clear QR code in the selected photo. Please enter the token manually.');
      }
    } finally {
      if (mounted) setState(() => _scanningFile = false);
    }
  }

  Future<void> _verifyToken([String? override]) async {
    final token = (override ?? _tokenCtrl.text).trim();
    if (token.isEmpty) {
      setState(() => _errorMsg = 'Please enter or scan a valid QR token.');
      return;
    }

    setState(() {
      _verifying = true;
      _errorMsg = '';
      _successMsg = '';
      _confirmedReceipt = null;
      _ticketData = null;
    });

    try {
      final res = await ApiClient.get('/bunk/verify-ticket/${Uri.encodeComponent(token)}');
      if (res['valid'] == true && res['ticket'] != null) {
        final t = res['ticket'] as Map<String, dynamic>;
        await _stopCamera();
        if (mounted) {
          setState(() {
            _ticketData = t;
            _dispensedCtrl.text = (t['approved_litres'] ?? '').toString();
          });
        }
      } else {
        if (mounted) setState(() => _errorMsg = 'Invalid or unrecognized ticket QR code.');
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorMsg = e.message);
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _confirmDispense() async {
    final t = _ticketData;
    if (t == null) return;

    final litres = double.tryParse(_dispensedCtrl.text.trim());
    final maxApproved = double.tryParse(t['approved_litres']?.toString() ?? '0') ?? 0;
    if (litres == null || litres <= 0) {
      setState(() => _errorMsg = 'Please enter a valid diesel quantity in litres.');
      return;
    }
    if (litres > maxApproved) {
      setState(() => _errorMsg = 'Dispensed quantity ($litres L) cannot exceed the approved ceiling of $maxApproved L.');
      return;
    }

    setState(() {
      _confirming = true;
      _errorMsg = '';
    });

    try {
      final res = await ApiClient.post('/bunk/confirm-dispense', {
        'qr_token': _tokenCtrl.text.trim(),
        'dispensed_litres': litres,
      });
      if (mounted) {
        setState(() {
          _confirmedReceipt = res;
          _successMsg = 'Diesel dispensing of $litres L for Ticket #${res['ticket_number']} recorded successfully!';
          _ticketData = null;
          _tokenCtrl.clear();
          _dispensedCtrl.clear();
        });
      }
      await _fetchHistory();
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorMsg = e.message);
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  void _resetForNext() {
    setState(() {
      _ticketData = null;
      _confirmedReceipt = null;
      _tokenCtrl.clear();
      _dispensedCtrl.clear();
      _errorMsg = '';
      _successMsg = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.user;

    return Scaffold(
      backgroundColor: GmuColors.slate100,
      body: Column(
        children: [
          // Top Bunk Navbar
          Container(
            color: GmuColors.maroon,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1024),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(color: const Color(0xFFFBBF24), borderRadius: BorderRadius.circular(8)),
                      child: const Icon(Icons.local_gas_station, color: GmuColors.maroon, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('PETROL BUNK OPERATOR PORTAL', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                          Text(
                            'Station: ${user?.fullName ?? user?.username ?? 'Authorized Station'}',
                            style: const TextStyle(color: Color(0xFFFDE68A), fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: const Color(0xFF6B1823), borderRadius: BorderRadius.circular(6)),
                      child: Text('User: ${user?.username ?? ''}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      onPressed: () async {
                        await _stopCamera();
                        await auth.logout();
                      },
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.14), foregroundColor: Colors.white),
                      icon: const Icon(Icons.logout, size: 16),
                      label: const Text('Logout', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            ),
          ),

          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 900),
                    child: SizedBox(
                      width: double.infinity,
                      child: Column(
                    children: [
                      if (_errorMsg.isNotEmpty)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: GmuColors.rose50,
                            borderRadius: BorderRadius.circular(10),
                            border: const Border(left: BorderSide(color: GmuColors.rose600, width: 4)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.error_outline, color: GmuColors.rose600),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Dispensing Error', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: GmuColors.rose800)),
                                    Text(_errorMsg, style: const TextStyle(fontSize: 12, color: GmuColors.rose700)),
                                  ],
                                ),
                              ),
                              TextButton(onPressed: () => setState(() => _errorMsg = ''), child: const Text('Dismiss')),
                            ],
                          ),
                        ),

                      if (_successMsg.isNotEmpty && _confirmedReceipt == null)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: GmuColors.emerald50, borderRadius: BorderRadius.circular(10), border: Border.all(color: GmuColors.emerald200)),
                          child: Text(_successMsg, style: const TextStyle(fontWeight: FontWeight.bold, color: GmuColors.emerald800)),
                        ),

                      if (_confirmedReceipt != null) _buildConfirmedCard(),
                      if (_ticketData == null && _confirmedReceipt == null) _buildScanCard(),
                      if (_ticketData != null && _confirmedReceipt == null) _buildVerifyAndDispenseCard(),

                      const SizedBox(height: 22),
                      _buildHistoryTable(),
                    ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConfirmedCard() {
    final c = _confirmedReceipt!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: GmuColors.emerald600, width: 2)),
      child: Column(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: const BoxDecoration(color: GmuColors.emerald50, shape: BoxShape.circle),
            child: const Icon(Icons.check, color: GmuColors.emerald600, size: 34),
          ),
          const SizedBox(height: 12),
          const Text('Fuel Dispensing Completed', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, fontFamily: 'serif')),
          const Text('Transaction recorded in College Fleet audit log.', style: TextStyle(fontSize: 12, color: GmuColors.slate500)),
          const SizedBox(height: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: GmuColors.slate50, borderRadius: BorderRadius.circular(10), border: Border.all(color: GmuColors.slate200)),
              child: Column(
                children: [
                  _receiptRow('Ticket Number:', c['ticket_number']?.toString() ?? ''),
                  _receiptRow('Bus Identifier:', c['bus_number']?.toString() ?? ''),
                  _receiptRow('Diesel Supplied:', '${c['dispensed_litres']} Litres', highlight: GmuColors.emerald700),
                  _receiptRow('Dispense Time:', c['dispensed_at_ist']?.toString() ?? ''),
                  _receiptRow('Recorded Station:', c['station_name']?.toString() ?? ''),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          ElevatedButton.icon(
            onPressed: _resetForNext,
            style: ElevatedButton.styleFrom(backgroundColor: GmuColors.maroon, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12)),
            icon: const Icon(Icons.qr_code_scanner, size: 18),
            label: const Text('Scan Next Fuel Ticket', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _receiptRow(String k, String v, {Color? highlight}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: const TextStyle(fontSize: 12, color: GmuColors.slate500)),
          Text(v, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, fontFamily: 'monospace', color: highlight ?? GmuColors.slate900)),
        ],
      ),
    );
  }

  Widget _buildScanCard() {
    return Container(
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
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(color: GmuColors.maroon, borderRadius: BorderRadius.circular(6)),
                      child: const Icon(Icons.qr_code_2, color: Colors.white, size: 16),
                    ),
                    const SizedBox(width: 10),
                    const Text('STEP 1: SCAN APPROVED FUEL QR CODE', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _scanningFile ? null : _scanPhotoFile,
                      icon: const Icon(Icons.image_outlined, size: 16),
                      label: Text(_scanningFile ? 'Scanning...' : 'Take Photo to Scan', style: const TextStyle(fontSize: 12)),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: _cameraActive ? _stopCamera : _startCamera,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _cameraActive ? GmuColors.rose600 : GmuColors.maroon,
                        foregroundColor: _cameraActive ? Colors.white : GmuColors.gold,
                      ),
                      icon: Icon(_cameraActive ? Icons.videocam_off : Icons.camera_alt, size: 16),
                      label: Text(_cameraActive ? 'Close Camera' : 'Open Camera Scanner', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: GmuColors.slate200),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_cameraActive) ...[
                  Center(
                    child: Container(
                      width: 420,
                      height: 300,
                      decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(12)),
                      clipBehavior: Clip.antiAlias,
                      child: const HtmlElementView(viewType: 'gmu-qr-reader'),
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                const Text('DRIVER TICKET QR TOKEN', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: GmuColors.slate700)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _tokenCtrl,
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                        onSubmitted: (_) => _verifyToken(),
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search, size: 18, color: GmuColors.slate400),
                          hintText: 'e.g. QTK-2026-a9f82bc3d4e5f67a...',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      height: 46,
                      child: ElevatedButton.icon(
                        onPressed: _verifying ? null : () => _verifyToken(),
                        style: ElevatedButton.styleFrom(backgroundColor: GmuColors.maroon, foregroundColor: Colors.white),
                        icon: const Icon(Icons.verified_user, size: 17),
                        label: Text(_verifying ? 'Verifying...' : 'Verify Ticket', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Tip: Point camera at the Driver\'s mobile screen, upload a QR photo, or paste the secure token directly.',
                  style: TextStyle(fontSize: 11.5, color: GmuColors.slate500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVerifyAndDispenseCard() {
    final t = _ticketData!;
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: GmuColors.slate300)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            color: GmuColors.amber50,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.check_circle, color: GmuColors.emerald600, size: 20),
                    SizedBox(width: 8),
                    Text('STEP 2: APPROVED TICKET VERIFIED', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: GmuColors.amber950)),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6), border: Border.all(color: GmuColors.amber200)),
                  child: Text(t['ticket_number']?.toString() ?? '', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.bold, fontSize: 12)),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth >= 600 ? (constraints.maxWidth - 12) / 2 : constraints.maxWidth;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        _infoTile(w, 'BUS NUMBER & REG', '${t['bus_number']}', sub: t['bus_registration']?.toString() ?? ''),
                        _infoTile(w, 'ASSIGNED DRIVER', '${t['driver_name']}', sub: t['driver_phone']?.toString() ?? 'Phone on file'),
                        _infoTile(w, 'APPROVED MAX FUEL', '${t['approved_litres']} Litres', sub: 'Fuel Type: ${t['fuel_type']}', highlight: GmuColors.emerald700),
                        _infoTile(w, 'QR TOKEN VALIDITY', 'Expires 48h after approval', sub: t['qr_expires_at_ist']?.toString() ?? ''),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: GmuColors.amber50, borderRadius: BorderRadius.circular(12), border: Border.all(color: GmuColors.amber200)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('STEP 3: ENTER ACTUAL DIESEL SUPPLIED (LITRES)', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: GmuColors.maroon)),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _dispensedCtrl,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                        decoration: InputDecoration(
                          hintText: 'Max ${t['approved_litres']}',
                          suffixText: 'Litres',
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text('Approved ceiling: ${t['approved_litres']} L • Actual cannot exceed approved limit', style: const TextStyle(fontSize: 11.5, color: GmuColors.slate600)),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(onPressed: _resetForNext, child: const Text('Cancel / Re-Scan')),
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      onPressed: _confirming ? null : _confirmDispense,
                      style: ElevatedButton.styleFrom(backgroundColor: GmuColors.maroon, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14)),
                      icon: const Icon(Icons.check_circle_outline, size: 18),
                      label: Text(_confirming ? 'Recording...' : 'Step 4: Confirm Diesel Dispensed', style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoTile(double width, String label, String val, {String sub = '', Color? highlight}) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: GmuColors.slate50, borderRadius: BorderRadius.circular(10), border: Border.all(color: GmuColors.slate200)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: GmuColors.slate400)),
          const SizedBox(height: 4),
          Text(val, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: highlight ?? GmuColors.slate900)),
          if (sub.isNotEmpty) Text(sub, style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: GmuColors.slate500)),
        ],
      ),
    );
  }

  Widget _buildHistoryTable() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: GmuColors.slate200)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            color: GmuColors.slate50,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('RECENT STATION DISPENSING HISTORY', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: GmuColors.slate700)),
                TextButton.icon(
                  onPressed: _loadingHistory ? null : _fetchHistory,
                  icon: const Icon(Icons.refresh, size: 15),
                  label: const Text('Refresh', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: GmuColors.slate200),
          if (_history.isEmpty)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Center(child: Text('No recent fueling records confirmed by this station account yet.', style: TextStyle(fontSize: 12, color: GmuColors.slate400))),
            )
          else
            FullWidthTable(
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(GmuColors.slate100),
                columns: const [
                  DataColumn(label: Text('TICKET #', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                  DataColumn(label: Text('BUS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                  DataColumn(label: Text('DRIVER', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                  DataColumn(label: Text('DISPENSED (L)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                  DataColumn(label: Text('TIMESTAMP (IST)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                ],
                rows: _history.map((h) {
                  return DataRow(
                    cells: [
                      DataCell(Text(h['ticket_number']?.toString() ?? '', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.bold))),
                      DataCell(Text(h['bus_number']?.toString() ?? '')),
                      DataCell(Text(h['driver_name']?.toString() ?? '')),
                      DataCell(Text('${h['dispensed_litres']} L', style: const TextStyle(fontWeight: FontWeight.bold, color: GmuColors.emerald700))),
                      DataCell(Text(h['dispensed_at_ist']?.toString() ?? '', style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: GmuColors.slate500))),
                    ],
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }
}
