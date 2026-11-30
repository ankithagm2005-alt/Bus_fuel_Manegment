import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../services/auth_service.dart';
import '../services/fuel_service.dart';
import '../models/bus_model.dart';
import '../models/fuel_entry_model.dart';
import 'fuel_entry_screen.dart';
import 'raise_ticket_screen.dart';
import 'submission_detail_screen.dart';
import 'submission_history_screen.dart';
import '../widgets/status_pill.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  BusModel? _assignedBus;
  List<FuelEntryModel> _recentSubmissions = [];
  Map<String, dynamic>? _ticketStatus;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadDashboardData();
  }

  Future<void> _loadDashboardData() async {
    final auth = Provider.of<AuthService>(context, listen: false);
    if (auth.token == null) return;

    setState(() => _isLoading = true);

    BusModel? bus = _assignedBus;
    Map<String, dynamic>? tStatus = _ticketStatus;
    List<FuelEntryModel> records = _recentSubmissions;

    // 1. Bus Assignment
    try {
      bus = await FuelService.getMyAssignedBus(auth.token!);
    } catch (e) {
      if (e.toString().contains('UNAUTHORIZED')) {
        await auth.logout();
        return;
      }
      debugPrint('[Dashboard] Bus fetch notice: $e');
    }

    // 2. Driver Ticket Status
    try {
      tStatus = await FuelService.getDriverTicketStatus(auth.token!);
    } catch (e) {
      if (e.toString().contains('UNAUTHORIZED')) {
        await auth.logout();
        return;
      }
      debugPrint('[Dashboard] Ticket status notice: $e');
    }

    // 3. Fuel Records / Bills
    try {
      records = await FuelService.getMyRecords(auth.token!);
    } catch (e) {
      if (e.toString().contains('UNAUTHORIZED')) {
        await auth.logout();
        return;
      }
      debugPrint('[Dashboard] Records fetch notice: $e');
    }

    if (mounted) {
      setState(() {
        _assignedBus = bus;
        _ticketStatus = tStatus;
        _recentSubmissions = records.take(5).toList();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthService>(context);
    final driver = auth.currentUser;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Driver Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadDashboardData,
            tooltip: 'Refresh',
          ),
          IconButton(
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => auth.logout(),
            tooltip: 'Sign Out',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadDashboardData,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Driver Info Header
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF1E3A8A), Color(0xFF2563EB)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 24,
                            backgroundColor: Colors.white.withOpacity(0.2),
                            child: const Icon(Icons.person, color: Colors.white, size: 28),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  driver?.fullName ?? 'Driver',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Employee ID: ${driver?.username ?? '—'}',
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.8),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Assigned Bus Details Card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.02),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.directions_bus, size: 18, color: Color(0xFF2563EB)),
                                  const SizedBox(width: 6),
                                  const Text(
                                    'Assigned Vehicle',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                      color: Color(0xFF334155),
                                    ),
                                  ),
                                ],
                              ),
                              if (_assignedBus != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.green.shade50,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    _assignedBus!.status,
                                    style: TextStyle(
                                      color: Colors.green.shade800,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 10,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const Divider(height: 20),
                          if (_assignedBus == null)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                'No bus is currently assigned to your driver account. Please contact Fleet Administrator.',
                                style: TextStyle(color: Colors.orange, fontSize: 12),
                              ),
                            )
                          else
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _assignedBus!.busNumber,
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                    Text(
                                      _assignedBus!.registrationNumber,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF64748B),
                                        fontFamily: 'monospace',
                                      ),
                                    ),
                                  ],
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    const Text(
                                      'Current Odometer',
                                      style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                    ),
                                    Text(
                                      '${_assignedBus!.currentOdometer.toStringAsFixed(0)} km',
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF1E3A8A),
                                        fontFamily: 'monospace',
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Ticket Status Card
                    _buildTicketCard(context),

                    // Quick Actions
                    const Text(
                      'Quick Actions',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        // 1. Raise Fuel Ticket
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              if (_assignedBus == null) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('No bus currently assigned. Please contact the Fleet Administrator.'),
                                    backgroundColor: Color(0xFFDC2626),
                                  ),
                                );
                                return;
                              }
                              final res = await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => RaiseTicketScreen(bus: _assignedBus!),
                                ),
                              );
                              if (res == true) _loadDashboardData();
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1E3A8A),
                                borderRadius: BorderRadius.circular(12),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF1E3A8A).withValues(alpha: 0.15),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Column(
                                children: const [
                                  Icon(Icons.confirmation_num_outlined, color: Colors.white, size: 24),
                                  SizedBox(height: 6),
                                  Text(
                                    'Raise Ticket',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),

                        // 2. Submit Fuel Bill
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              if (_assignedBus == null) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('No bus currently assigned. Please contact the Fleet Administrator.'),
                                    backgroundColor: Color(0xFFDC2626),
                                    duration: Duration(seconds: 4),
                                  ),
                                );
                                return;
                              }
                              final hasApproved = _ticketStatus?['has_approved'] == true;
                              if (!hasApproved) {
                                final hasPending = _ticketStatus?['has_pending'] == true;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      hasPending
                                          ? 'Your fuel ticket is currently pending Admin approval. Bill submission will unlock once approved.'
                                          : 'An approved fuel ticket is required before fueling. Please raise a ticket first.',
                                    ),
                                    backgroundColor: hasPending ? const Color(0xFFD97706) : const Color(0xFFDC2626),
                                    duration: const Duration(seconds: 4),
                                  ),
                                );
                                return;
                              }
                              final approvedList = _ticketStatus?['approved_tickets'] as List?;
                              final ticket = approvedList != null && approvedList.isNotEmpty ? approvedList.first : null;
                              final res = await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => FuelEntryScreen(
                                    bus: _assignedBus!,
                                    ticketId: ticket?['id'],
                                    ticketNumber: ticket?['ticket_number'],
                                  ),
                                ),
                              );
                              if (res == true) _loadDashboardData();
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
                              decoration: BoxDecoration(
                                color: (_ticketStatus?['has_approved'] == true)
                                    ? const Color(0xFF16A34A)
                                    : const Color(0xFF2563EB),
                                borderRadius: BorderRadius.circular(12),
                                boxShadow: [
                                  BoxShadow(
                                    color: ((_ticketStatus?['has_approved'] == true)
                                            ? const Color(0xFF16A34A)
                                            : const Color(0xFF2563EB))
                                        .withValues(alpha: 0.15),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Column(
                                children: const [
                                  Icon(Icons.local_gas_station_rounded, color: Colors.white, size: 24),
                                  SizedBox(height: 6),
                                  Text(
                                    'Submit Bill',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),

                        // 3. My Fuel Bills
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const SubmissionHistoryScreen(),
                                ),
                              );
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFCBD5E1)),
                              ),
                              child: Column(
                                children: const [
                                  Icon(Icons.receipt_long_rounded, color: Color(0xFF1E3A8A), size: 24),
                                  SizedBox(height: 6),
                                  Text(
                                    'Fuel Bills',
                                    style: TextStyle(
                                      color: Color(0xFF0F172A),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Recent Submissions Section
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Recent Submissions',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const SubmissionHistoryScreen(),
                              ),
                            );
                          },
                          child: const Text('View All', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    if (_recentSubmissions.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(24),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: const Text(
                          'No fuel entries submitted yet.',
                          style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                        ),
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _recentSubmissions.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final rec = _recentSubmissions[index];
                          return InkWell(
                            onTap: () async {
                              final res = await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => SubmissionDetailScreen(record: rec),
                                ),
                              );
                              if (res == true) _loadDashboardData();
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 18,
                                    backgroundColor: const Color(0xFFEFF6FF),
                                    child: const Icon(
                                      Icons.receipt_long_rounded,
                                      color: Color(0xFF2563EB),
                                      size: 18,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          rec.referenceCode,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                            fontFamily: 'monospace',
                                          ),
                                        ),
                                        Text(
                                          '${rec.fuelLitres} L • ₹${rec.totalCost.toStringAsFixed(2)}${rec.mileageKmpl != null ? " • ${rec.mileageKmpl!.toStringAsFixed(1)} km/L" : ""}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: Color(0xFF64748B),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  StatusPill(status: rec.status),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildTicketCard(BuildContext context) {
    if (_assignedBus == null) {
      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFDE68A)),
        ),
        child: Row(
          children: const [
            Icon(Icons.info_outline_rounded, color: Color(0xFFD97706), size: 24),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'No bus currently assigned. Please contact Fleet Administrator to assign a bus before raising fuel tickets or submitting bills.',
                style: TextStyle(fontSize: 12, color: Color(0xFF92400E)),
              ),
            ),
          ],
        ),
      );
    }

    final hasApproved = _ticketStatus?['has_approved'] == true;
    final hasPending = _ticketStatus?['has_pending'] == true;
    final hasRejected = _ticketStatus?['has_rejected'] == true && !hasApproved && !hasPending;

    if (hasApproved) {
      final approvedList = (_ticketStatus?['approved_tickets'] as List?)?.cast<Map<String, dynamic>>();
      // Select the latest eligible approved ticket with a valid QR token that has not been dispensed
      Map<String, dynamic>? ticket;
      if (approvedList != null && approvedList.isNotEmpty) {
        ticket = approvedList.cast<Map<String, dynamic>?>().firstWhere(
          (t) => t != null && t['qr_token'] != null && t['dispense_status'] != 'DISPENSED',
          orElse: () => approvedList.first,
        );
      }
      final activeTicket = ticket;
      final ticketNum = activeTicket?['ticket_number'] ?? 'Approved';
      final litres = activeTicket?['requested_litres'] ?? '—';

      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDF4),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF86EFAC)),
          boxShadow: [
            BoxShadow(
              color: Colors.green.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 20),
                const SizedBox(width: 8),
                const Text(
                  'Fuel Ticket Approved',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF15803D),
                    fontSize: 14,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    ticketNum.toString(),
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                      color: Color(0xFF166534),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (activeTicket != null && activeTicket['qr_token'] != null && activeTicket['dispense_status'] != 'DISPENSED') ...[
              Text(
                'Approved for $litres Litres. Present this QR code to the Petrol Bunk attendant to receive diesel before submitting your bill.',
                style: const TextStyle(fontSize: 12, color: Color(0xFF166534), fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => _showFuelQrDialog(context, activeTicket),
                  icon: const Icon(Icons.qr_code_2_rounded, size: 20),
                  label: const Text('Show Petrol Bunk QR Code'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF541019),
                    foregroundColor: const Color(0xFFF6D782),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    elevation: 2,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Fuel must be confirmed by the petrol bunk before you can submit the fuel bill.'),
                        backgroundColor: Color(0xFFD97706),
                      ),
                    );
                  },
                  icon: const Icon(Icons.lock_outline_rounded, size: 16),
                  label: const Text('Submit Fuel Bill (Awaiting Bunk Dispense)'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF94A3B8),
                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ] else if (activeTicket != null && activeTicket['dispense_status'] == 'DISPENSED') ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFF86EFAC)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.local_gas_station_rounded, color: Color(0xFF15803D), size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Fuel Dispensed: ${activeTicket['dispensed_litres']} L by ${activeTicket['bunk_name'] ?? 'Authorized Station'}. You may now upload your fuel bill.',
                        style: const TextStyle(fontSize: 11, color: Color(0xFF166534), fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    final res = await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => FuelEntryScreen(
                          bus: _assignedBus!,
                          ticketId: activeTicket['id'],
                          ticketNumber: activeTicket['ticket_number'],
                        ),
                      ),
                    );
                    if (res == true) _loadDashboardData();
                  },
                  icon: const Icon(Icons.receipt_long_rounded, size: 18),
                  label: const Text('Submit Fuel Bill With This Ticket'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ] else ...[
              Text(
                'Approved for $litres Litres. You may now proceed to fuel Bus #${_assignedBus!.busNumber} and submit your bill.',
                style: const TextStyle(fontSize: 12, color: Color(0xFF166534)),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    final res = await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => FuelEntryScreen(
                          bus: _assignedBus!,
                          ticketId: ticket?['id'],
                          ticketNumber: ticket?['ticket_number'],
                        ),
                      ),
                    );
                    if (res == true) _loadDashboardData();
                  },
                  icon: const Icon(Icons.receipt_long_rounded, size: 18),
                  label: const Text('Submit Fuel Bill With This Ticket'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    } else if (hasPending) {
      final pendingList = _ticketStatus?['pending_tickets'] as List?;
      final ticket = pendingList != null && pendingList.isNotEmpty ? pendingList.first : null;
      final ticketNum = ticket?['ticket_number'] ?? 'Pending';
      final litres = ticket?['requested_litres'] ?? '—';

      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFDE68A)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.hourglass_top_rounded, color: Color(0xFFD97706), size: 20),
                const SizedBox(width: 8),
                const Text(
                  'Fuel Ticket Pending Approval',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFB45309),
                    fontSize: 14,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    ticketNum.toString(),
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Ticket for $litres Litres has been submitted to the Administrator. Fueling and bill submission will be unlocked upon approval.',
              style: const TextStyle(fontSize: 12, color: Color(0xFF92400E)),
            ),
          ],
        ),
      );
    } else if (hasRejected) {
      final reason = _ticketStatus?['latest_rejected_reason'] ?? 'No reason provided';

      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFECACA)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: const [
                Icon(Icons.cancel_outlined, color: Color(0xFFDC2626), size: 20),
                SizedBox(width: 8),
                Text(
                  'Previous Ticket Rejected',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFB91C1C),
                    fontSize: 14,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Admin remarks: $reason',
              style: const TextStyle(fontSize: 12, color: Color(0xFF991B1B)),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () async {
                  final res = await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => RaiseTicketScreen(bus: _assignedBus!),
                    ),
                  );
                  if (res == true) _loadDashboardData();
                },
                icon: const Icon(Icons.add_circle_outline, size: 18),
                label: const Text('Raise New Fuel Ticket'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ],
        ),
      );
    } else {
      // No active ticket
      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFCBD5E1)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: const [
                Icon(Icons.confirmation_num_outlined, color: Color(0xFF2563EB), size: 20),
                SizedBox(width: 8),
                Text(
                  'Fuel Ticket Required Before Fueling',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1E293B),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Per institutional policy, drivers must request and receive an approved fuel ticket prior to refueling.',
              style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () async {
                  final res = await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => RaiseTicketScreen(bus: _assignedBus!),
                    ),
                  );
                  if (res == true) _loadDashboardData();
                },
                icon: const Icon(Icons.add_task_rounded, size: 18),
                label: const Text('Raise Fuel Ticket'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ],
        ),
      );
    }
  }

  void _showFuelQrDialog(BuildContext context, Map<String, dynamic> ticket) {
    final token = ticket['qr_token']?.toString() ?? '';
    final ticketNum = ticket['ticket_number']?.toString() ?? 'TICKET';
    final litres = ticket['requested_litres']?.toString() ?? '0';
    final busNum = _assignedBus?.busNumber ?? '';
    final busReg = _assignedBus?.registrationNumber ?? '';
    final expiryIst = ticket['qr_expires_at_ist']?.toString() ?? 'Valid for 48 hours';

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: const Color(0xFF541019),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.qr_code_2_rounded, color: Color(0xFFF6D782), size: 20),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Fuel Dispense QR',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF1E293B)),
                      ),
                    ],
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded, size: 20, color: Color(0xFF94A3B8)),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Real, Scannable ISO/IEC 18004 QR Code Card
              Container(
                width: 240,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0), width: 2),
                  boxShadow: const [
                    BoxShadow(color: Color(0x10000000), blurRadius: 8, offset: Offset(0, 2)),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      color: Colors.white,
                      child: QrImageView(
                        data: token,
                        version: QrVersions.auto,
                        size: 180,
                        backgroundColor: Colors.white,
                        eyeStyle: const QrEyeStyle(
                          eyeShape: QrEyeShape.square,
                          color: Color(0xFF541019),
                        ),
                        dataModuleStyle: const QrDataModuleStyle(
                          dataModuleShape: QrDataModuleShape.square,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      ticketNum,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, fontFamily: 'monospace', color: Color(0xFF541019)),
                    ),
                    const Text(
                      'Scan to Confirm Diesel',
                      style: TextStyle(fontSize: 10, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Details Panel
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Bus / Vehicle:', style: TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                        Text('Bus #$busNum ($busReg)', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Approved Max:', style: TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                        Text('$litres Litres (DIESEL)', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF15803D))),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('QR Expiry:', style: TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                        Text(expiryIst, style: const TextStyle(fontSize: 10, fontFamily: 'monospace', color: Color(0xFF475569))),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Token Copy Button
              OutlinedButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: token));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Secure QR token copied to clipboard!'),
                      duration: Duration(seconds: 2),
                    ),
                  );
                },
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: const Text('Copy Token for Manual Entry', style: TextStyle(fontSize: 11)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF541019),
                  side: const BorderSide(color: Color(0xFF541019)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
              ),

              const SizedBox(height: 8),
              const Text(
                'Present this screen to the petrol bunk attendant. The attendant will confirm actual litres dispensed.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
