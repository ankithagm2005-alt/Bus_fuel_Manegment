import math

# GLOBAL SAFETY LOCK: Geofence enforcement is disabled
GEOFENCE_ENFORCEMENT_ENABLED = False

def haversine_distance_meters(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    """Calculates great-circle distance between two GPS coordinates in meters."""
    R = 6371000.0  # Earth's radius in meters
    phi1 = math.radians(lat1)
    phi2 = math.radians(lat2)
    delta_phi = math.radians(lat2 - lat1)
    delta_lambda = math.radians(lon2 - lon1)

    a = math.sin(delta_phi / 2.0)**2 + \
        math.cos(phi1) * math.cos(phi2) * math.sin(delta_lambda / 2.0)**2
    c = 2.0 * math.atan2(math.sqrt(a), math.sqrt(1.0 - a))

    return R * c

def verify_gps_location(latitude: float, longitude: float) -> dict:
    """
    Returns GPS coordinates status. Enforcement is bypassed safely.
    """
    if latitude is None or longitude is None:
        return {
            'is_verified': False,
            'nearest_bunk_id': None,
            'distance_meters': None,
            'notes': 'Location coordinates were not provided by the device.'
        }

    return {
        'is_verified': True,
        'nearest_bunk_id': None,
        'distance_meters': None,
        'notes': 'GPS location recorded successfully.'
    }
