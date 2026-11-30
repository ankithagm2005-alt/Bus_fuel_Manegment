import '../db.dart';

class MileageService {
  /// Computes distance travelled and fuel efficiency (km/L) on a fuel record
  static Future<void> calculateRecordMileage(int recordId) async {
    final record = await DB.queryOne('SELECT * FROM fuel_records WHERE id = :id', {'id': recordId});
    if (record == null) return;

    final fuelType = (record['fuel_type']?.toString() ?? 'DIESEL').toUpperCase();
    if (fuelType != 'DIESEL') {
      await DB.execute(
        'UPDATE fuel_records SET distance_travelled_km = NULL, calculated_kmpl = NULL, is_mileage_reliable = 0 WHERE id = :id',
        {'id': recordId},
      );
      return;
    }

    final busId = int.parse(record['bus_id'].toString());
    final currOdo = double.tryParse(record['odometer_reading']?.toString() ?? '0.0') ?? 0.0;
    final fuelLitres = double.tryParse(record['fuel_litres']?.toString() ?? '0.0') ?? 0.0;
    final billDate = record['bill_date']?.toString() ?? '';

    // Find chronological previous APPROVED DIESEL fuel record for this specific bus
    final prevRows = await DB.queryRows(
      "SELECT odometer_reading FROM fuel_records "
      "WHERE bus_id = :bid AND id != :id AND status = 'APPROVED' AND fuel_type = 'DIESEL' AND bill_date <= :bdate "
      "ORDER BY bill_date DESC, id DESC LIMIT 1",
      {
        'bid': busId,
        'id': recordId,
        'bdate': billDate,
      },
    );

    if (prevRows.isNotEmpty && prevRows.first['odometer_reading'] != null) {
      final prevOdo = double.tryParse(prevRows.first['odometer_reading'].toString()) ?? 0.0;
      final distance = currOdo - prevOdo;

      if (distance > 0 && fuelLitres > 0) {
        final kmpl = double.parse((distance / fuelLitres).toStringAsFixed(2));
        final isReliable = (kmpl >= 2.0 && kmpl <= 9.0) ? 1 : 0;
        await DB.execute(
          'UPDATE fuel_records SET distance_travelled_km = :dist, calculated_kmpl = :kmpl, is_mileage_reliable = :rel WHERE id = :id',
          {
            'dist': distance,
            'kmpl': kmpl,
            'rel': isReliable,
            'id': recordId,
          },
        );
      } else {
        await DB.execute(
          'UPDATE fuel_records SET distance_travelled_km = :dist, calculated_kmpl = NULL, is_mileage_reliable = 0 WHERE id = :id',
          {
            'dist': distance > 0 ? distance : 0.0,
            'id': recordId,
          },
        );
      }
    } else {
      await DB.execute(
        'UPDATE fuel_records SET distance_travelled_km = NULL, calculated_kmpl = NULL, is_mileage_reliable = 0 WHERE id = :id',
        {'id': recordId},
      );
    }
  }
}
