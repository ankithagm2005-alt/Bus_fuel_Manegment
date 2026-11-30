import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../utils/date_utils.dart';

class PdfReportService {
  /// Generates a PDF fuel audit report
  static Future<Uint8List> generateFuelReportPdf({
    required String periodLabel,
    required String filePeriod,
    required List<Map<String, dynamic>> records,
    required Map<String, dynamic> summary,
    required String generatedBy,
  }) async {
    final pdf = pw.Document();

    final nowIst = IstDateUtils.nowIst();
    final generatedTimestamp = '${IstDateUtils.formatIstDate(nowIst)} ${IstDateUtils.formatIstTime(nowIst, withSeconds: true)} IST';

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter.landscape,
        margin: const pw.EdgeInsets.all(28),
        header: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'COLLEGE BUS FUEL MANAGEMENT SYSTEM',
                        style: pw.TextStyle(
                          fontSize: 16,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColor.fromHex('#1E293B'),
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'Fuel Audit & Consumption Official Report',
                        style: pw.TextStyle(
                          fontSize: 11,
                          color: PdfColor.fromHex('#475569'),
                        ),
                      ),
                    ],
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: pw.BoxDecoration(
                      color: PdfColor.fromHex('#0F172A'),
                      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                    ),
                    child: pw.Text(
                      periodLabel.toUpperCase(),
                      style: pw.TextStyle(
                        fontSize: 9,
                        color: PdfColors.white,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 6),
              pw.Divider(thickness: 1, color: PdfColor.fromHex('#CBD5E1')),
              pw.SizedBox(height: 8),
            ],
          );
        },
        footer: (pw.Context context) {
          return pw.Column(
            children: [
              pw.Divider(thickness: 0.5, color: PdfColor.fromHex('#CBD5E1')),
              pw.SizedBox(height: 4),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'Generated on $generatedTimestamp | Authorized Actor: $generatedBy',
                    style: pw.TextStyle(fontSize: 8, color: PdfColor.fromHex('#64748B')),
                  ),
                  pw.Text(
                    'Page ${context.pageNumber} of ${context.pagesCount}',
                    style: pw.TextStyle(fontSize: 8, color: PdfColor.fromHex('#64748B')),
                  ),
                ],
              ),
            ],
          );
        },
        build: (pw.Context context) {
          // KPI Metric cards
          final totalSpend = summary['total_spend'] ?? 0.0;
          final totalLitres = summary['total_litres'] ?? 0.0;
          final approvedSpend = summary['approved_spend'] ?? 0.0;
          final approvedLitres = summary['approved_litres'] ?? 0.0;
          final count = summary['total_records'] ?? records.length;
          final busesCount = summary['buses_count'] ?? 0;

          pw.Widget metricCard(String title, String val, String subtitle, PdfColor bg) {
            return pw.Container(
              padding: const pw.EdgeInsets.all(8),
              decoration: pw.BoxDecoration(
                color: bg,
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                border: pw.Border.all(color: PdfColor.fromHex('#E2E8F0')),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(title, style: pw.TextStyle(fontSize: 8, color: PdfColor.fromHex('#64748B'))),
                  pw.SizedBox(height: 2),
                  pw.Text(val, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#0F172A'))),
                  pw.SizedBox(height: 2),
                  pw.Text(subtitle, style: pw.TextStyle(fontSize: 7, color: PdfColor.fromHex('#475569'))),
                ],
              ),
            );
          }

          final summaryRow = pw.Row(
            children: [
              pw.Expanded(child: metricCard('APPROVED DIESEL SPEND', 'Rs. ${approvedSpend.toStringAsFixed(2)}', 'Authorized budget', PdfColor.fromHex('#F0FDF4'))),
              pw.SizedBox(width: 8),
              pw.Expanded(child: metricCard('APPROVED VOLUME', '${approvedLitres.toStringAsFixed(2)} L', 'Consumed Diesel', PdfColor.fromHex('#F0FDF4'))),
              pw.SizedBox(width: 8),
              pw.Expanded(child: metricCard('TOTAL SUBMISSIONS', '$count records', 'Pending & Approved', PdfColor.fromHex('#F8FAFC'))),
              pw.SizedBox(width: 8),
              pw.Expanded(child: metricCard('GROSS EXPENDITURE', 'Rs. ${totalSpend.toStringAsFixed(2)}', '${totalLitres.toStringAsFixed(1)}L submitted', PdfColor.fromHex('#F8FAFC'))),
              pw.SizedBox(width: 8),
              pw.Expanded(child: metricCard('ACTIVE FLEET BUSES', '$busesCount buses', 'Recorded in period', PdfColor.fromHex('#F8FAFC'))),
            ],
          );

          // Records table headers
          final tableHeaders = [
            'Date (IST)',
            'Ref Code',
            'Bus #',
            'Driver',
            'Fuel',
            'Litres',
            'Rate (Rs)',
            'Total Cost',
            'Odometer',
            'Station',
            'Status'
          ];

          final tableRows = records.map((r) {
            final billDate = r['bill_date'];
            final dateStr = IstDateUtils.formatIstDate(billDate) ?? '-';
            final ref = r['reference_code']?.toString() ?? '-';
            final bus = r['bus_number']?.toString() ?? '-';
            final driver = r['driver_name']?.toString() ?? '-';
            final fuelType = r['fuel_type']?.toString() ?? 'DIESEL';
            final litres = double.tryParse(r['fuel_litres']?.toString() ?? '0.0')?.toStringAsFixed(2) ?? '0.00';
            final rate = double.tryParse(r['rate_per_litre']?.toString() ?? '0.0')?.toStringAsFixed(2) ?? '0.00';
            final total = double.tryParse(r['total_cost']?.toString() ?? '0.0')?.toStringAsFixed(2) ?? '0.00';
            final odo = double.tryParse(r['odometer_reading']?.toString() ?? '0.0')?.toStringAsFixed(0) ?? '0';
            final station = r['fuel_station_name']?.toString() ?? '-';
            final status = r['status']?.toString() ?? 'PENDING';

            return [
              dateStr,
              ref,
              bus,
              driver,
              fuelType,
              litres,
              rate,
              'Rs. $total',
              odo,
              station.length > 20 ? '${station.substring(0, 18)}...' : station,
              status,
            ];
          }).toList();

          return [
            summaryRow,
            pw.SizedBox(height: 12),
            pw.Text('Detailed Transaction Log', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#334155'))),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headers: tableHeaders,
              data: tableRows,
              border: pw.TableBorder.all(color: PdfColor.fromHex('#E2E8F0'), width: 0.5),
              headerStyle: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: pw.BoxDecoration(color: PdfColor.fromHex('#1E293B')),
              headerHeight: 20,
              cellHeight: 18,
              cellStyle: const pw.TextStyle(fontSize: 7),
              cellAlignments: {
                0: pw.Alignment.centerLeft,
                1: pw.Alignment.centerLeft,
                2: pw.Alignment.center,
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
          ];
        },
      ),
    );

    return await pdf.save();
  }
}
