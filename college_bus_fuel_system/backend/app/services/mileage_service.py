from app.extensions import db
from app.models.fuel_record import FuelRecord

def calculate_record_mileage(fuel_record: FuelRecord) -> FuelRecord:
    """
    Computes distance travelled and fuel efficiency (km/L) directly on the FuelRecord.
    Flags as statistically reliable only when valid sequential odometer data exists.
    Strict Baseline Rules:
      - Only APPROVED DIESEL records can serve as baseline.
      - Unapproved, pending, or non-diesel records are NEVER used as baseline.
      - Odometer reading must be strictly increasing.
      - Normal heavy college bus economy window: 2.0 - 9.0 km/L.
      - Values outside 2-9 km/L are flagged as unreliable without rejecting transaction.
    """
    # 1. Do not calculate Diesel mileage for non-Diesel records
    if (fuel_record.fuel_type or '').upper() != 'DIESEL':
        fuel_record.distance_travelled_km = None
        fuel_record.calculated_kmpl = None
        fuel_record.is_mileage_reliable = False
        return fuel_record

    # 2. Find chronological previous APPROVED DIESEL fuel record for this specific bus
    prev_record = FuelRecord.query.filter(
        FuelRecord.bus_id == fuel_record.bus_id,
        FuelRecord.id != fuel_record.id,
        FuelRecord.status == 'APPROVED',
        FuelRecord.fuel_type == 'DIESEL',
        FuelRecord.bill_date <= fuel_record.bill_date
    ).order_by(FuelRecord.bill_date.desc(), FuelRecord.id.desc()).first()

    if prev_record and prev_record.odometer_reading is not None and fuel_record.odometer_reading is not None:
        prev_odo = float(prev_record.odometer_reading)
        curr_odo = float(fuel_record.odometer_reading)
        fuel_litres = float(fuel_record.fuel_litres) if fuel_record.fuel_litres else 0.0

        distance = curr_odo - prev_odo

        # Require strictly increasing odometer reading
        if distance > 0 and fuel_litres > 0:
            kmpl = round(distance / fuel_litres, 2)
            fuel_record.distance_travelled_km = distance
            fuel_record.calculated_kmpl = kmpl
            # Normal college bus economy window: 2.0 - 9.0 km/L
            fuel_record.is_mileage_reliable = (2.0 <= kmpl <= 9.0)
        else:
            fuel_record.distance_travelled_km = max(0.0, distance)
            fuel_record.calculated_kmpl = None
            fuel_record.is_mileage_reliable = False
    else:
        # First entry or awaiting prior approved Diesel record: baseline needed
        fuel_record.distance_travelled_km = None
        fuel_record.calculated_kmpl = None
        fuel_record.is_mileage_reliable = False

    return fuel_record
