import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../theme/gmu_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/stat_card.dart';
import 'analytics_reports_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  Map<String, dynamic>? _overview;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ApiClient.get('/analytics/overview');
      if (mounted) setState(() => _overview = res);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const SizedBox(
        height: 260,
        child: Center(child: CircularProgressIndicator(color: GmuColors.maroon)),
      );
    }

    final statusDist = (_overview?['status_distribution'] as Map<String, dynamic>?) ?? {};
    final monthLabel = _overview?['current_month_label']?.toString() ?? 'Current Month';
    final spend = num.tryParse(_overview?['current_month_diesel_spend']?.toString() ?? '0') ?? 0;
    final litres = num.tryParse(_overview?['current_month_diesel_litres']?.toString() ?? '0') ?? 0;
    final isWide = MediaQuery.of(context).size.width >= 640;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Institutional Diesel Fleet Overview',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, fontFamily: 'serif', color: GmuColors.slate900),
        ),
        const SizedBox(height: 4),
        const Text(
          'Current month approved Diesel expenditure and consumption across all college buses',
          style: TextStyle(fontSize: 12.5, color: GmuColors.slate500),
        ),
        const SizedBox(height: 20),

        // KPI Cards
        if (isWide)
          Row(
            children: [
              Expanded(
                child: StatCard(
                  title: 'Diesel Spend',
                  value: IstFormatter.formatInr(spend, decimals: 2),
                  subtitle: 'Approved Diesel • $monthLabel',
                  icon: Icons.currency_rupee,
                  color: 'blue',
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: StatCard(
                  title: 'Diesel Consumed',
                  value: '${IstFormatter.formatNumber(litres, decimals: 2)} L',
                  subtitle: 'Approved Volume • $monthLabel',
                  icon: Icons.local_gas_station,
                  color: 'emerald',
                ),
              ),
            ],
          )
        else ...[
          StatCard(
            title: 'Diesel Spend',
            value: IstFormatter.formatInr(spend, decimals: 2),
            subtitle: 'Approved Diesel • $monthLabel',
            icon: Icons.currency_rupee,
            color: 'blue',
          ),
          const SizedBox(height: 12),
          StatCard(
            title: 'Diesel Consumed',
            value: '${IstFormatter.formatNumber(litres, decimals: 2)} L',
            subtitle: 'Approved Volume • $monthLabel',
            icon: Icons.local_gas_station,
            color: 'emerald',
          ),
        ],

        const SizedBox(height: 20),

        // Bill Review Status Distribution
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: GmuColors.slate200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  const leftCol = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Bill Review Status Distribution', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: GmuColors.slate900)),
                      SizedBox(height: 2),
                      Text('Mutual status breakdown of all submitted institution fuel records', style: TextStyle(fontSize: 12, color: GmuColors.slate500)),
                    ],
                  );
                  final stationChip = Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: GmuColors.slate50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: GmuColors.slate200),
                    ),
                    child: const Text(
                      'Authorized Station: IOC DEALERS, DSS FUEL SOUK',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: GmuColors.slate700),
                    ),
                  );
                  if (constraints.maxWidth >= 640) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Expanded(child: leftCol),
                        const SizedBox(width: 12),
                        stationChip,
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      leftCol,
                      const SizedBox(height: 8),
                      stationChip,
                    ],
                  );
                },
              ),
              const SizedBox(height: 14),
              const Divider(height: 1, color: GmuColors.slate100),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 680 ? 4 : 2;
                  const gap = 12.0;
                  final cardWidth = (constraints.maxWidth - gap * (cols - 1)) / cols;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      _distTile(cardWidth, 'Approved', statusDist['APPROVED'], GmuColors.emerald50, GmuColors.emerald200, GmuColors.emerald800, GmuColors.emerald950, GmuColors.emerald700),
                      _distTile(cardWidth, 'Pending Review', statusDist['PENDING'], GmuColors.amber50, GmuColors.amber200, GmuColors.amber800, GmuColors.amber950, GmuColors.amber800),
                      _distTile(cardWidth, 'Rejected', statusDist['REJECTED'], GmuColors.rose50, GmuColors.rose200, GmuColors.rose800, GmuColors.rose950, GmuColors.rose700),
                      _distTile(cardWidth, 'Correction Needed', statusDist['CORRECTION_REQUIRED'], GmuColors.blue50, GmuColors.blue200, GmuColors.blue800, GmuColors.blue950, GmuColors.blue700),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Divider(color: GmuColors.slate200),
        const SizedBox(height: 20),

        // Full Analytics & Reports embedded directly on Main Dashboard
        const AnalyticsReportsScreen(embedded: true),
      ],
    );
  }

  Widget _distTile(double width, String title, dynamic data, Color bg, Color border, Color labelFg, Color countFg, Color subFg) {
    final map = data is Map<String, dynamic> ? data : <String, dynamic>{};
    final count = int.tryParse(map['count']?.toString() ?? '0') ?? 0;
    final cost = num.tryParse((map['total_cost'] ?? map['spend'] ?? 0).toString()) ?? 0;

    return Container(
      width: width,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title.toUpperCase(), style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: labelFg, letterSpacing: 0.5)),
          const SizedBox(height: 6),
          Text('$count bills', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, fontFamily: 'monospace', color: countFg)),
          const SizedBox(height: 2),
          Text(IstFormatter.formatInr(cost), style: TextStyle(fontSize: 12, color: subFg)),
        ],
      ),
    );
  }
}
