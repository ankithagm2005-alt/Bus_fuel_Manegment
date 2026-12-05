import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../theme/gmu_theme.dart';
import '../widgets/page_header.dart';

class StudentBusScheduleScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final ValueChanged<String> onOpenRouteTimeline;

  const StudentBusScheduleScreen({
    super.key,
    this.onBack,
    required this.onOpenRouteTimeline,
  });

  @override
  State<StudentBusScheduleScreen> createState() => _StudentBusScheduleScreenState();
}

class _StudentBusScheduleScreenState extends State<StudentBusScheduleScreen> {
  String? _selectedStopName;
  Map<String, dynamic> _today = {};
  List<Map<String, dynamic>> _buses = [];
  List<String> _stopOptions = [];
  bool _loading = true;
  bool _savingStop = false;
  String _errorMsg = '';

  @override
  void initState() {
    super.initState();
    _initialLoad();
  }

  Future<void> _initialLoad() async {
    await Future.wait([
      _fetchStops(),
      _fetchSchedules(),
    ]);
  }

  Future<void> _fetchStops() async {
    try {
      final res = await ApiClient.get('/student/stops');
      final raw = (res['stops'] as List?)?.cast<Map<String, dynamic>>() ?? [];
      final seen = <String>{};
      final names = <String>[];
      for (final s in raw) {
        final name = (s['stop_name'] ?? '').toString().trim();
        if (name.isEmpty) continue;
        if (seen.add(name.toLowerCase())) {
          names.add(name);
        }
      }
      if (mounted) {
        setState(() => _stopOptions = names);
      }
    } catch (_) {
      // Handled smoothly if schedules also reports error
    }
  }

  Future<void> _fetchSchedules() async {
    setState(() {
      _loading = true;
      _errorMsg = '';
    });
    try {
      final responses = await Future.wait([
        ApiClient.get('/student/schedules', params: const {'shift_period': 'MORNING'}),
        ApiClient.get('/student/schedules', params: const {'shift_period': 'EVENING'}),
      ]);
      final morningRes = responses[0];
      final eveningRes = responses[1];
      final combined = <Map<String, dynamic>>[
        ...((morningRes['buses'] as List?)?.cast<Map<String, dynamic>>() ?? []).map((e) => Map<String, dynamic>.from(e)),
        ...((eveningRes['buses'] as List?)?.cast<Map<String, dynamic>>() ?? []).map((e) => Map<String, dynamic>.from(e)),
      ];
      combined.sort((a, b) {
        final ta = (a['scheduled_arrival_24h'] ?? '').toString();
        final tb = (b['scheduled_arrival_24h'] ?? '').toString();
        return ta.compareTo(tb);
      });
      bool assignedNext = false;
      for (final bus in combined) {
        if (bus['is_upcoming'] == true && !assignedNext) {
          bus['is_next_bus'] = true;
          assignedNext = true;
        } else {
          bus['is_next_bus'] = false;
        }
      }
      if (mounted) {
        setState(() {
          _selectedStopName = morningRes['selected_stop_name']?.toString() ??
              eveningRes['selected_stop_name']?.toString();
          _today = (morningRes['today'] as Map<String, dynamic>?) ??
              (eveningRes['today'] as Map<String, dynamic>?) ??
              {};
          _buses = combined;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorMsg = e.message);
    } catch (_) {
      if (mounted) setState(() => _errorMsg = 'Unable to load bus schedule from server.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String? get _resolvedDropdownStop {
    final cur = _selectedStopName?.trim();
    if (cur == null || cur.isEmpty) return null;
    for (final name in _stopOptions) {
      if (name.toLowerCase() == cur.toLowerCase()) return name;
    }
    return null;
  }

  Future<void> _updatePickupStop(String? chosen) async {
    if (chosen == null || chosen.trim().isEmpty) return;
    setState(() {
      _savingStop = true;
      _errorMsg = '';
    });
    try {
      await ApiClient.put('/student/pickup-stop', {'stop_name': chosen});
      await _fetchSchedules();
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorMsg = e.message);
    } catch (_) {
      if (mounted) setState(() => _errorMsg = 'Unable to save pickup stop.');
    } finally {
      if (mounted) setState(() => _savingStop = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final todayLabel = _today['full_date_label']?.toString() ?? 'Today';
    final hasStop = _selectedStopName != null && _selectedStopName!.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Bus Route',
          subtitle: 'Fixed institutional bus timetable filtered for your pickup stop',
          onBack: widget.onBack,
          leadingIcon: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: GmuColors.maroon, borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.directions_bus, color: GmuColors.goldMuted, size: 20),
          ),
        ),
        const SizedBox(height: 16),

        // Date, Day & Selected Pickup Stop Header Card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: GmuColors.slate200),
            boxShadow: const [BoxShadow(color: Color(0x08000000), blurRadius: 8, offset: Offset(0, 2))],
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 560;
              final datePill = Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: GmuColors.slate50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: GmuColors.slate200),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.calendar_today, size: 14, color: GmuColors.maroon),
                    const SizedBox(width: 7),
                    Text(
                      todayLabel,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: GmuColors.slate800,
                      ),
                    ),
                  ],
                ),
              );

              final stopSelector = Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: hasStop ? GmuColors.emerald50 : GmuColors.amber50,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.location_on,
                      size: 20,
                      color: hasStop ? GmuColors.emerald700 : GmuColors.amber800,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'SELECT PICKUP STOP',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: GmuColors.slate400,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 6),
                        ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: isWide ? 420 : double.infinity),
                          child: DropdownButtonFormField<String>(
                            key: ValueKey('header_stop_${_resolvedDropdownStop ?? ''}_${_stopOptions.length}'),
                            initialValue: _resolvedDropdownStop,
                            isExpanded: true,
                            decoration: InputDecoration(
                              hintText: _stopOptions.isEmpty
                                  ? 'Loading stops...'
                                  : 'Choose your pickup stop',
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              filled: true,
                              fillColor: GmuColors.slate50,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(color: GmuColors.slate200),
                              ),
                            ),
                            items: _stopOptions
                                .map(
                                  (name) => DropdownMenuItem<String>(
                                    value: name,
                                    child: Text(
                                      name,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: GmuColors.slate900,
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (_savingStop || _stopOptions.isEmpty) ? null : _updatePickupStop,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );

              if (isWide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: stopSelector),
                    const SizedBox(width: 16),
                    datePill,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  datePill,
                  const SizedBox(height: 12),
                  stopSelector,
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 16),

        if (_errorMsg.isNotEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: GmuColors.rose50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: GmuColors.rose200),
            ),
            child: Text(
              _errorMsg,
              style: const TextStyle(color: GmuColors.rose700, fontWeight: FontWeight.w600, fontSize: 12.5),
            ),
          ),

        // Available Buses Serving Student Pickup Stop
        if (_loading)
          const SizedBox(
            height: 220,
            child: Center(child: CircularProgressIndicator(color: GmuColors.maroon)),
          )
        else if (!hasStop)
          _buildEmptyStateCard(
            icon: Icons.add_location_alt_outlined,
            title: 'Select Your Pickup Stop',
            subtitle: 'Choose your boarding stop to view all buses serving that stop and their scheduled arrival times.',
            showSelectButton: true,
          )
        else if (_buses.isEmpty)
          _buildEmptyStateCard(
            icon: Icons.directions_bus_outlined,
            title: 'No buses available for this stop today',
            subtitle: 'No active buses pass through $_selectedStopName under the fixed timetable.',
            showSelectButton: false,
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: _buses.map(_buildBusCard).toList(),
          ),
      ],
    );
  }

  Widget _buildBusCard(Map<String, dynamic> b) {
    final isNext = b['is_next_bus'] == true;
    final schedId = int.tryParse(b['schedule_id']?.toString() ?? '0') ?? 0;
    final busId = int.tryParse(b['bus_id']?.toString() ?? '0') ?? 0;
    final routeKey = schedId > 0 ? '$schedId' : 'bus-$busId';

    final nextBadge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: GmuColors.emerald600,
        borderRadius: BorderRadius.circular(999),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.bolt, size: 13, color: Colors.white),
          SizedBox(width: 4),
          Text(
            'NEXT BUS',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );

    final busIdentity = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: isNext ? GmuColors.emerald50 : GmuColors.slate100,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            Icons.directions_bus_filled_rounded,
            color: isNext ? GmuColors.emerald700 : GmuColors.maroon,
            size: 24,
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    b['bus_number']?.toString() ?? '',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'monospace',
                      color: GmuColors.slate900,
                    ),
                  ),
                  if (isNext) nextBadge,
                ],
              ),
              Text(
                b['registration_number']?.toString() ?? '',
                style: const TextStyle(fontSize: 11.5, color: GmuColors.slate500),
              ),
            ],
          ),
        ),
      ],
    );

    final arrivalBox = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: isNext ? GmuColors.emerald50 : GmuColors.slate50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isNext ? GmuColors.emerald200 : GmuColors.slate200,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Text(
            'SCHEDULED ARRIVAL',
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: GmuColors.slate500,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            b['scheduled_arrival']?.toString() ?? '',
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              fontFamily: 'monospace',
              color: isNext ? GmuColors.emerald800 : GmuColors.maroon,
            ),
          ),
        ],
      ),
    );

    final viewRouteButton = ElevatedButton.icon(
      onPressed: () => widget.onOpenRouteTimeline(routeKey),
      style: ElevatedButton.styleFrom(
        backgroundColor: GmuColors.maroon,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      icon: const Icon(Icons.timeline, size: 17, color: GmuColors.gold),
      label: const Text(
        'VIEW ROUTE',
        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, letterSpacing: 0.4),
      ),
    );

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isNext ? GmuColors.emerald600 : GmuColors.slate200,
          width: isNext ? 2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isNext ? const Color(0x16059669) : const Color(0x08000000),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 560) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: busIdentity),
                const SizedBox(width: 14),
                arrivalBox,
                const SizedBox(width: 14),
                viewRouteButton,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: busIdentity),
                  const SizedBox(width: 10),
                  arrivalBox,
                ],
              ),
              const SizedBox(height: 14),
              viewRouteButton,
            ],
          );
        },
      ),
    );
  }

  Widget _buildEmptyStateCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool showSelectButton,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: GmuColors.slate200),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(color: GmuColors.slate100, shape: BoxShape.circle),
            child: Icon(icon, size: 28, color: GmuColors.slate400),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              fontFamily: 'serif',
              color: GmuColors.slate900,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12.5, color: GmuColors.slate500, height: 1.4),
          ),
          if (showSelectButton && _stopOptions.isNotEmpty) ...[
            const SizedBox(height: 16),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: DropdownButtonFormField<String>(
                key: ValueKey('empty_stop_${_resolvedDropdownStop ?? ''}_${_stopOptions.length}'),
                initialValue: _resolvedDropdownStop,
                isExpanded: true,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.location_on, size: 18, color: GmuColors.maroon),
                  hintText: 'Select your pickup stop',
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                items: _stopOptions
                    .map(
                      (name) => DropdownMenuItem<String>(
                        value: name,
                        child: Text(name, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: _savingStop ? null : _updatePickupStop,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
