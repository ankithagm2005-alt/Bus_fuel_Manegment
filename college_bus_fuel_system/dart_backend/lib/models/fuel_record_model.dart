import '../utils/date_utils.dart';

class FuelRecordModel {
  final int id;
  final String referenceCode;
  final int? ticketId;
  final String? ticketNumber;
  final int busId;
  final String? busNumber;
  final String? busRegistration;
  final String? busFuelType;
  final int driverId;
  final String? driverName;
  final double fuelLitres;
  final double ratePerLitre;
  final double totalCost;
  final double odometerReading;
  final double? previousOdometer;
  final double? distanceTravelledKm;
  final double? calculatedKmpl;
  final bool isMileageReliable;
  final String fuelStationName;
  final String fuelType;
  final dynamic billDate;
  final String billImageFilename;
  final String status;
  final String? adminRemarks;
  final String? vcRemarks;
  final String? correctionNotes;
  final int? reviewedBy;
  final String? reviewerName;
  final dynamic reviewedAt;
  final dynamic createdAt;
  final dynamic updatedAt;
  final bool fuelMismatch;
  final double? ticketRequestedLitres;
  final double? bunkDispensedLitres;
  final String? bunkStationName;

  FuelRecordModel({
    required this.id,
    required this.referenceCode,
    this.ticketId,
    this.ticketNumber,
    required this.busId,
    this.busNumber,
    this.busRegistration,
    this.busFuelType,
    required this.driverId,
    this.driverName,
    required this.fuelLitres,
    required this.ratePerLitre,
    required this.totalCost,
    required this.odometerReading,
    this.previousOdometer,
    this.distanceTravelledKm,
    this.calculatedKmpl,
    this.isMileageReliable = false,
    required this.fuelStationName,
    required this.fuelType,
    this.billDate,
    required this.billImageFilename,
    required this.status,
    this.adminRemarks,
    this.vcRemarks,
    this.correctionNotes,
    this.reviewedBy,
    this.reviewerName,
    this.reviewedAt,
    this.createdAt,
    this.updatedAt,
    this.fuelMismatch = false,
    this.ticketRequestedLitres,
    this.bunkDispensedLitres,
    this.bunkStationName,
  });

  factory FuelRecordModel.fromMap(Map<String, dynamic> m) {
    final busFuel = m['bus_fuel_type']?.toString();
    final fType = m['fuel_type']?.toString() ?? 'DIESEL';
    final mismatch = busFuel != null && fType.toUpperCase() != busFuel.toUpperCase();

    final odo = double.tryParse(m['odometer_reading']?.toString() ?? '0.0') ?? 0.0;
    final dist = m['distance_travelled_km'] != null ? double.tryParse(m['distance_travelled_km'].toString()) : null;
    final prevOdo = (dist != null && odo > 0) ? (odo - dist) : null;

    return FuelRecordModel(
      id: int.parse(m['id'].toString()),
      referenceCode: m['reference_code']?.toString() ?? '',
      ticketId: m['ticket_id'] != null ? int.tryParse(m['ticket_id'].toString()) : null,
      ticketNumber: m['ticket_number']?.toString(),
      busId: int.parse(m['bus_id'].toString()),
      busNumber: m['bus_number']?.toString(),
      busRegistration: m['bus_registration']?.toString() ?? m['registration_number']?.toString(),
      busFuelType: busFuel,
      driverId: int.parse(m['driver_id'].toString()),
      driverName: m['driver_name']?.toString() ?? m['driver_full_name']?.toString(),
      fuelLitres: double.tryParse(m['fuel_litres']?.toString() ?? '0.0') ?? 0.0,
      ratePerLitre: double.tryParse(m['rate_per_litre']?.toString() ?? '0.0') ?? 0.0,
      totalCost: double.tryParse(m['total_cost']?.toString() ?? '0.0') ?? 0.0,
      odometerReading: odo,
      previousOdometer: prevOdo,
      distanceTravelledKm: dist,
      calculatedKmpl: m['calculated_kmpl'] != null ? double.tryParse(m['calculated_kmpl'].toString()) : null,
      isMileageReliable: m['is_mileage_reliable'] == 1 || m['is_mileage_reliable'] == true,
      fuelStationName: m['fuel_station_name']?.toString() ?? '',
      fuelType: fType,
      billDate: m['bill_date'],
      billImageFilename: m['bill_image_filename']?.toString() ?? '',
      status: m['status']?.toString() ?? 'PENDING',
      adminRemarks: m['admin_remarks']?.toString(),
      vcRemarks: m['vc_remarks']?.toString(),
      correctionNotes: m['correction_notes']?.toString(),
      reviewedBy: m['reviewed_by'] != null ? int.tryParse(m['reviewed_by'].toString()) : null,
      reviewerName: m['reviewer_name']?.toString(),
      reviewedAt: m['reviewed_at'],
      createdAt: m['created_at'],
      updatedAt: m['updated_at'],
      fuelMismatch: mismatch,
      ticketRequestedLitres: m['ticket_requested_litres'] != null ? double.tryParse(m['ticket_requested_litres'].toString()) : null,
      bunkDispensedLitres: m['bunk_dispensed_litres'] != null ? double.tryParse(m['bunk_dispensed_litres'].toString()) : null,
      bunkStationName: m['bunk_station_name']?.toString(),
    );
  }

  Map<String, dynamic> toDict() {
    return {
      'id': id,
      'reference_code': referenceCode,
      'ticket_id': ticketId,
      'ticket_number': ticketNumber,
      'bus_id': busId,
      'bus_number': busNumber,
      'bus_registration': busRegistration,
      'bus_fuel_type': busFuelType,
      'driver_id': driverId,
      'driver_name': driverName,
      'fuel_litres': fuelLitres,
      'rate_per_litre': ratePerLitre,
      'total_cost': totalCost,
      'odometer_reading': odometerReading,
      'previous_odometer': previousOdometer,
      'distance_travelled_km': distanceTravelledKm,
      'calculated_kmpl': calculatedKmpl,
      'mileage_kmpl': calculatedKmpl,
      'is_mileage_reliable': isMileageReliable,
      'fuel_station_name': fuelStationName,
      'fuel_type': fuelType,
      'bill_date': IstDateUtils.formatIsoUtc(billDate),
      'bill_date_ist': IstDateUtils.formatIstDateTime(billDate),
      'bill_image_filename': billImageFilename,
      'bill_image_url': '/api/bills/$billImageFilename',
      'status': status,
      'admin_remarks': adminRemarks,
      'vc_remarks': vcRemarks,
      'correction_notes': correctionNotes,
      'reviewed_by': reviewedBy,
      'reviewer_name': reviewerName,
      'reviewed_at': IstDateUtils.formatIsoUtc(reviewedAt),
      'reviewed_at_ist': IstDateUtils.formatIstDateTime(reviewedAt),
      'created_at': IstDateUtils.formatIsoUtc(createdAt),
      'created_at_ist': IstDateUtils.formatIstDateTime(createdAt),
      'updated_at': IstDateUtils.formatIsoUtc(updatedAt),
      'formatted_date': IstDateUtils.formatIstDate(createdAt),
      'formatted_time': IstDateUtils.formatIstTime(createdAt),
      'formatted_datetime': IstDateUtils.formatIstDateTime(createdAt),
      'fuel_mismatch': fuelMismatch,
      'ticket_requested_litres': ticketRequestedLitres,
      'bunk_dispensed_litres': bunkDispensedLitres,
      'bunk_station_name': bunkStationName,
    };
  }
}
