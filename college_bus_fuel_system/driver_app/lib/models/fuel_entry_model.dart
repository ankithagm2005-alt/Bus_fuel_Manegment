class FuelEntryModel {
  final int id;
  final String referenceCode;
  final int busId;
  final String? busNumber;
  final double fuelLitres;
  final double ratePerLitre;
  final double totalCost;
  final double odometerReading;
  final String fuelStationName;
  final String billImageFilename;
  final DateTime? billDate;
  final String status;
  final bool isGpsVerified;
  final double? gpsDistanceMeters;
  final bool duplicateFlag;
  final String? duplicateWarningDetails;
  final String? adminRemarks;
  final String? correctionNotes;
  final double? ocrConfidenceScore;
  final String? ocrStatus;
  final double? mileageKmpl;
  final bool isMileageReliable;
  final DateTime? createdAt;

  FuelEntryModel({
    required this.id,
    required this.referenceCode,
    required this.busId,
    this.busNumber,
    required this.fuelLitres,
    required this.ratePerLitre,
    required this.totalCost,
    required this.odometerReading,
    required this.fuelStationName,
    required this.billImageFilename,
    this.billDate,
    required this.status,
    required this.isGpsVerified,
    this.gpsDistanceMeters,
    required this.duplicateFlag,
    this.duplicateWarningDetails,
    this.adminRemarks,
    this.correctionNotes,
    this.ocrConfidenceScore,
    this.ocrStatus,
    this.mileageKmpl,
    required this.isMileageReliable,
    this.createdAt,
  });

  factory FuelEntryModel.fromJson(Map<String, dynamic> json) {
    return FuelEntryModel(
      id: json['id'] is int ? json['id'] as int : int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      referenceCode: json['reference_code']?.toString() ?? '',
      busId: json['bus_id'] is int ? json['bus_id'] as int : int.tryParse(json['bus_id']?.toString() ?? '0') ?? 0,
      busNumber: json['bus_number']?.toString(),
      fuelLitres: double.tryParse(json['fuel_litres']?.toString() ?? '0.0') ?? 0.0,
      ratePerLitre: double.tryParse(json['rate_per_litre']?.toString() ?? '0.0') ?? 0.0,
      totalCost: double.tryParse(json['total_cost']?.toString() ?? '0.0') ?? 0.0,
      odometerReading: double.tryParse(json['odometer_reading']?.toString() ?? '0.0') ?? 0.0,
      fuelStationName: json['fuel_station_name']?.toString() ?? '',
      billImageFilename: json['bill_image_filename']?.toString() ?? '',
      billDate: json['bill_date'] != null ? DateTime.tryParse(json['bill_date'].toString()) : null,
      status: json['status']?.toString() ?? 'PENDING',
      isGpsVerified: json['is_gps_verified'] == 1 || json['is_gps_verified'] == true,
      gpsDistanceMeters: (json['gps_distance_meters'] as num?)?.toDouble(),
      duplicateFlag: json['duplicate_flag'] == 1 || json['duplicate_flag'] == true,
      duplicateWarningDetails: json['duplicate_warning_details']?.toString(),
      adminRemarks: json['admin_remarks']?.toString(),
      correctionNotes: json['correction_notes']?.toString(),
      ocrConfidenceScore: (json['ocr_confidence_score'] as num?)?.toDouble(),
      ocrStatus: json['ocr_status']?.toString(),
      mileageKmpl: ((json['calculated_kmpl'] ?? json['mileage_kmpl']) as num?)?.toDouble(),
      isMileageReliable: json['is_mileage_reliable'] == 1 || json['is_mileage_reliable'] == true,
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString()) : null,
    );
  }
}
