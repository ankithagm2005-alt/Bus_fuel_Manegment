import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/api_client.dart';
import '../theme/gmu_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/bar_chart_card.dart';
import '../widgets/full_width_table.dart';
import '../widgets/page_header.dart';
import '../widgets/stat_card.dart';

class AnalyticsReportsScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final bool embedded;

  const AnalyticsReportsScreen({super.key, this.onBack, this.embedded = false});

  @override
  State<AnalyticsReportsScreen> createState() => _AnalyticsReportsScreenState();
}

class _AnalyticsReportsScreenState extends State<AnalyticsReportsScreen> {
  String _period = 'monthly'; // weekly, monthly, yearly, custom
  int _offset = 0;
  String _customStart = '';
  String _customEnd = '';
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _downloadingPdf = false;
  String _errorMsg = '';

  @override
  void initState() {
    super.initState();
    _fetchAnalytics();
  }

  Future<void> _fetchAnalytics() async {
    setState(() {
      _loading = true;
      _errorMsg = '';
    });
    try {
      final params = (_period == 'custom' && _customStart.isNotEmpty && _customEnd.isNotEmpty)
          ? {'period': 'monthly', 'start_date': _customStart, 'end_date': _customEnd}
          : {'period': _period, 'offset': _offset.toString()};
      final res = await ApiClient.get('/analytics/periodic-report', params: params);
      if (mounted) setState(() => _data = res);
    } catch (e) {
      if (mounted) setState(() => _errorMsg = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _downloadPdf() async {
    setState(() => _downloadingPdf = true);
    try {
      final capPeriod = _period[0].toUpperCase() + _period.substring(1);
      final ts = DateFormat('dd-MMM-yyyy').format(DateTime.now());
      await ApiClient.downloadPdfReport(
        period: _period,
        offset: _offset,
        startDate: _period == 'custom' ? _customStart : null,
        endDate: _period == 'custom' ? _customEnd : null,
        downloadFilename: 'GMU_Fuel_Report_${capPeriod}_$ts.pdf',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('PDF download error: $e')));
      }
    } finally {
      if (mounted) setState(() => _downloadingPdf = false);
    }
  }

  Future<void> _pickDate(bool isStart) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (picked == null) return;
    final formatted = DateFormat('yyyy-MM-dd').format(picked);
    setState(() {
      if (isStart) {
        _customStart = formatted;
      } else {
        _customEnd = formatted;
      }
    });
    if (_customStart.isNotEmpty && _customEnd.isNotEmpty) {
      _fetchAnalytics();
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = (_data?['summary'] as Map<String, dynamic>?) ?? {};
    final rawSeries = (_data?['time_series'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    final busList = (_data?['bus_wise'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    final spendItems = <BarChartItem>[];
    final litreItems = <BarChartItem>[];
    for (final item in rawSeries) {
      final shortL = (item['short_label'] ?? item['label'] ?? item['date'] ?? '').toString();
      final fullL = (item['label'] ?? item['short_label'] ?? item['date'] ?? '').toString();
      final spend = double.tryParse((item['spend'] ?? item['total_cost'] ?? item['approved_cost'] ?? 0).toString()) ?? 0;
      final litres = double.tryParse((item['litres'] ?? item['fuel_litres'] ?? item['approved_litres'] ?? 0).toString()) ?? 0;
      spendItems.add(BarChartItem(shortLabel: shortL, fullLabel: fullL, value: spend));
      litreItems.add(BarChartItem(shortLabel: shortL, fullLabel: fullL, value: litres));
    }

    final totalExp = num.tryParse((summary['total_expenditure'] ?? summary['total_spend_all'] ?? 0).toString()) ?? 0;
    final totalFuel = num.tryParse((summary['total_fuel_issued'] ?? summary['total_fuel_consumption'] ?? 0).toString()) ?? 0;
    final busesServed = int.tryParse((summary['buses_served'] ?? 0).toString()) ?? 0;
    final totalReqs = int.tryParse((summary['total_requests'] ?? 0).toString()) ?? 0;
    final avgRate = num.tryParse((summary['average_rate'] ?? 0).toString()) ?? 0;
    final isWide = MediaQuery.of(context).size.width >= 900;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Analytics & Fuel Reports',
          subtitle: 'Fuel consumption trends, institutional expenditure, and bus fleet performance',
          onBack: widget.embedded ? null : widget.onBack,
          actions: [
            OutlinedButton.icon(onPressed: _loading ? null : _fetchAnalytics, icon: const Icon(Icons.refresh, size: 16), label: const Text('Refresh', style: TextStyle(fontSize: 12))),
            ElevatedButton.icon(
              onPressed: _downloadingPdf ? null : _downloadPdf,
              style: ElevatedButton.styleFrom(backgroundColor: GmuColors.maroon, foregroundColor: Colors.white),
              icon: const Icon(Icons.picture_as_pdf, size: 17, color: GmuColors.gold),
              label: Text(_downloadingPdf ? 'Generating PDF...' : 'Download PDF Report', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Period Selector Bar
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: GmuColors.slate200)),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(color: GmuColors.slate100, borderRadius: BorderRadius.circular(8)),
                child: Wrap(
                  spacing: 4,
                  children: [
                    for (final tab in [('weekly', 'Weekly'), ('monthly', 'Monthly'), ('yearly', 'Yearly'), ('custom', 'Custom Range')])
                      InkWell(
                        onTap: () {
                          setState(() {
                            _period = tab.$1;
                            _offset = 0;
                          });
                          if (tab.$1 != 'custom' || (_customStart.isNotEmpty && _customEnd.isNotEmpty)) {
                            _fetchAnalytics();
                          }
                        },
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: _period == tab.$1 ? GmuColors.maroon : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            tab.$2,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _period == tab.$1 ? GmuColors.gold : GmuColors.slate600),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (_period == 'custom')
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _pickDate(true),
                      icon: const Icon(Icons.date_range, size: 15),
                      label: Text(_customStart.isEmpty ? 'From Date' : _customStart, style: const TextStyle(fontSize: 12)),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () => _pickDate(false),
                      icon: const Icon(Icons.date_range, size: 15),
                      label: Text(_customEnd.isEmpty ? 'To Date' : _customEnd, style: const TextStyle(fontSize: 12)),
                    ),
                  ],
                )
              else
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      onPressed: () {
                        setState(() => _offset -= 1);
                        _fetchAnalytics();
                      },
                      icon: const Icon(Icons.chevron_left),
                      style: IconButton.styleFrom(side: const BorderSide(color: GmuColors.slate200)),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFDF2F4),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFFAD0D6)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.calendar_today, size: 14, color: GmuColors.maroonHover),
                          const SizedBox(width: 6),
                          Text(_data?['range_label']?.toString() ?? 'Loading range...', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: GmuColors.maroon)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: () {
                        setState(() => _offset += 1);
                        _fetchAnalytics();
                      },
                      icon: const Icon(Icons.chevron_right),
                      style: IconButton.styleFrom(side: const BorderSide(color: GmuColors.slate200)),
                    ),
                    if (_offset != 0) ...[
                      const SizedBox(width: 6),
                      TextButton(
                        onPressed: () {
                          setState(() => _offset = 0);
                          _fetchAnalytics();
                        },
                        child: const Text('Reset', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (_errorMsg.isNotEmpty) ...[
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: GmuColors.rose50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: GmuColors.rose200),
            ),
            child: Row(
              children: [
                const Icon(Icons.error_outline, color: GmuColors.rose700, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Unable to load analytics report: $_errorMsg',
                    style: const TextStyle(color: GmuColors.rose700, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
                TextButton(
                  onPressed: _fetchAnalytics,
                  child: const Text('Retry', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ],

        // 4 Summary Cards
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 820 ? 4 : 2;
            const gap = 12.0;
            final w = (constraints.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                SizedBox(width: w, child: StatCard(title: 'Total Spend', value: IstFormatter.formatInr(totalExp), subtitle: 'Approved fuel spend', icon: Icons.currency_rupee, color: 'rose')),
                SizedBox(width: w, child: StatCard(title: 'Fuel Issued', value: '${IstFormatter.formatNumber(totalFuel, decimals: 1)} L', subtitle: 'Total volume consumed', icon: Icons.local_gas_station, color: 'emerald')),
                SizedBox(width: w, child: StatCard(title: 'Buses Served', value: '$busesServed Buses', subtitle: '$totalReqs fill-up logs', icon: Icons.directions_bus, color: 'blue')),
                SizedBox(width: w, child: StatCard(title: 'Average Rate', value: '${IstFormatter.formatInr(avgRate, decimals: 2)} / L', subtitle: 'Average Diesel price', icon: Icons.trending_up, color: 'amber')),
              ],
            );
          },
        ),
        const SizedBox(height: 18),

        // Charts
        if (_loading)
          const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: GmuColors.maroon)))
        else if (isWide)
          Row(
            children: [
              Expanded(
                child: GmuBarChartCard(
                  title: 'Expenditure Distribution (₹)',
                  badgeText: '$_period Trend',
                  barColor: GmuColors.maroon,
                  items: spendItems,
                  yAxisFormatter: (v) => v >= 1000 ? '₹${(v / 1000).toStringAsFixed(0)}k' : '₹${v.toStringAsFixed(0)}',
                  tooltipFormatter: (v) => IstFormatter.formatInr(v, decimals: 0),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: GmuBarChartCard(
                  title: 'Volume Dispensed (Litres)',
                  badgeText: '$_period Trend',
                  barColor: GmuColors.emerald600,
                  items: litreItems,
                  yAxisFormatter: (v) => '${v.toStringAsFixed(0)}L',
                  tooltipFormatter: (v) => '${v.toStringAsFixed(1)} L',
                ),
              ),
            ],
          )
        else ...[
          GmuBarChartCard(
            title: 'Expenditure Distribution (₹)',
            badgeText: '$_period Trend',
            barColor: GmuColors.maroon,
            items: spendItems,
            yAxisFormatter: (v) => v >= 1000 ? '₹${(v / 1000).toStringAsFixed(0)}k' : '₹${v.toStringAsFixed(0)}',
            tooltipFormatter: (v) => IstFormatter.formatInr(v, decimals: 0),
          ),
          const SizedBox(height: 16),
          GmuBarChartCard(
            title: 'Volume Dispensed (Litres)',
            badgeText: '$_period Trend',
            barColor: GmuColors.emerald600,
            items: litreItems,
            yAxisFormatter: (v) => '${v.toStringAsFixed(0)}L',
            tooltipFormatter: (v) => '${v.toStringAsFixed(1)} L',
          ),
        ],

        const SizedBox(height: 20),

        // Bus Fleet Breakdown Table
        Container(
          width: double.infinity,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: GmuColors.slate200)),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.directions_bus, size: 17, color: GmuColors.maroon),
                        SizedBox(width: 8),
                        Text('BUS FLEET CONSUMPTION BREAKDOWN', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: GmuColors.slate700)),
                      ],
                    ),
                    Text('${busList.length} Active Buses', style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: GmuColors.slate400)),
                  ],
                ),
              ),
              const Divider(height: 1, color: GmuColors.slate100),
              if (busList.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(28),
                  child: Center(child: Text('No fuel entries recorded during this period.', style: TextStyle(color: GmuColors.slate400, fontSize: 12.5))),
                )
              else
                FullWidthTable(
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('BUS LABEL')),
                      DataColumn(label: Text('REGISTRATION #')),
                      DataColumn(label: Text('MODEL')),
                      DataColumn(label: Text('TOTAL FUEL'), numeric: true),
                      DataColumn(label: Text('TOTAL SPEND'), numeric: true),
                      DataColumn(label: Text('LOGS COUNT'), numeric: true),
                      DataColumn(label: Text('AVG ECONOMY'), numeric: true),
                    ],
                    rows: busList.map((b) {
                      final cost = num.tryParse((b['total_cost'] ?? b['approved_cost'] ?? b['total_spend'] ?? 0).toString()) ?? 0;
                      final lit = num.tryParse((b['total_litres'] ?? 0).toString()) ?? 0;
                      return DataRow(
                        cells: [
                          DataCell(Text(b['bus_number']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700))),
                          DataCell(Text(b['registration_number']?.toString() ?? '', style: const TextStyle(fontFamily: 'monospace'))),
                          DataCell(Text(b['model_name']?.toString() ?? 'Heavy Bus')),
                          DataCell(Text('${IstFormatter.formatNumber(lit, decimals: 1)} L', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700))),
                          DataCell(Text(IstFormatter.formatInr(cost, decimals: 2), style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, color: GmuColors.maroon))),
                          DataCell(Text('${b['requests_count'] ?? 0}', style: const TextStyle(fontFamily: 'monospace'))),
                          DataCell(Text(b['average_kmpl'] != null ? '${b['average_kmpl']} km/L' : '—', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, color: GmuColors.emerald800))),
                        ],
                      );
                    }).toList(),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
