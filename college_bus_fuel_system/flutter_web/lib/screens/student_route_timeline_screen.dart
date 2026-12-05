import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../theme/gmu_theme.dart';

class StudentRouteTimelineScreen extends StatefulWidget {
  final int scheduleId;
  final int? busId;
  final VoidCallback onBack;

  const StudentRouteTimelineScreen({
    super.key,
    required this.scheduleId,
    this.busId,
    required this.onBack,
  });

  @override
  State<StudentRouteTimelineScreen> createState() => _StudentRouteTimelineScreenState();
}

class _StudentRouteTimelineScreenState extends State<StudentRouteTimelineScreen> {
  Map<String, dynamic>? _schedule;
  List<Map<String, dynamic>> _stops = [];
  bool _loading = true;
  String _errorMsg = '';

  @override
  void initState() {
    super.initState();
    _loadTimeline();
  }

  Future<void> _loadTimeline() async {
    setState(() {
      _loading = true;
      _errorMsg = '';
    });
    try {
      final path = (widget.busId != null && widget.busId! > 0)
          ? '/student/schedules/bus/${widget.busId}'
          : '/student/schedules/${widget.scheduleId}';
      final res = await ApiClient.get(path);
      if (mounted) {
        setState(() {
          _schedule = res['schedule'] as Map<String, dynamic>?;
          _stops = (res['stops'] as List?)?.cast<Map<String, dynamic>>() ?? [];
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorMsg = e.message);
    } catch (_) {
      if (mounted) setState(() => _errorMsg = 'Failed to load stop timetable.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sched = _schedule;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton.icon(
          onPressed: widget.onBack,
          icon: const Icon(Icons.arrow_back, size: 17, color: GmuColors.maroon),
          label: const Text(
            'Back',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: GmuColors.maroon),
          ),
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: GmuColors.slate200),
            backgroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 16),

        if (_loading)
          const SizedBox(
            height: 260,
            child: Center(child: CircularProgressIndicator(color: GmuColors.maroon)),
          )
        else if (_errorMsg.isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: GmuColors.rose50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: GmuColors.rose200),
            ),
            child: Text(_errorMsg, style: const TextStyle(color: GmuColors.rose700, fontWeight: FontWeight.w600)),
          )
        else if (sched != null) ...[
          // Route Title Banner
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [GmuColors.maroon, GmuColors.maroonDeep]),
              borderRadius: BorderRadius.circular(14),
              boxShadow: const [BoxShadow(color: Color(0x18000000), blurRadius: 12, offset: Offset(0, 4))],
            ),
            child: Text(
              sched['route_name']?.toString() ?? '',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                fontFamily: 'serif',
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 18),

          // Vertical Stop-Wise Timetable Container
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: GmuColors.slate200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'COMPLETE STOP-WISE TIMETABLE',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: GmuColors.slate500,
                    letterSpacing: 0.7,
                  ),
                ),
                const SizedBox(height: 16),
                for (var i = 0; i < _stops.length; i++)
                  _buildTimelineStopRow(_stops[i], isFirst: i == 0, isLast: i == _stops.length - 1),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildTimelineStopRow(
    Map<String, dynamic> stop, {
    required bool isFirst,
    required bool isLast,
  }) {
    final isPickup = stop['is_student_pickup'] == true;
    final stopName = stop['stop_name']?.toString() ?? '';
    final arrival = stop['scheduled_arrival']?.toString() ?? '';
    final order = stop['stop_order']?.toString() ?? '';

    Color nodeFill = Colors.white;
    Color nodeBorder = GmuColors.slate300;
    Widget? nodeInner;

    if (isPickup) {
      nodeFill = GmuColors.maroon;
      nodeBorder = GmuColors.gold;
      nodeInner = const Icon(Icons.person_pin_circle, size: 16, color: GmuColors.gold);
    } else if (isFirst) {
      nodeFill = GmuColors.emerald600;
      nodeBorder = GmuColors.emerald200;
      nodeInner = const Icon(Icons.play_arrow_rounded, size: 15, color: Colors.white);
    } else if (isLast) {
      nodeFill = GmuColors.maroon;
      nodeBorder = GmuColors.rose200;
      nodeInner = const Icon(Icons.flag_rounded, size: 14, color: GmuColors.gold);
    } else {
      nodeInner = Container(
        width: 8,
        height: 8,
        decoration: const BoxDecoration(color: GmuColors.maroon, shape: BoxShape.circle),
      );
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Left Column: Scheduled Arrival Time
          SizedBox(
            width: 86,
            child: Padding(
              padding: const EdgeInsets.only(top: 10, right: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    arrival,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'monospace',
                      color: isPickup
                          ? GmuColors.maroon
                          : (isFirst
                              ? GmuColors.emerald700
                              : (isLast ? GmuColors.maroon : GmuColors.slate700)),
                    ),
                  ),
                  const Text(
                    'Scheduled',
                    style: TextStyle(fontSize: 9.5, color: GmuColors.slate400, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),

          // Center Column: Connected Route Rail + Circular Stop Indicator
          SizedBox(
            width: 34,
            child: Column(
              children: [
                Expanded(
                  flex: 1,
                  child: Container(
                    width: 3,
                    color: isFirst ? Colors.transparent : GmuColors.maroon.withValues(alpha: 0.28),
                  ),
                ),
                Container(
                  width: isPickup ? 30 : 24,
                  height: isPickup ? 30 : 24,
                  decoration: BoxDecoration(
                    color: nodeFill,
                    shape: BoxShape.circle,
                    border: Border.all(color: nodeBorder, width: isPickup ? 3 : 2.5),
                    boxShadow: isPickup
                        ? [
                            BoxShadow(
                              color: GmuColors.maroon.withValues(alpha: 0.28),
                              blurRadius: 8,
                              spreadRadius: 1,
                            ),
                          ]
                        : null,
                  ),
                  child: Center(child: nodeInner),
                ),
                Expanded(
                  flex: 3,
                  child: Container(
                    width: 3,
                    color: isLast ? Colors.transparent : GmuColors.maroon.withValues(alpha: 0.28),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),

          // Right Column: Stop Info Card
          Expanded(
            child: Container(
              margin: EdgeInsets.only(bottom: isLast ? 0 : 12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: isPickup
                    ? GmuColors.amber50
                    : (isFirst
                        ? GmuColors.emerald50.withValues(alpha: 0.5)
                        : (isLast ? GmuColors.rose50.withValues(alpha: 0.5) : GmuColors.slate50)),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isPickup
                      ? GmuColors.goldMuted
                      : (isFirst
                          ? GmuColors.emerald200
                          : (isLast ? GmuColors.rose200 : GmuColors.slate200)),
                  width: isPickup ? 1.8 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Stop $order',
                        style: const TextStyle(
                          fontSize: 10,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w800,
                          color: GmuColors.slate400,
                        ),
                      ),
                      if (isFirst)
                        _stopTag('STARTING POINT', GmuColors.emerald600, Colors.white),
                      if (isLast)
                        _stopTag('ENDING POINT', GmuColors.maroon, GmuColors.gold),
                      if (isPickup)
                        _stopTag('YOUR PICKUP STOP', GmuColors.maroon, GmuColors.gold),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    stopName,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: isPickup ? FontWeight.w800 : FontWeight.w700,
                      color: isPickup ? GmuColors.maroon : GmuColors.slate900,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stopTag(String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(
        label,
        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: fg, letterSpacing: 0.4),
      ),
    );
  }
}
