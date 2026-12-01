import uuid
from datetime import datetime, timedelta
from app.extensions import db
from app.utils.timezone_helpers import format_iso_utc, format_ist_datetime, format_ist_date, format_ist_time

class FuelTicket(db.Model):
    __tablename__ = 'fuel_tickets'

    id = db.Column(db.Integer, primary_key=True)
    ticket_number = db.Column(db.String(40), unique=True, nullable=False, index=True)
    driver_id = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=False, index=True)
    bus_id = db.Column(db.Integer, db.ForeignKey('buses.id'), nullable=False, index=True)

    fuel_type = db.Column(db.String(20), nullable=False, default='DIESEL')
    requested_litres = db.Column(db.Numeric(8, 2), nullable=False)
    reason = db.Column(db.Text, nullable=False)
    odometer_reading = db.Column(db.Numeric(10, 2), nullable=False)

    status = db.Column(db.String(30), nullable=False, default='PENDING', index=True)  # PENDING, APPROVED, REJECTED, DISPENSED
    reviewed_by = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=True, index=True)
    reviewed_at = db.Column(db.DateTime, nullable=True)
    rejection_reason = db.Column(db.Text, nullable=True)

    # QR Token fields — generated on approval, used by Petrol Bunk to verify & dispense fuel
    qr_token = db.Column(db.String(80), unique=True, nullable=True, index=True)
    qr_expires_at = db.Column(db.DateTime, nullable=True)  # 48h after approval

    # Dispense tracking — set by Petrol Bunk on confirm
    dispense_status = db.Column(db.String(20), nullable=False, default='PENDING')  # PENDING, DISPENSED
    dispensed_litres = db.Column(db.Numeric(8, 2), nullable=True)
    dispensed_at = db.Column(db.DateTime, nullable=True)
    dispensed_by_bunk_id = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=True)

    created_at = db.Column(db.DateTime, default=datetime.utcnow, nullable=False)
    updated_at = db.Column(db.DateTime, default=datetime.utcnow, onupdate=datetime.utcnow, nullable=False)

    # Relationships
    driver = db.relationship('User', foreign_keys=[driver_id], backref=db.backref('fuel_tickets', lazy='dynamic'))
    bus = db.relationship('Bus', foreign_keys=[bus_id], backref=db.backref('fuel_tickets', lazy='dynamic'))
    reviewer = db.relationship('User', foreign_keys=[reviewed_by])
    dispensed_by_bunk = db.relationship('User', foreign_keys=[dispensed_by_bunk_id])

    def generate_qr_token(self):
        """Generates a unique secure QR token and sets 48-hour expiry. Call after approval."""
        self.qr_token = f"QTK-{datetime.utcnow().year}-{uuid.uuid4().hex}"
        self.qr_expires_at = datetime.utcnow() + timedelta(hours=48)
        self.dispense_status = 'PENDING'

    def is_qr_valid(self):
        """Returns True if QR token exists, is not expired, and not already dispensed."""
        if not self.qr_token:
            return False
        if self.dispense_status == 'DISPENSED':
            return False
        if self.qr_expires_at and datetime.utcnow() > self.qr_expires_at:
            return False
        return True

    def to_dict(self):
        return {
            'id': self.id,
            'ticket_number': self.ticket_number,
            'driver_id': self.driver_id,
            'driver_name': self.driver.full_name if self.driver else None,
            'driver_username': self.driver.username if self.driver else None,
            'driver_phone': self.driver.phone_number if self.driver else None,
            'bus_id': self.bus_id,
            'bus_number': self.bus.bus_number if self.bus else None,
            'bus_registration': self.bus.registration_number if self.bus else None,
            'fuel_tank_capacity': float(self.bus.fuel_tank_capacity) if self.bus and self.bus.fuel_tank_capacity else None,
            'fuel_type': self.fuel_type,
            'requested_litres': float(self.requested_litres) if self.requested_litres is not None else 0.0,
            'approved_litres': float(self.requested_litres) if self.requested_litres is not None else 0.0,
            'reason': self.reason,
            'odometer_reading': float(self.odometer_reading) if self.odometer_reading is not None else 0.0,
            'status': self.status,
            'reviewed_by': self.reviewed_by,
            'reviewer_name': self.reviewer.full_name if self.reviewer else None,
            'reviewed_at': format_iso_utc(self.reviewed_at),
            'reviewed_at_ist': format_ist_datetime(self.reviewed_at),
            'rejection_reason': self.rejection_reason,
            # QR token fields — only expose qr_token to the driver who owns the ticket
            'qr_token': self.qr_token,
            'qr_expires_at': format_iso_utc(self.qr_expires_at),
            'qr_expires_at_ist': format_ist_datetime(self.qr_expires_at),
            'qr_is_valid': self.is_qr_valid(),
            # Dispense tracking
            'dispense_status': self.dispense_status or 'PENDING',
            'dispensed_litres': float(self.dispensed_litres) if self.dispensed_litres is not None else None,
            'dispensed_at': format_iso_utc(self.dispensed_at),
            'dispensed_at_ist': format_ist_datetime(self.dispensed_at),
            'dispensed_by_bunk_id': self.dispensed_by_bunk_id,
            'dispensed_by_station': self.dispensed_by_bunk.full_name if self.dispensed_by_bunk else None,
            'created_at': format_iso_utc(self.created_at),
            'created_at_ist': format_ist_datetime(self.created_at),
            'updated_at': format_iso_utc(self.updated_at),
            'formatted_date': format_ist_date(self.created_at),
            'formatted_time': format_ist_time(self.created_at),
            'formatted_datetime': format_ist_datetime(self.created_at)
        }
