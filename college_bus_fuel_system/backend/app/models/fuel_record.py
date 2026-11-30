from datetime import datetime
from app.extensions import db
from app.utils.timezone_helpers import format_iso_utc, format_ist_datetime, format_ist_date, format_ist_time

class FuelRecord(db.Model):
    __tablename__ = 'fuel_records'

    id = db.Column(db.Integer, primary_key=True)
    reference_code = db.Column(db.String(40), unique=True, nullable=False, index=True)
    ticket_id = db.Column(db.Integer, db.ForeignKey('fuel_tickets.id'), unique=True, nullable=True)
    bus_id = db.Column(db.Integer, db.ForeignKey('buses.id'), nullable=False, index=True)
    driver_id = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=False, index=True)
    
    # Financial & Fuel details
    fuel_litres = db.Column(db.Numeric(8, 2), nullable=False)
    rate_per_litre = db.Column(db.Numeric(8, 2), nullable=False)
    total_cost = db.Column(db.Numeric(10, 2), nullable=False)
    odometer_reading = db.Column(db.Numeric(10, 2), nullable=False)
    fuel_station_name = db.Column(db.String(120), nullable=False)
    fuel_type = db.Column(db.String(20), nullable=False, default='DIESEL')
    bill_date = db.Column(db.DateTime, nullable=False, default=datetime.utcnow)

    # Secure Storage & Receipt Image
    bill_image_filename = db.Column(db.String(255), nullable=False)
    
    # Approval Workflow
    status = db.Column(db.String(30), default='PENDING', index=True)  # PENDING, APPROVED, REJECTED, CORRECTION_REQUIRED
    admin_remarks = db.Column(db.Text, nullable=True)
    vc_remarks = db.Column(db.Text, nullable=True)
    correction_notes = db.Column(db.Text, nullable=True)
    reviewed_by = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=True)
    reviewed_at = db.Column(db.DateTime, nullable=True)
    
    # Direct Mileage Metrics (Consolidated directly into fuel_records)
    distance_travelled_km = db.Column(db.Numeric(9, 2), nullable=True)
    calculated_kmpl = db.Column(db.Numeric(6, 2), nullable=True)
    is_mileage_reliable = db.Column(db.Boolean, default=False)

    created_at = db.Column(db.DateTime, default=datetime.utcnow, index=True)
    updated_at = db.Column(db.DateTime, default=datetime.utcnow, onupdate=datetime.utcnow)

    # Relationships
    reviewer = db.relationship('User', foreign_keys=[reviewed_by], lazy=True)
    ticket = db.relationship('FuelTicket', foreign_keys=[ticket_id], backref=db.backref('fuel_record', uselist=False), lazy=True)

    def to_dict(self):
        bus_fuel = self.bus.fuel_type if self.bus else None
        mismatch = bool(bus_fuel and self.fuel_type and self.fuel_type.upper() != bus_fuel.upper())

        prev_odo = None
        if self.odometer_reading is not None and self.distance_travelled_km is not None:
            prev_odo = round(float(self.odometer_reading) - float(self.distance_travelled_km), 2)

        return {
            'id': self.id,
            'reference_code': self.reference_code,
            'ticket_id': self.ticket_id,
            'ticket_number': self.ticket.ticket_number if self.ticket else None,
            'bus_id': self.bus_id,
            'bus_number': self.bus.bus_number if self.bus else None,
            'bus_registration': self.bus.registration_number if self.bus else None,
            'bus_fuel_type': bus_fuel,
            'driver_id': self.driver_id,
            'driver_name': self.driver.full_name if self.driver else None,
            'fuel_litres': float(self.fuel_litres) if self.fuel_litres else 0.0,
            'rate_per_litre': float(self.rate_per_litre) if self.rate_per_litre else 0.0,
            'total_cost': float(self.total_cost) if self.total_cost else 0.0,
            'odometer_reading': float(self.odometer_reading) if self.odometer_reading else 0.0,
            'previous_odometer': prev_odo,
            'distance_travelled_km': float(self.distance_travelled_km) if self.distance_travelled_km is not None else None,
            'fuel_station_name': self.fuel_station_name,
            'fuel_type': self.fuel_type or bus_fuel or 'DIESEL',
            'fuel_type_mismatch': mismatch,
            'bill_date': format_iso_utc(self.bill_date),
            'bill_date_ist': format_ist_datetime(self.bill_date),
            'formatted_date': format_ist_date(self.bill_date),
            'formatted_time': format_ist_time(self.bill_date),
            'formatted_datetime': format_ist_datetime(self.bill_date),
            'bill_image_filename': self.bill_image_filename,
            'status': self.status,
            'admin_remarks': self.admin_remarks,
            'vc_remarks': self.vc_remarks,
            'correction_notes': self.correction_notes,
            'reviewed_by': self.reviewed_by,
            'reviewer_name': self.reviewer.full_name if self.reviewer else None,
            'reviewed_at': format_iso_utc(self.reviewed_at),
            'reviewed_at_ist': format_ist_datetime(self.reviewed_at),
            'created_at': format_iso_utc(self.created_at),
            'created_at_ist': format_ist_datetime(self.created_at),
            'updated_at': format_iso_utc(self.updated_at),
            'mileage_kmpl': float(self.calculated_kmpl) if self.calculated_kmpl is not None else None,
            'is_mileage_reliable': bool(self.is_mileage_reliable) if self.is_mileage_reliable is not None else False
        }
