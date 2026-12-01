import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../utils/date_utils.dart';

class PdfReportService {
  static String _fmtNum(num value, {int decimals = 2}) {
    final fixed = value.toStringAsFixed(decimals);
    final parts = fixed.split('.');
    final intPart = parts[0];
    final neg = intPart.startsWith('-');
    final digits = neg ? intPart.substring(1) : intPart;

    String grouped;
    if (digits.length <= 3) {
      grouped = digits;
    } else {
      final last3 = digits.substring(digits.length - 3);
      final rest = digits.substring(0, digits.length - 3);
      final buf = StringBuffer();
      for (var i = 0; i < rest.length; i++) {
        buf.write(rest[i]);
        final rem = rest.length - 1 - i;
        if (rem > 0 && rem % 2 == 0) {
          buf.write(',');
        }
      }
      grouped = '${buf.toString()},$last3';
    }
    final sign = neg ? '-' : '';
    return decimals > 0 ? '$sign$grouped.${parts[1]}' : '$sign$grouped';
  }

  /// Generates a clean, formatted institutional PDF fuel audit report.
  static Future<Uint8List> generateFuelReportPdf({
    required String periodLabel,
    required String filePeriod,
    required List<Map<String, dynamic>> records,
    required Map<String, dynamic> summary,
    required String generatedBy,
  }) async {
    final pdf = pw.Document();

    final nowIst = IstDateUtils.nowIst();
    final generatedTimestamp =
        '${IstDateUtils.formatIstDate(nowIst)} ${IstDateUtils.formatIstTime(nowIst, withSeconds: true)} IST';

    final maroon = PdfColor.fromHex('#541019');
    final slateDark = PdfColor.fromHex('#0F172A');
    final slateText = PdfColor.fromHex('#1E293B');
    final slateMuted = PdfColor.fromHex('#475569');
    final slateLight = PdfColor.fromHex('#64748B');
    final borderGrey = PdfColor.fromHex('#CBD5E1');
    final rowAlt = PdfColor.fromHex('#F8FAFC');

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter.landscape,
        margin: const pw.EdgeInsets.fromLTRB(28, 24, 28, 28),
        header: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'GM UNIVERSITY',
                        style: pw.TextStyle(
                          fontSize: 16,
                          fontWeight: pw.FontWeight.bold,
                          color: maroon,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'Department of Transportation & Fleet Management • Official Bus Fuel Audit Report',
                        style: pw.TextStyle(fontSize: 9.5, color: slateMuted),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'Authorized Petrol Bunk: IOC DEALERS, DSS FUEL SOUK',
                        style: pw.TextStyle(fontSize: 8.5, color: slateLight),
                      ),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: pw.BoxDecoration(
                          color: maroon,
                          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                        ),
                        child: pw.Text(
                          periodLabel.toUpperCase(),
                          style: pw.TextStyle(
                            fontSize: 8.5,
                            color: PdfColors.white,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        'Generated: $generatedTimestamp',
                        style: pw.TextStyle(fontSize: 8, color: slateMuted),
                      ),
                      pw.Text(
                        'Reviewer: $generatedBy',
                        style: pw.TextStyle(fontSize: 8, color: slateMuted),
                      ),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 8),
              pw.Divider(thickness: 1.2, color: maroon),
              pw.SizedBox(height: 8),
            ],
          );
        },
        footer: (pw.Context context) {
          return pw.Column(
            children: [
              pw.Divider(thickness: 0.5, color: borderGrey),
              pw.SizedBox(height: 4),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'GM University • College Bus Fuel Management System • Institutional Audit Record',
                    style: pw.TextStyle(fontSize: 8, color: slateLight),
                  ),
                  pw.Text(
                    'Page ${context.pageNumber} of ${context.pagesCount}',
                    style: pw.TextStyle(fontSize: 8, color: slateLight, fontWeight: pw.FontWeight.bold),
                  ),
                ],
              ),
            ],
          );
        },
        build: (pw.Context context) {
          final totalSpend = (summary['total_spend'] as num?)?.toDouble() ?? 0.0;
          final totalLitres = (summary['total_litres'] as num?)?.toDouble() ?? 0.0;
          final approvedSpend = (summary['approved_spend'] as num?)?.toDouble() ?? 0.0;
          final approvedLitres = (summary['approved_litres'] as num?)?.toDouble() ?? 0.0;
          final avgRate = (summary['average_rate'] as num?)?.toDouble() ?? 0.0;
          final count = (summary['total_records'] as num?)?.toInt() ?? records.length;
          final approvedCount = (summary['approved_count'] as num?)?.toInt() ?? 0;
          final pendingCount = (summary['pending_count'] as num?)?.toInt() ?? 0;
          final busesCount = (summary['buses_count'] as num?)?.toInt() ?? 0;
          final busSummary = (summary['bus_summary'] as List?)?.cast<Map<String, dynamic>>() ?? [];

          pw.Widget metricCard(String title, String val, String subtitle, PdfColor bg) {
            return pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: pw.BoxDecoration(
                color: bg,
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(5)),
                border: pw.Border.all(color: borderGrey, width: 0.7),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(title, style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold, color: slateLight)),
                  pw.SizedBox(height: 3),
                  pw.Text(val, style: pw.TextStyle(fontSize: 11.5, fontWeight: pw.FontWeight.bold, color: slateDark)),
                  pw.SizedBox(height: 2),
                  pw.Text(subtitle, style: pw.TextStyle(fontSize: 7, color: slateMuted)),
                ],
              ),
            );
          }

          final summaryRow = pw.Row(
            children: [
              pw.Expanded(child: metricCard('APPROVED DIESEL SPEND', 'Rs. ${_fmtNum(approvedSpend)}', '$approvedCount approved bills', PdfColor.fromHex('#F0FDF4'))),
              pw.SizedBox(width: 8),
              pw.Expanded(child: metricCard('APPROVED VOLUME', '${_fmtNum(approvedLitres, decimals: 1)} L', 'Verified diesel issued', PdfColor.fromHex('#F0FDF4'))),
              pw.SizedBox(width: 8),
              pw.Expanded(child: metricCard('TOTAL SUBMISSIONS', '$count bills', '$pendingCount pending review', rowAlt)),
              pw.SizedBox(width: 8),
              pw.Expanded(child: metricCard('GROSS BILLED / AVG RATE', 'Rs. ${_fmtNum(totalSpend)}', 'Avg Rs. ${avgRate.toStringAsFixed(2)}/L (${_fmtNum(totalLitres, decimals: 1)} L)', rowAlt)),
              pw.SizedBox(width: 8),
              pw.Expanded(child: metricCard('ACTIVE BUSES', '$busesCount buses', 'Served in this period', rowAlt)),
            ],
          );

          final widgets = <pw.Widget>[
            summaryRow,
            pw.SizedBox(height: 14),
          ];

          if (busSummary.isNotEmpty) {
            widgets.addAll([
              pw.Text(
                'Bus Fleet Consumption Summary',
                style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: slateText),
              ),
              pw.SizedBox(height: 5),
              pw.TableHelper.fromTextArray(
                headers: ['Bus Label', 'Registration #', 'Logs Count', 'Total Fuel (L)', 'Total Spend (Rs.)'],
                data: busSummary.map((b) {
                  return [
                    b['bus_number']?.toString() ?? '-',
                    (b['registration_number']?.toString().isNotEmpty == true) ? b['registration_number'].toString() : '-',
                    '${b['logs'] ?? 0}',
                    '${_fmtNum((b['litres'] as num?) ?? 0, decimals: 2)} L',
                    'Rs. ${_fmtNum((b['spend'] as num?) ?? 0)}',
                  ];
                }).toList(),
                columnWidths: {
                  0: const pw.FlexColumnWidth(1.2),
                  1: const pw.FlexColumnWidth(1.6),
                  2: const pw.FlexColumnWidth(0.9),
                  3: const pw.FlexColumnWidth(1.2),
                  4: const pw.FlexColumnWidth(1.4),
                },
                border: pw.TableBorder.all(color: borderGrey, width: 0.5),
                headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                headerDecoration: pw.BoxDecoration(color: maroon),
                headerHeight: 22,
                cellHeight: 20,
                cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                cellStyle: pw.TextStyle(fontSize: 8, color: slateText),
                oddRowDecoration: pw.BoxDecoration(color: rowAlt),
                headerAlignments: {
                  0: pw.Alignment.centerLeft,
                  1: pw.Alignment.centerLeft,
                  2: pw.Alignment.centerRight,
                  3: pw.Alignment.centerRight,
                  4: pw.Alignment.centerRight,
                },
                cellAlignments: {
                  0: pw.Alignment.centerLeft,
                  1: pw.Alignment.centerLeft,
                  2: pw.Alignment.centerRight,
                  3: pw.Alignment.centerRight,
                  4: pw.Alignment.centerRight,
                },
              ),
              pw.SizedBox(height: 14),
            ]);
          }

          widgets.add(
            pw.Text(
              'Detailed Fuel Transaction Log',
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: slateText),
            ),
          );
          widgets.add(pw.SizedBox(height: 5));

          if (records.isEmpty) {
            widgets.add(
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(18),
                decoration: pw.BoxDecoration(
                  color: rowAlt,
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(5)),
                  border: pw.Border.all(color: borderGrey, width: 0.6),
                ),
                child: pw.Center(
                  child: pw.Text(
                    'No fuel transactions were recorded for the selected reporting period ($periodLabel).',
                    style: pw.TextStyle(fontSize: 9, color: slateMuted),
                  ),
                ),
              ),
            );
          } else {
            final tableHeaders = [
              'Date (IST)',
              'Ref Code',
              'Bus #',
              'Driver',
              'Fuel',
              'Litres',
              'Rate',
              'Total Cost',
              'Odometer',
              'Station',
              'Status',
            ];

            final tableRows = records.map((r) {
              final dateStr = IstDateUtils.formatIstDate(r['bill_date']);
              final ref = r['reference_code']?.toString() ?? '-';
              final bus = r['bus_number']?.toString() ?? '-';
              final driver = r['driver_name']?.toString() ?? '-';
              final fuelType = r['fuel_type']?.toString() ?? 'DIESEL';
              final litres = (double.tryParse(r['fuel_litres']?.toString() ?? '0') ?? 0).toStringAsFixed(2);
              final rate = (double.tryParse(r['rate_per_litre']?.toString() ?? '0') ?? 0).toStringAsFixed(2);
              final total = _fmtNum(double.tryParse(r['total_cost']?.toString() ?? '0') ?? 0);
              final odo = _fmtNum(double.tryParse(r['odometer_reading']?.toString() ?? '0') ?? 0, decimals: 0);
              final station = r['fuel_station_name']?.toString() ?? '-';
              final status = r['status']?.toString() ?? 'PENDING';

              return [
                dateStr,
                ref,
                bus,
                driver,
                fuelType,
                '$litres L',
                'Rs. $rate',
                'Rs. $total',
                '$odo km',
                station.length > 22 ? '${station.substring(0, 20)}...' : station,
                status,
              ];
            }).toList();

            widgets.add(
              pw.TableHelper.fromTextArray(
                headers: tableHeaders,
                data: tableRows,
                columnWidths: {
                  0: const pw.FlexColumnWidth(1.0),
                  1: const pw.FlexColumnWidth(1.15),
                  2: const pw.FlexColumnWidth(0.75),
                  3: const pw.FlexColumnWidth(1.15),
                  4: const pw.FlexColumnWidth(0.65),
                  5: const pw.FlexColumnWidth(0.8),
                  6: const pw.FlexColumnWidth(0.8),
                  7: const pw.FlexColumnWidth(1.0),
                  8: const pw.FlexColumnWidth(0.9),
                  9: const pw.FlexColumnWidth(1.5),
                  10: const pw.FlexColumnWidth(0.95),
                },
                border: pw.TableBorder.all(color: borderGrey, width: 0.5),
                headerStyle: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                headerDecoration: pw.BoxDecoration(color: slateDark),
                headerHeight: 22,
                cellHeight: 20,
                cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                cellStyle: pw.TextStyle(fontSize: 7, color: slateText),
                oddRowDecoration: pw.BoxDecoration(color: rowAlt),
                headerAlignments: {
                  0: pw.Alignment.centerLeft,
                  1: pw.Alignment.centerLeft,
                  2: pw.Alignment.centerLeft,
                  3: pw.Alignment.centerLeft,
                  4: pw.Alignment.center,
                  5: pw.Alignment.centerRight,
                  6: pw.Alignment.centerRight,
                  7: pw.Alignment.centerRight,
                  8: pw.Alignment.centerRight,
                  9: pw.Alignment.centerLeft,
                  10: pw.Alignment.center,
                },
                cellAlignments: {
                  0: pw.Alignment.centerLeft,
                  1: pw.Alignment.centerLeft,
                  2: pw.Alignment.centerLeft,
                  3: pw.Alignment.centerLeft,
                  4: pw.Alignment.center,
                  5: pw.Alignment.centerRight,
                  6: pw.Alignment.centerRight,
                  7: pw.Alignment.centerRight,
                  8: pw.Alignment.centerRight,
                  9: pw.Alignment.centerLeft,
                  10: pw.Alignment.center,
                },
              ),
            );
          }

          return widgets;
        },
      ),
    );

    return await pdf.save();
  }
}
