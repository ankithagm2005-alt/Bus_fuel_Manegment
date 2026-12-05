import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../theme/gmu_theme.dart';
import '../widgets/page_header.dart';

class DriverRouteTimelineScreen extends StatefulWidget {
  final VoidCallback onBack;

  const DriverRouteTimelineScreen({
    super.key,
    required this.onBack,
  });

  @override
  State<DriverRouteTimelineScreen> createState() => _DriverRouteTimelineScreenState();
}

class _DriverRouteTimelineScreenState extends State<DriverRouteTimelineScreen> {
  Map<String, dynamic>? _route;
  bool _routeDeactivated = false;
  bool _loading = true;
  String _errorMsg = '';

  @override
  void initState() {
    super.initState();
    _loadAssignedRoute();
  }

  Future<void> _loadAssignedRoute() async {
    setState(() {
      _loading = true;
      _errorMsg = '';
    });
    try {
      final res = await ApiClient.get('/buses/my-route');
      if (mounted) {
        setState(() {
          _route = res['assigned_route'] as Map<String, dynamic>?;
          _routeDeactivated = res['route_deactivated'] == true;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorMsg = e.message);
    } catch (_) {
      if (mounted) setState(() => _errorMsg = 'Failed to load assigned bus route.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final route = _route;
    final stops = (route?['stops'] as List?)?.cast<Map<String, dynamic>>() ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: route != null ? '${route['bus_number']} • Assigned Bus Route' : 'Assigned Bus Route',
          subtitle: route != null
              ? '${route['route_name']} • ${route['total_stops'] ?? stops.length} Stops'
              : 'Complete ordered student pickup route timeline',
          onBack: widget.onBack,
          leadingIcon: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: GmuColors.maroon, borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.timeline, color: GmuColors.goldMuted, size: 22),
          ),
          actions: [
            OutlinedButton.icon(
              onPressed: _loading ? null : _loadAssignedRoute,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Refresh', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ),
          ],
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
        else if (route == null || stops.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: GmuColors.slate200),
            ),
            child: Row(
              children: [
                Icon(
                  _routeDeactivated ? Icons.pause_circle_outline : Icons.info_outline,
                  color: _routeDeactivated ? GmuColors.rose600 : GmuColors.slate400,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _routeDeactivated
                        ? 'Your assigned bus route is currently deactivated by the Administrator.'
                        : 'No route assigned to your bus yet. Contact Administrator in Fleet Management.',
                    style: TextStyle(
                      color: _routeDeactivated ? GmuColors.rose700 : GmuColors.slate500,
                      fontWeight: _routeDeactivated ? FontWeight.w600 : FontWeight.normal,
                      fontSize: 13.5,
                    ),
                  ),
                ),
              ],
            ),
          )
        else ...[
          // Route Metadata Banner
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [GmuColors.maroon, GmuColors.maroonDeep]),
              borderRadius: BorderRadius.circular(14),
              boxShadow: const [BoxShadow(color: Color(0x18000000), blurRadius: 12, offset: Offset(0, 4))],
            ),
            child: Wrap(
              spacing: 16,
              runSpacing: 12,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      route['route_name']?.toString() ?? '',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        fontFamily: 'serif',
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Bus: ${route['bus_number']} (${route['registration_number']}) • ${route['start_stop'] ?? ''} → ${route['end_stop'] ?? ''}',
                      style: const TextStyle(fontSize: 12.5, color: Color(0xFFFDE68A), fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: GmuColors.gold.withValues(alpha: 0.45)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'TOTAL STOPS',
                        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: GmuColors.gold, letterSpacing: 0.6),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${stops.length} Stops',
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Vertical Timeline Container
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
                  'COMPLETE ROUTE TIMELINE',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: GmuColors.slate500,
                    letterSpacing: 0.7,
                  ),
                ),
                const SizedBox(height: 16),
                for (var i = 0; i < stops.length; i++)
                  _buildTimelineStopRow(stops[i], isFirst: i == 0, isLast: i == stops.length - 1),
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
    final stopName = stop['stop_name']?.toString() ?? '';
    final arrival = stop['scheduled_arrival']?.toString() ?? '';
    final order = stop['stop_order']?.toString() ?? '';
    final isPickup = !isFirst && !isLast;

    Color nodeFill = Colors.white;
    Color nodeBorder = GmuColors.maroon;
    Widget nodeInner;

    if (isFirst) {
      nodeFill = GmuColors.emerald600;
      nodeBorder = GmuColors.emerald200;
      nodeInner = const Icon(Icons.play_arrow_rounded, size: 16, color: Colors.white);
    } else if (isLast) {
      nodeFill = GmuColors.maroon;
      nodeBorder = GmuColors.rose200;
      nodeInner = const Icon(Icons.flag_rounded, size: 15, color: GmuColors.gold);
    } else {
      nodeFill = GmuColors.amber50;
      nodeBorder = GmuColors.maroon;
      nodeInner = const Icon(Icons.hail_rounded, size: 15, color: GmuColors.maroon);
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Circular Indicator + Vertical Connecting Line
          SizedBox(
            width: 34,
            child: Column(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: nodeFill,
                    shape: BoxShape.circle,
                    border: Border.all(color: nodeBorder, width: 2.2),
                    boxShadow: isFirst || isLast
                        ? const [BoxShadow(color: Color(0x18000000), blurRadius: 6, offset: Offset(0, 2))]
                        : null,
                  ),
                  child: nodeInner,
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2.5,
                      color: GmuColors.maroon.withValues(alpha: 0.25),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),

          // Stop Details Card
          Expanded(
            child: Container(
              margin: EdgeInsets.only(bottom: isLast ? 0 : 12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: isFirst
                    ? GmuColors.emerald50
                    : (isLast ? GmuColors.maroon.withValues(alpha: 0.04) : GmuColors.amber50.withValues(alpha: 0.45)),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isFirst
                      ? GmuColors.emerald200
                      : (isLast ? GmuColors.maroon.withValues(alpha: 0.3) : GmuColors.amber200),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'Stop $order',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w700,
                                color: GmuColors.slate500,
                              ),
                            ),
                            if (isFirst)
                              _stopTag('STARTING POINT', GmuColors.emerald600, Colors.white)
                            else if (isLast)
                              _stopTag('FINAL DESTINATION', GmuColors.maroon, GmuColors.gold)
                            else if (isPickup)
                              _stopTag('STUDENT PICKUP STOP', GmuColors.maroon.withValues(alpha: 0.12), GmuColors.maroon),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          stopName,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: GmuColors.slate900,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (arrival.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: GmuColors.slate200),
                      ),
                      child: Text(
                        arrival,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'monospace',
                          color: GmuColors.maroon,
                        ),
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

  Widget _stopTag(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(
        text,
        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: fg),
      ),
    );
  }
}
