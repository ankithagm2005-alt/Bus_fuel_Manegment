import '../constants/bus_routes.dart';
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
  final int? routeId;
  final String? busRoute;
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
    this.routeId,
    this.busRoute,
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
      routeId: m['route_id'] != null ? int.tryParse(m['route_id'].toString()) : null,
      busRoute: BusRouteCatalog.normalizeRoute(m['bus_route']?.toString()) ?? m['bus_route']?.toString(),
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
      'route_id': routeId,
      'bus_route': busRoute,
      'bus_route_stops': BusRouteCatalog.stopsFor(busRoute),
      'created_at': IstDateUtils.formatIsoUtc(createdAt),
      'created_at_ist': IstDateUtils.formatIstDateTime(createdAt),
      'updated_at': IstDateUtils.formatIsoUtc(updatedAt),
    };
  }
}
