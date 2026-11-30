import uuid
from datetime import datetime
from flask import Blueprint, request, jsonify
from flask_jwt_extended import jwt_required
from config import Config
from app.models.fuel_record import FuelRecord
from app.models.fuel_ticket import FuelTicket
from app.models.bus import Bus
from app.extensions import db
from app.services.file_storage_service import save_receipt_image, save_uploaded_bill
from app.services.mileage_service import calculate_record_mileage
from app.utils.auth_helpers import get_current_authenticated_user, role_required, log_audit_action
from app.utils.validators import validate_fuel_submission_data, check_odometer_warnings
from app.utils.timezone_helpers import utc_now, ist_now, format_ist_datetime

fuel_bp = Blueprint('fuel', __name__, url_prefix='/api/fuel')

@fuel_bp.route('/scan-receipt', methods=['POST'])
@jwt_required()
@role_required('DRIVER', 'ADMIN')
def scan_receipt():
    """
    Step 1: Driver uploads receipt image.
    Stores receipt photo securely and returns filename for submission.
    """
    if 'bill_image' not in request.files:
        return jsonify({'error': 'No bill_image file uploaded.'}), 400

    file = request.files['bill_image']
    try:
        try:
            filename = save_receipt_image(file)
        except Exception:
            saved = save_uploaded_bill(file)
            filename = saved['filename'] if isinstance(saved, dict) else saved
    except ValueError as e:
        return jsonify({'error': str(e)}), 400

    return jsonify({
        'message': 'Receipt uploaded successfully.',
        'bill_image_filename': filename
    }), 200

@fuel_bp.route('/submit', methods=['POST'])
@jwt_required()
@role_required('DRIVER')
def submit_fuel_entry():
    """
    Step 2: Submits verified fuel entry.
    Saves fuel record, computes sequential odometer mileage, and queues for approval.
    """
    driver = get_current_authenticated_user()
    data = request.get_json() or {}

    # Validate inputs
    val_errors = validate_fuel_submission_data(data)
    if val_errors:
        return jsonify({'error': 'Validation failed', 'details': val_errors}), 400

    # Mandatory Approved Fuel Ticket Validation (One Ticket - One Bill Rule)
    ticket_id = data.get('ticket_id')
    if not ticket_id:
        return jsonify({
            'error': 'An approved fuel ticket is required. You must raise a fuel ticket and get VC approval before submitting a fuel bill.'
        }), 400

    try:
        ticket_id = int(ticket_id)
    except (ValueError, TypeError):
        return jsonify({'error': 'Invalid ticket_id format.'}), 400

    ticket = FuelTicket.query.get(ticket_id)
    if not ticket or ticket.driver_id != driver.id:
        return jsonify({'error': 'Invalid fuel ticket. The specified ticket does not belong to your account.'}), 404

    if ticket.status == 'PENDING':
        return jsonify({'error': 'Your fuel ticket is waiting for VC approval.'}), 400

    if ticket.status == 'REJECTED':
        reason_msg = f" Reason: {ticket.rejection_reason}" if ticket.rejection_reason else ""
        return jsonify({'error': f'This fuel ticket was rejected by the Vice-Chancellor.{reason_msg} Please raise a new ticket.'}), 400

    if ticket.status == 'BILL_SUBMITTED':
        return jsonify({'error': f'Fuel ticket {ticket.ticket_number} has already been used for another fuel bill. Each ticket can only be used once.'}), 400

    if ticket.status != 'APPROVED':
        return jsonify({'error': f'Fuel ticket is in {ticket.status} status and cannot be used for bill submission.'}), 400

    # Ensure no race condition duplicate bill with same ticket_id
    existing_bill_for_ticket = FuelRecord.query.filter_by(ticket_id=ticket.id).first()
    if existing_bill_for_ticket:
        return jsonify({'error': f'Fuel ticket {ticket.ticket_number} has already been used for bill {existing_bill_for_ticket.reference_code}.'}), 400

    bus_id = int(data['bus_id'])
    bus = Bus.query.get(bus_id)
    if not bus:
        return jsonify({'error': f'Bus with ID {bus_id} not found.'}), 404

    # Ensure submitted bus matches ticket bus
    if bus_id != ticket.bus_id:
        return jsonify({'error': f'Bus mismatch: Ticket {ticket.ticket_number} was approved for Bus #{ticket.bus.bus_number}.'}), 400

    # Ensure bill image filename was provided
    bill_image_filename = data.get('bill_image_filename', '').strip()
    if not bill_image_filename:
        return jsonify({'error': 'bill_image_filename is required. Please upload bill receipt first.'}), 400

    fuel_litres = float(data['fuel_litres'])
    rate_per_litre = float(data['rate_per_litre'])
    total_cost = float(data['total_cost'])
    odometer_reading = float(data['odometer_reading'])
    fuel_station_name = data.get('fuel_station_name', 'IOC DEALERS, DSS FUEL SOUK').strip()

    # Fuel type handling: respect bus's configured fuel type
    submitted_fuel_type = data.get('fuel_type')
    fuel_type = (submitted_fuel_type or bus.fuel_type or 'DIESEL').upper()

    # Date parsing
    bill_date_raw = data.get('bill_date')
    if bill_date_raw:
        try:
            bill_date = datetime.fromisoformat(bill_date_raw.replace('Z', '+00:00')).replace(tzinfo=None)
        except Exception:
            bill_date = utc_now().replace(tzinfo=None)
    else:
        bill_date = utc_now().replace(tzinfo=None)

    # Create fuel record linked to ticket
    ref_code = f"FL-{ist_now().year}-{uuid.uuid4().hex[:6].upper()}"
    new_record = FuelRecord(
        reference_code=ref_code,
        ticket_id=ticket.id,
        bus_id=bus_id,
        driver_id=driver.id,
        fuel_litres=fuel_litres,
        rate_per_litre=rate_per_litre,
        total_cost=total_cost,
        odometer_reading=odometer_reading,
        fuel_station_name=fuel_station_name,
        fuel_type=fuel_type,
        bill_date=bill_date,
        bill_image_filename=bill_image_filename,
        status='PENDING'
    )
    db.session.add(new_record)

    # Atomically transition ticket status to BILL_SUBMITTED
    ticket.status = 'BILL_SUBMITTED'
    db.session.commit()

    # Compute sequential mileage
    calculate_record_mileage(new_record)
    db.session.commit()

    log_audit_action(
        actor_user=driver,
        action='FUEL_ENTRY_SUBMITTED',
        entity_type='FUEL_RECORD',
        entity_id=new_record.id,
        new_state=new_record.to_dict(),
        details=f"Driver {driver.full_name} submitted fuel record {ref_code} against approved Ticket {ticket.ticket_number} for Bus #{bus.bus_number} ({fuel_litres}L, Rs. {total_cost})."
    )

    return jsonify({
        'message': f'Fuel entry submitted successfully under Ticket {ticket.ticket_number} and queued for approval.',
        'fuel_record': new_record.to_dict()
    }), 201

@fuel_bp.route('/records', methods=['GET'])
@jwt_required()
def list_fuel_records():
    """Lists fuel records (Admin/VC see all; Driver sees only their own). Filterable by driver_id for Admin/VC."""
    current_user = get_current_authenticated_user()
    if not current_user:
        return jsonify({'error': 'Unauthorized'}), 401

    query = FuelRecord.query
    if current_user.role == 'DRIVER':
        query = query.filter_by(driver_id=current_user.id)
    else:
        # Admin or VC can filter by specific driver
        driver_id = request.args.get('driver_id')
        if driver_id:
            query = query.filter_by(driver_id=int(driver_id))

    status_filter = request.args.get('status')
    if status_filter:
        statuses = [s.strip().upper() for s in status_filter.split(',') if s.strip()]
        if len(statuses) == 1:
            query = query.filter_by(status=statuses[0])
        elif len(statuses) > 1:
            query = query.filter(FuelRecord.status.in_(statuses))

    bus_id = request.args.get('bus_id')
    if bus_id:
        query = query.filter_by(bus_id=int(bus_id))

    fuel_type_filter = request.args.get('fuel_type')
    if fuel_type_filter:
        query = query.filter_by(fuel_type=fuel_type_filter.upper())

    records = query.order_by(FuelRecord.created_at.desc()).all()
    return jsonify({'records': [r.to_dict() for r in records]}), 200

@fuel_bp.route('/records/<int:record_id>', methods=['GET'])
@jwt_required()
def get_fuel_record(record_id):
    """Retrieves full details of a specific fuel record."""
    current_user = get_current_authenticated_user()
    record = FuelRecord.query.get_or_404(record_id)

    # Driver can only view their own record
    if current_user.role == 'DRIVER' and record.driver_id != current_user.id:
        return jsonify({'error': 'Forbidden: You cannot view fuel records submitted by other drivers.'}), 403

    return jsonify({'fuel_record': record.to_dict()}), 200

@fuel_bp.route('/records/<int:record_id>/correct', methods=['PUT'])
@jwt_required()
@role_required('DRIVER')
def resubmit_corrected_record(record_id):
    """
    Driver resubmission after CORRECTION_REQUIRED.
    Updates corrected fields, recalculates mileage, and restores status to PENDING.
    """
    driver = get_current_authenticated_user()
    record = FuelRecord.query.get_or_404(record_id)

    if record.driver_id != driver.id:
        return jsonify({'error': 'Forbidden: You can only edit your own submissions.'}), 403

    if record.status != 'CORRECTION_REQUIRED':
        return jsonify({'error': f'Record is in {record.status} state. Corrections can only be made when CORRECTION_REQUIRED.'}), 400

    data = request.get_json() or {}
    prev_state = record.to_dict()

    if 'fuel_litres' in data:
        record.fuel_litres = float(data['fuel_litres'])
    if 'rate_per_litre' in data:
        record.rate_per_litre = float(data['rate_per_litre'])
    if 'total_cost' in data:
        record.total_cost = float(data['total_cost'])
    if 'odometer_reading' in data:
        record.odometer_reading = float(data['odometer_reading'])
    if 'fuel_station_name' in data:
        record.fuel_station_name = data['fuel_station_name'].strip()
    if 'fuel_type' in data:
        record.fuel_type = data['fuel_type'].strip().upper()
    if 'bill_image_filename' in data:
        record.bill_image_filename = data['bill_image_filename'].strip()

    # Reset status back to PENDING for review
    record.status = 'PENDING'
    record.updated_at = utc_now().replace(tzinfo=None)
    record.correction_notes = f"Resubmitted by driver on {format_ist_datetime(utc_now())}"

    db.session.commit()

    # Re-evaluate mileage
    calculate_record_mileage(record)
    db.session.commit()

    log_audit_action(
        actor_user=driver,
        action='RECORD_RESUBMITTED_AFTER_CORRECTION',
        entity_type='FUEL_RECORD',
        entity_id=record.id,
        previous_state=prev_state,
        new_state=record.to_dict(),
        details=f"Driver {driver.full_name} resubmitted corrected record #{record.reference_code}"
    )

    return jsonify({
        'message': 'Corrected fuel record successfully resubmitted for approval.',
        'fuel_record': record.to_dict()
    }), 200
