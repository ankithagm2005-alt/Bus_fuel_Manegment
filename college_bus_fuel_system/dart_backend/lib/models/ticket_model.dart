import '../constants/bus_routes.dart';
import '../utils/date_utils.dart';

class TicketModel {
  final int id;
  final String ticketNumber;
  final int driverId;
  final String? driverName;
  final String? driverUsername;
  final int busId;
  final String? busNumber;
  final String? busRegistration;
  final String? busRoute;
  final double? fuelTankCapacity;
  final String fuelType;
  final double requestedLitres;
  final String reason;
  final double odometerReading;
  final String status;
  final int? reviewedBy;
  final String? reviewerName;
  final dynamic reviewedAt;
  final String? rejectionReason;
  final String? qrToken;
  final dynamic qrExpiresAt;
  final int? bunkUserId;
  final String? bunkName;
  final bool isScanned;
  final dynamic scannedAt;
  final double? dispensedLitres;
  final dynamic dispensedAt;
  final String dispenseStatus;
  final dynamic createdAt;
  final dynamic updatedAt;

  TicketModel({
    required this.id,
    required this.ticketNumber,
    required this.driverId,
    this.driverName,
    this.driverUsername,
    required this.busId,
    this.busNumber,
    this.busRegistration,
    this.busRoute,
    this.fuelTankCapacity,
    required this.fuelType,
    required this.requestedLitres,
    required this.reason,
    required this.odometerReading,
    required this.status,
    this.reviewedBy,
    this.reviewerName,
    this.reviewedAt,
    this.rejectionReason,
    this.qrToken,
    this.qrExpiresAt,
    this.bunkUserId,
    this.bunkName,
    this.isScanned = false,
    this.scannedAt,
    this.dispensedLitres,
    this.dispensedAt,
    this.dispenseStatus = 'NOT_DISPENSED',
    this.createdAt,
    this.updatedAt,
  });

  factory TicketModel.fromMap(Map<String, dynamic> m) {
    final dispSt = m['dispense_status']?.toString() ?? 'NOT_DISPENSED';
    final scannedRaw = m['effective_is_scanned'] ?? m['is_scanned'];
    final scannedBool = scannedRaw == 1 ||
        scannedRaw == true ||
        scannedRaw?.toString() == '1' ||
        scannedRaw?.toString().toLowerCase() == 'true' ||
        dispSt == 'DISPENSED';

    return TicketModel(
      id: int.parse(m['id'].toString()),
      ticketNumber: m['ticket_number']?.toString() ?? '',
      driverId: int.parse(m['driver_id'].toString()),
      driverName: m['driver_name']?.toString(),
      driverUsername: m['driver_username']?.toString(),
      busId: int.parse(m['bus_id'].toString()),
      busNumber: m['bus_number']?.toString(),
      busRegistration: m['bus_registration']?.toString() ?? m['registration_number']?.toString(),
      busRoute: BusRouteCatalog.normalizeRoute(m['bus_route']?.toString()) ?? m['bus_route']?.toString(),
      fuelTankCapacity: m['fuel_tank_capacity'] != null ? double.tryParse(m['fuel_tank_capacity'].toString()) : null,
      fuelType: m['fuel_type']?.toString() ?? 'DIESEL',
      requestedLitres: double.tryParse(m['requested_litres']?.toString() ?? '0.0') ?? 0.0,
      reason: m['reason']?.toString() ?? '',
      odometerReading: double.tryParse(m['odometer_reading']?.toString() ?? '0.0') ?? 0.0,
      status: m['status']?.toString() ?? 'PENDING',
      reviewedBy: m['reviewed_by'] != null ? int.tryParse(m['reviewed_by'].toString()) : null,
      reviewerName: m['reviewer_name']?.toString(),
      reviewedAt: m['reviewed_at'],
      rejectionReason: m['rejection_reason']?.toString(),
      qrToken: m['qr_token']?.toString(),
      qrExpiresAt: m['qr_expires_at'],
      bunkUserId: m['bunk_user_id'] != null ? int.tryParse(m['bunk_user_id'].toString()) : null,
      bunkName: m['bunk_name']?.toString() ?? m['bunk_full_name']?.toString(),
      isScanned: scannedBool,
      scannedAt: m['effective_scanned_at'] ?? m['scanned_at'] ?? m['dispensed_at'],
      dispensedLitres: m['dispensed_litres'] != null ? double.tryParse(m['dispensed_litres'].toString()) : null,
      dispensedAt: m['dispensed_at'],
      dispenseStatus: dispSt,
      createdAt: m['created_at'],
      updatedAt: m['updated_at'],
    );
  }

  DateTime? get effectiveQrExpiresAt {
    final explicit = IstDateUtils.parseDate(qrExpiresAt);
    if (explicit != null) return explicit;
    if (status.toUpperCase() == 'APPROVED' && (qrToken ?? '').trim().isNotEmpty) {
      final base = IstDateUtils.parseDate(reviewedAt) ?? IstDateUtils.parseDate(createdAt);
      return base?.add(const Duration(hours: 48));
    }
    return null;
  }

  bool get isExpired {
    if (status.toUpperCase() != 'APPROVED') return false;
    if (dispenseStatus.toUpperCase() == 'DISPENSED') return false;
    final exp = effectiveQrExpiresAt;
    if (exp == null) return false;
    return !IstDateUtils.nowUtc().isBefore(exp);
  }

  Map<String, dynamic> toDict() {
    final exp = effectiveQrExpiresAt;
    final expired = isExpired;
    final isProcessed = isScanned || dispenseStatus.toUpperCase() == 'DISPENSED' || status.toUpperCase() == 'BILL_SUBMITTED';
    return {
      'id': id,
      'ticket_number': ticketNumber,
      'driver_id': driverId,
      'driver_name': driverName,
      'driver_username': driverUsername,
      'bus_id': busId,
      'bus_number': busNumber,
      'bus_registration': busRegistration,
      'bus_route': busRoute,
      'fuel_tank_capacity': fuelTankCapacity,
      'fuel_type': fuelType,
      'requested_litres': requestedLitres,
      'reason': reason,
      'odometer_reading': odometerReading,
      'status': status,
      'reviewed_by': reviewedBy,
      'reviewer_name': reviewerName,
      'reviewed_at': IstDateUtils.formatIsoUtc(reviewedAt),
      'reviewed_at_ist': IstDateUtils.formatIstDateTime(reviewedAt),
      'rejection_reason': rejectionReason,
      'qr_token': (isProcessed || expired) ? null : qrToken,
      'is_expired': expired,
      'qr_expires_at': IstDateUtils.formatIsoUtc(exp),
      'qr_expires_at_ist': IstDateUtils.formatIstDateTime(exp),
      'bunk_user_id': bunkUserId,
      'bunk_name': bunkName,
      'is_scanned': isScanned,
      'scan_status': isScanned ? 'Scanned' : 'Not Scanned',
      'scanned_at': IstDateUtils.formatIsoUtc(scannedAt),
      'scanned_at_ist': scannedAt != null ? IstDateUtils.formatIstDateTime(scannedAt) : null,
      'dispensed_litres': dispensedLitres,
      'dispensed_at': IstDateUtils.formatIsoUtc(dispensedAt),
      'dispensed_at_ist': IstDateUtils.formatIstDateTime(dispensedAt),
      'dispense_status': dispenseStatus,
      'created_at': IstDateUtils.formatIsoUtc(createdAt),
      'created_at_ist': IstDateUtils.formatIstDateTime(createdAt),
      'updated_at': IstDateUtils.formatIsoUtc(updatedAt),
      'formatted_date': IstDateUtils.formatIstDate(createdAt),
      'formatted_time': IstDateUtils.formatIstTime(createdAt),
      'formatted_datetime': IstDateUtils.formatIstDateTime(createdAt),
    };
  }
}
