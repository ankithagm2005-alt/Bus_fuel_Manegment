import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../db.dart';
import '../middleware/auth_middleware.dart';
import '../services/pdf_service.dart';
import '../utils/date_utils.dart';

Router reportRoutes() {
  final router = Router();

  // GET /api/reports/fuel-pdf
  router.get('/fuel-pdf', (Request request) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;
    final actor = getCurrentUser(request)!;

    final period = request.url.queryParameters['period']?.toLowerCase() ?? 'monthly';
    final offset = int.tryParse(request.url.queryParameters['offset'] ?? '0') ?? 0;
    final startDateStr = request.url.queryParameters['start_date'];
    final endDateStr = request.url.queryParameters['end_date'];

    // Determine anchor date from latest record or current time
    final latestRow = await DB.queryOne('SELECT bill_date FROM fuel_records ORDER BY bill_date DESC LIMIT 1');
    DateTime anchorDate = IstDateUtils.parseDate(latestRow?['bill_date']) ?? IstDateUtils.nowUtc();

    DateTime startDt;
    DateTime endDt;
    String periodLabel;
    String filePeriod;

    if (startDateStr != null && endDateStr != null && startDateStr.isNotEmpty && endDateStr.isNotEmpty) {
      final s = IstDateUtils.parseDate(startDateStr);
      final e = IstDateUtils.parseDate(endDateStr);
      if (s != null && e != null) {
        startDt = DateTime.utc(s.year, s.month, s.day, 0, 0, 0);
        endDt = DateTime.utc(e.year, e.month, e.day, 23, 59, 59);
        periodLabel = 'Custom Period (${IstDateUtils.formatIstDate(startDt)} - ${IstDateUtils.formatIstDate(endDt)})';
        filePeriod = 'Custom';
      } else {
        startDt = DateTime.utc(anchorDate.year, anchorDate.month, 1, 0, 0, 0);
        endDt = DateTime.utc(anchorDate.year, anchorDate.month + 1, 0, 23, 59, 59);
        periodLabel = 'Monthly Report (${IstDateUtils.formatIstDate(startDt)})';
        filePeriod = 'Monthly';
      }
    } else if (period == 'weekly') {
      final targetDate = anchorDate.add(Duration(days: 7 * offset));
      final weekday = targetDate.weekday; // 1 = Monday
      final startOfWeek = targetDate.subtract(Duration(days: weekday - 1));
      startDt = DateTime.utc(startOfWeek.year, startOfWeek.month, startOfWeek.day, 0, 0, 0);
      endDt = startDt.add(const Duration(days: 6, hours: 23, minutes: 59, seconds: 59));
      periodLabel = 'Weekly Report (${IstDateUtils.formatIstDate(startDt)} - ${IstDateUtils.formatIstDate(endDt)})';
      filePeriod = 'Weekly_${startDt.year}${startDt.month.toString().padLeft(2, '0')}${startDt.day.toString().padLeft(2, '0')}';
    } else if (period == 'yearly') {
      final y = anchorDate.year + offset;
      startDt = DateTime.utc(y, 1, 1, 0, 0, 0);
      endDt = DateTime.utc(y, 12, 31, 23, 59, 59);
      periodLabel = 'Yearly Report (Calendar Year $y)';
      filePeriod = 'Yearly_$y';
    } else {
      // Monthly default
      var y = anchorDate.year;
      var m = anchorDate.month + offset;
      while (m > 12) {
        m -= 12;
        y += 1;
      }
      while (m < 1) {
        m += 12;
        y -= 1;
      }
      // Last day of month
      final lastDay = DateTime.utc(y, m + 1, 0).day;
      startDt = DateTime.utc(y, m, 1, 0, 0, 0);
      endDt = DateTime.utc(y, m, lastDay, 23, 59, 59);
      periodLabel = 'Monthly Report (${startDt.month}/${startDt.year})';
      filePeriod = 'Monthly_${y}_${m.toString().padLeft(2, '0')}';
    }

    final startStr = '${startDt.year}-${startDt.month.toString().padLeft(2, '0')}-${startDt.day.toString().padLeft(2, '0')} '
        '${startDt.hour.toString().padLeft(2, '0')}:${startDt.minute.toString().padLeft(2, '0')}:${startDt.second.toString().padLeft(2, '0')}';
    final endStr = '${endDt.year}-${endDt.month.toString().padLeft(2, '0')}-${endDt.day.toString().padLeft(2, '0')} '
        '${endDt.hour.toString().padLeft(2, '0')}:${endDt.minute.toString().padLeft(2, '0')}:${endDt.second.toString().padLeft(2, '0')}';

    final records = await DB.queryRows(
      'SELECT r.*, u.full_name as driver_name, b.bus_number '
      'FROM fuel_records r '
      'LEFT JOIN users u ON r.driver_id = u.id '
      'LEFT JOIN buses b ON r.bus_id = b.id '
      'WHERE r.bill_date >= :s AND r.bill_date <= :e '
      'ORDER BY r.bill_date DESC, r.id DESC',
      {'s': startStr, 'e': endStr},
    );

    double totalSpend = 0;
    double totalLitres = 0;
    double approvedSpend = 0;
    double approvedLitres = 0;
    final busIds = <dynamic>{};

    for (final r in records) {
      final cost = double.tryParse(r['total_cost']?.toString() ?? '0.0') ?? 0.0;
      final lit = double.tryParse(r['fuel_litres']?.toString() ?? '0.0') ?? 0.0;
      totalSpend += cost;
      totalLitres += lit;
      if (r['bus_id'] != null) busIds.add(r['bus_id']);
      if (r['status'] == 'APPROVED') {
        approvedSpend += cost;
        approvedLitres += lit;
      }
    }

    final summary = {
      'total_spend': totalSpend,
      'total_litres': totalLitres,
      'approved_spend': approvedSpend,
      'approved_litres': approvedLitres,
      'total_records': records.length,
      'buses_count': busIds.length,
    };

    final pdfBytes = await PdfReportService.generateFuelReportPdf(
      periodLabel: periodLabel,
      filePeriod: filePeriod,
      records: records,
      summary: summary,
      generatedBy: '${actor.fullName} (${actor.role})',
    );

    final nowIst = IstDateUtils.nowIst();
    final ts = '${nowIst.year}${nowIst.month.toString().padLeft(2, '0')}${nowIst.day.toString().padLeft(2, '0')}_'
        '${nowIst.hour.toString().padLeft(2, '0')}${nowIst.minute.toString().padLeft(2, '0')}${nowIst.second.toString().padLeft(2, '0')}';
    final downloadFilename = 'GMU_Fuel_Report_${filePeriod}_$ts.pdf';

    return Response.ok(
      pdfBytes,
      headers: {
        'content-type': 'application/pdf',
        'content-disposition': 'attachment; filename="$downloadFilename"',
        'cache-control': 'no-cache',
      },
    );
  });

  return router;
}
