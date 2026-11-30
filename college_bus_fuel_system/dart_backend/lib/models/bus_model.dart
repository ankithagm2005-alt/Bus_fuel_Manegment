import '../utils/date_utils.dart';

class BusModel {
  final int id;
  final String busNumber;
  final String registrationNumber;
  final String? modelName;
  final double fuelTankCapacity;
  final String fuelType;
  final double currentOdometer;
  final String status;
  final int? assignedDriverId;
  final String? assignedDriverName;
  final String? startingPoint;
  final String? endingPoint;
  final dynamic createdAt;
  final dynamic updatedAt;

  BusModel({
    required this.id,
    required this.busNumber,
    required this.registrationNumber,
    this.modelName,
    required this.fuelTankCapacity,
    required this.fuelType,
    required this.currentOdometer,
    required this.status,
    this.assignedDriverId,
    this.assignedDriverName,
    this.startingPoint,
    this.endingPoint,
    this.createdAt,
    this.updatedAt,
  });

  factory BusModel.fromMap(Map<String, dynamic> m) {
    return BusModel(
      id: int.parse(m['id'].toString()),
      busNumber: m['bus_number']?.toString() ?? '',
      registrationNumber: m['registration_number']?.toString() ?? '',
      modelName: m['model_name']?.toString(),
      fuelTankCapacity: double.tryParse(m['fuel_tank_capacity']?.toString() ?? '150.0') ?? 150.0,
      fuelType: m['fuel_type']?.toString() ?? 'DIESEL',
      currentOdometer: double.tryParse(m['current_odometer']?.toString() ?? '0.0') ?? 0.0,
      status: m['status']?.toString() ?? 'ACTIVE',
      assignedDriverId: m['assigned_driver_id'] != null ? int.tryParse(m['assigned_driver_id'].toString()) : null,
      assignedDriverName: m['assigned_driver_name']?.toString(),
      startingPoint: m['starting_point']?.toString(),
      endingPoint: m['ending_point']?.toString(),
      createdAt: m['created_at'],
      updatedAt: m['updated_at'],
    );
  }

  Map<String, dynamic> toDict() {
    return {
      'id': id,
      'bus_number': busNumber,
      'registration_number': registrationNumber,
      'model_name': modelName,
      'fuel_tank_capacity': fuelTankCapacity,
      'fuel_type': fuelType,
      'current_odometer': currentOdometer,
      'status': status,
      'assigned_driver_id': assignedDriverId,
      'assigned_driver_name': assignedDriverName,
      'starting_point': startingPoint,
      'ending_point': endingPoint,
      'created_at': IstDateUtils.formatIsoUtc(createdAt),
      'created_at_ist': IstDateUtils.formatIstDateTime(createdAt),
      'updated_at': IstDateUtils.formatIsoUtc(updatedAt),
    };
  }
}
