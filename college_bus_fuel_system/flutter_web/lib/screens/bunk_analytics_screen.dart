import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/api_client.dart';
import '../theme/gmu_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/bar_chart_card.dart';
import '../widgets/full_width_table.dart';
import '../widgets/page_header.dart';
import '../widgets/stat_card.dart';

class BunkAnalyticsScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const BunkAnalyticsScreen({super.key, this.onBack});

  @override
  State<BunkAnalyticsScreen> createState() => _BunkAnalyticsScreenState();
}

class _BunkAnalyticsScreenState extends State<BunkAnalyticsScreen> {
  String _period = 'monthly'; // weekly, monthly, yearly
  int _offset = 0;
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
      final res = await ApiClient.get(
        '/bunk/analytics',
        params: {'period': _period, 'offset': _offset.toString()},
      );
      if (mounted) setState(() => _data = res);
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorMsg = e.message);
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
      final filename = 'GMU_Fuel_Station_${capPeriod}_Report_$ts.pdf';
      final savedPath = await ApiClient.downloadBunkPdfReport(
        period: _period,
        offset: _offset,
        downloadFilename: filename,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              savedPath != null ? 'PDF saved to $savedPath' : 'Downloaded $filename',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('PDF download error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _downloadingPdf = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = (_data?['summary'] as Map<String, dynamic>?) ?? {};
    final rawSeries = (_data?['time_series'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    final fuelTypeStats = (_data?['fuel_type_stats'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    final records = (_data?['records'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    final qtyItems = <BarChartItem>[];
    final amtItems = <BarChartItem>[];
    for (final item in rawSeries) {
      final shortL = (item['short_label'] ?? item['label'] ?? '').toString();
      final fullL = (item['label'] ?? item['short_label'] ?? '').toString();
      final qty = double.tryParse((item['quantity'] ?? 0).toString()) ?? 0.0;
      final amt = double.tryParse((item['amount'] ?? 0).toString()) ?? 0.0;
      qtyItems.add(BarChartItem(shortLabel: shortL, fullLabel: fullL, value: qty));
      amtItems.add(BarChartItem(shortLabel: shortL, fullLabel: fullL, value: amt));
    }

    final driversServed = int.tryParse((summary['total_drivers_served'] ?? 0).toString()) ?? 0;
    final ticketsScanned = int.tryParse((summary['total_tickets_scanned'] ?? 0).toString()) ?? 0;
    final totalQty = num.tryParse((summary['total_fuel_quantity'] ?? 0).toString()) ?? 0;
    final totalAmt = num.tryParse((summary['total_fuel_amount'] ?? 0).toString()) ?? 0;
    final avgQty = num.tryParse((summary['average_quantity'] ?? 0).toString()) ?? 0;
    final avgRate = num.tryParse((summary['average_rate'] ?? 0).toString()) ?? 0;
    final busesFueled = int.tryParse((summary['buses_fueled'] ?? 0).toString()) ?? 0;
    final dispensedCount = int.tryParse((summary['dispensed_count'] ?? 0).toString()) ?? 0;
    final scannedOnlyCount = int.tryParse((summary['scanned_only_count'] ?? 0).toString()) ?? 0;

    final isWide = MediaQuery.of(context).size.width >= 900;
    final chartTitle = _data?['chart_title']?.toString() ?? 'Fuel Consumption & Amount';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Analytics & Reports',
          subtitle: 'Real-time Fuel Station dispensing analytics, fuel type breakdown, and PDF reports',
          onBack: widget.onBack,
          leadingIcon: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: GmuColors.maroon, borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.bar_chart_outlined, color: GmuColors.goldMuted, size: 22),
          ),
          actions: [
            OutlinedButton.icon(
              onPressed: _loading ? null : _fetchAnalytics,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Refresh', style: TextStyle(fontSize: 12)),
            ),
            ElevatedButton.icon(
              onPressed: _downloadingPdf ? null : _downloadPdf,
              style: ElevatedButton.styleFrom(backgroundColor: GmuColors.maroon, foregroundColor: Colors.white),
              icon: const Icon(Icons.picture_as_pdf, size: 17, color: GmuColors.gold),
              label: Text(
                _downloadingPdf ? 'Generating PDF...' : 'Download PDF',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Report Period Filter Bar
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: GmuColors.slate200)),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _periodTab('weekly', 'Weekly Reports'),
                  _periodTab('monthly', 'Monthly Reports'),
                  _periodTab('yearly', 'Yearly Reports'),
                ],
              ),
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
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(color: GmuColors.slate50, borderRadius: BorderRadius.circular(8), border: Border.all(color: GmuColors.slate200)),
                    child: Text(
                      _data?['range_label']?.toString() ?? 'Loading...',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: GmuColors.maroon),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: _offset >= 0
                        ? null
                        : () {
                            setState(() => _offset += 1);
                            _fetchAnalytics();
                          },
                    icon: const Icon(Icons.chevron_right),
                    style: IconButton.styleFrom(side: const BorderSide(color: GmuColors.slate200)),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (_errorMsg.isNotEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: GmuColors.rose50, borderRadius: BorderRadius.circular(12), border: Border.all(color: GmuColors.rose200)),
            child: Text(_errorMsg, style: const TextStyle(color: GmuColors.rose700, fontWeight: FontWeight.w600)),
          ),

        if (_loading)
          const SizedBox(height: 260, child: Center(child: CircularProgressIndicator(color: GmuColors.maroon)))
        else ...[
          // Primary 4 KPI StatCards
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 820 ? 4 : 2;
              const gap = 12.0;
              final w = (constraints.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  SizedBox(width: w, child: StatCard(title: 'Drivers Served', value: '$driversServed Drivers', subtitle: '$busesFueled distinct buses fueled', icon: Icons.people_outline, color: 'blue')),
                  SizedBox(width: w, child: StatCard(title: 'Fuel Tickets Scanned', value: '$ticketsScanned Tickets', subtitle: '$dispensedCount dispensed • $scannedOnlyCount scanned', icon: Icons.qr_code_scanner, color: 'indigo')),
                  SizedBox(width: w, child: StatCard(title: 'Total Fuel Quantity', value: '${IstFormatter.formatNumber(totalQty, decimals: 2)} L', subtitle: 'Avg ${avgQty.toStringAsFixed(1)} L / ticket', icon: Icons.local_gas_station, color: 'emerald')),
                  SizedBox(width: w, child: StatCard(title: 'Total Fuel Amount', value: IstFormatter.formatInr(totalAmt, decimals: 2), subtitle: 'Avg ₹${avgRate.toStringAsFixed(2)} / L', icon: Icons.currency_rupee, color: 'amber')),
                ],
              );
            },
          ),
          const SizedBox(height: 18),

          // Visualizations (Bar Charts)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              chartTitle.toUpperCase(),
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: GmuColors.slate500, letterSpacing: 0.6),
            ),
          ),
          if (isWide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: GmuBarChartCard(
                    title: 'Fuel Consumption (Litres)',
                    badgeText: '${_period.toUpperCase()} VOLUME',
                    barColor: GmuColors.maroon,
                    items: qtyItems,
                    yAxisFormatter: (v) => '${v.toStringAsFixed(0)} L',
                    tooltipFormatter: (v) => '${v.toStringAsFixed(2)} L',
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: GmuBarChartCard(
                    title: 'Fuel Amount (₹)',
                    badgeText: '${_period.toUpperCase()} AMOUNT',
                    barColor: GmuColors.amber800,
                    items: amtItems,
                    yAxisFormatter: (v) => '₹${v >= 1000 ? '${(v / 1000).toStringAsFixed(1)}k' : v.toStringAsFixed(0)}',
                    tooltipFormatter: (v) => IstFormatter.formatInr(v, decimals: 2),
                  ),
                ),
              ],
            )
          else
            Column(
              children: [
                GmuBarChartCard(
                  title: 'Fuel Consumption (Litres)',
                  badgeText: '${_period.toUpperCase()} VOLUME',
                  barColor: GmuColors.maroon,
                  items: qtyItems,
                  yAxisFormatter: (v) => '${v.toStringAsFixed(0)} L',
                  tooltipFormatter: (v) => '${v.toStringAsFixed(2)} L',
                ),
                const SizedBox(height: 14),
                GmuBarChartCard(
                  title: 'Fuel Amount (₹)',
                  badgeText: '${_period.toUpperCase()} AMOUNT',
                  barColor: GmuColors.amber800,
                  items: amtItems,
                  yAxisFormatter: (v) => '₹${v >= 1000 ? '${(v / 1000).toStringAsFixed(1)}k' : v.toStringAsFixed(0)}',
                  tooltipFormatter: (v) => IstFormatter.formatInr(v, decimals: 2),
                ),
              ],
            ),
          const SizedBox(height: 18),

          // Consumption Stats & Fuel Type-wise Breakdown
          if (isWide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _buildConsumptionStatsCard(avgQty, avgRate, busesFueled, dispensedCount, scannedOnlyCount)),
                const SizedBox(width: 14),
                Expanded(child: _buildFuelTypeStatsCard(fuelTypeStats)),
              ],
            )
          else
            Column(
              children: [
                _buildConsumptionStatsCard(avgQty, avgRate, busesFueled, dispensedCount, scannedOnlyCount),
                const SizedBox(height: 14),
                _buildFuelTypeStatsCard(fuelTypeStats),
              ],
            ),
          const SizedBox(height: 18),

          // Period Records Summary Table
          Container(
            width: double.infinity,
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: GmuColors.slate200)),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Period Scanned Bills (${_data?['range_label'] ?? ''})', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                      Text('${records.length} Bills', style: const TextStyle(fontSize: 12, fontFamily: 'monospace', color: GmuColors.slate400)),
                    ],
                  ),
                ),
                const Divider(height: 1, color: GmuColors.slate200),
                if (records.isEmpty)
                  const Padding(padding: EdgeInsets.all(28), child: Center(child: Text('No scanned fuel bills found in this period.', style: TextStyle(color: GmuColors.slate400))))
                else
                  FullWidthTable(
                    child: DataTable(
                      columns: const [
                        DataColumn(label: Text('DATE & TIME (IST)')),
                        DataColumn(label: Text('TICKET ID')),
                        DataColumn(label: Text('DRIVER')),
                        DataColumn(label: Text('BUS #')),
                        DataColumn(label: Text('FUEL TYPE')),
                        DataColumn(label: Text('QUANTITY'), numeric: true),
                        DataColumn(label: Text('AMOUNT'), numeric: true),
                      ],
                      rows: records.map((r) {
                        final q = num.tryParse(r['fuel_quantity']?.toString() ?? '0') ?? 0;
                        final a = num.tryParse(r['fuel_amount']?.toString() ?? '0') ?? 0;
                        return DataRow(
                          cells: [
                            DataCell(Text(r['scanned_at_ist']?.toString() ?? '', style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: GmuColors.slate500))),
                            DataCell(Text(r['ticket_number']?.toString() ?? '', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, color: GmuColors.maroon))),
                            DataCell(Text('${r['driver_name']} (#${r['driver_id']})')),
                            DataCell(Text(r['bus_number']?.toString() ?? '', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600))),
                            DataCell(Text(r['fuel_type']?.toString() ?? 'DIESEL')),
                            DataCell(Text('${q.toStringAsFixed(2)} L', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, color: GmuColors.emerald700))),
                            DataCell(Text(IstFormatter.formatInr(a, decimals: 2), style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700))),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildConsumptionStatsCard(num avgQty, num avgRate, int busesFueled, int dispensedCount, int scannedOnlyCount) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: GmuColors.slate200)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.analytics_outlined, size: 18, color: GmuColors.maroon),
              SizedBox(width: 8),
              Text('Fuel Consumption Statistics', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: GmuColors.slate900)),
            ],
          ),
          const Divider(height: 22, color: GmuColors.slate100),
          _statRow('Average Fuel per Ticket', '${avgQty.toStringAsFixed(2)} Litres'),
          _statRow('Average Fuel Rate', '₹${avgRate.toStringAsFixed(2)} / Litre'),
          _statRow('Distinct Buses Fueled', '$busesFueled Buses'),
          _statRow('Dispensed Confirmations', '$dispensedCount Completed'),
          _statRow('Scanned / Pending Dispense', '$scannedOnlyCount Tickets'),
        ],
      ),
    );
  }

  Widget _buildFuelTypeStatsCard(List<Map<String, dynamic>> stats) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: GmuColors.slate200)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.pie_chart_outline, size: 18, color: GmuColors.maroon),
              SizedBox(width: 8),
              Text('Fuel Type-wise Statistics', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: GmuColors.slate900)),
            ],
          ),
          const Divider(height: 22, color: GmuColors.slate100),
          if (stats.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Text('No fuel type data available for this period.', style: TextStyle(fontSize: 12.5, color: GmuColors.slate400)),
            )
          else
            ...stats.map((ft) {
              final typeName = ft['fuel_type']?.toString() ?? 'DIESEL';
              final cnt = ft['tickets_count'] ?? 0;
              final qty = num.tryParse(ft['total_quantity']?.toString() ?? '0') ?? 0;
              final amt = num.tryParse(ft['total_amount']?.toString() ?? '0') ?? 0;
              final share = (double.tryParse(ft['share_percent']?.toString() ?? '0') ?? 0.0).clamp(0.0, 100.0);
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('$typeName ($cnt Tickets)', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: GmuColors.slate800)),
                        Text(
                          '${qty.toStringAsFixed(1)} L • ${IstFormatter.formatInr(amt, decimals: 0)} (${share.toStringAsFixed(1)}%)',
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5, fontWeight: FontWeight.w700, color: GmuColors.maroon),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: share / 100.0,
                        minHeight: 8,
                        backgroundColor: GmuColors.slate100,
                        valueColor: AlwaysStoppedAnimation<Color>(typeName == 'PETROL' ? GmuColors.amber800 : GmuColors.maroon),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _statRow(String label, String val) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12.5, color: GmuColors.slate500)),
          Text(val, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, fontFamily: 'monospace', color: GmuColors.slate900)),
        ],
      ),
    );
  }

  Widget _periodTab(String p, String label) {
    final active = _period == p;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () {
        setState(() {
          _period = p;
          _offset = 0;
        });
        _fetchAnalytics();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? GmuColors.maroon : GmuColors.slate100,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: active ? GmuColors.gold : GmuColors.slate600),
        ),
      ),
    );
  }
}
