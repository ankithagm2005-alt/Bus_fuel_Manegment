import uuid
from datetime import datetime
from flask import Blueprint, request, jsonify
from flask_jwt_extended import jwt_required
from app.models.fuel_ticket import FuelTicket
from app.models.bus import Bus
from app.models.user import User
from app.extensions import db
from app.utils.auth_helpers import get_current_authenticated_user, role_required, log_audit_action
from app.utils.timezone_helpers import utc_now, ist_now

ticket_bp = Blueprint('tickets', __name__, url_prefix='/api/tickets')

@ticket_bp.route('', methods=['POST'])
@jwt_required()
@role_required('DRIVER')
def raise_fuel_ticket():
    """
    Driver raises a new fuel ticket.
    Validates bus assignment, fuel type compatibility, and tank capacity limits.
    """
    driver = get_current_authenticated_user()
    data = request.get_json() or {}

    # 1. Bus resolution
    bus_id = data.get('bus_id')
    if not bus_id:
        # Auto-detect from driver's assigned bus
        assigned = Bus.query.filter_by(assigned_driver_id=driver.id, status='ACTIVE').first()
        if not assigned:
            return jsonify({'error': 'No active bus is currently assigned to your driver account.'}), 400
        bus = assigned
    else:
        bus = Bus.query.get(int(bus_id))
        if not bus:
            return jsonify({'error': f'Bus with ID {bus_id} not found.'}), 404

    # 2. Fuel type validation (Correction #2)
    submitted_fuel_type = (data.get('fuel_type') or bus.fuel_type or 'DIESEL').strip().upper()
    bus_expected_fuel = (bus.fuel_type or 'DIESEL').strip().upper()
    if submitted_fuel_type != bus_expected_fuel:
        return jsonify({
            'error': f"Incompatible fuel type '{submitted_fuel_type}'. Bus #{bus.bus_number} requires {bus_expected_fuel}."
        }), 400

    # 3. Fuel quantity validation (Correction #3)
    try:
        requested_litres = float(data.get('requested_litres', 0))
    except (ValueError, TypeError):
        return jsonify({'error': 'Invalid fuel quantity. Please enter a valid number of litres.'}), 400

    if requested_litres <= 0:
        return jsonify({'error': 'Requested fuel quantity must be greater than 0 litres.'}), 400

    tank_capacity = float(bus.fuel_tank_capacity) if bus.fuel_tank_capacity else 200.0
    if requested_litres > tank_capacity:
        return jsonify({
            'error': f"Requested quantity ({requested_litres}L) exceeds fuel tank capacity of Bus #{bus.bus_number} ({tank_capacity}L)."
        }), 400

    # 4. Reason validation
    reason = (data.get('reason') or '').strip()
    if not reason:
        return jsonify({'error': 'Please provide a reason for the fuel request (e.g. campus route, field trip).'}), 400

    # 5. Odometer reading validation
    try:
        odometer_reading = float(data.get('odometer_reading', bus.current_odometer or 0))
    except (ValueError, TypeError):
        return jsonify({'error': 'Invalid odometer reading.'}), 400

    if odometer_reading < 0:
        return jsonify({'error': 'Odometer reading cannot be negative.'}), 400

    # 6. Generate institutional ticket number
    ticket_num = f"TK-{ist_now().year}-{uuid.uuid4().hex[:6].upper()}"

    new_ticket = FuelTicket(
        ticket_number=ticket_num,
        driver_id=driver.id,
        bus_id=bus.id,
        fuel_type=submitted_fuel_type,
        requested_litres=requested_litres,
        reason=reason,
        odometer_reading=odometer_reading,
        status='PENDING',
        created_at=utc_now(),
        updated_at=utc_now()
    )

    db.session.add(new_ticket)
    db.session.commit()

    log_audit_action(
        actor_user=driver,
        action='FUEL_TICKET_RAISED',
        entity_type='FUEL_TICKET',
        entity_id=new_ticket.id,
        new_state=new_ticket.to_dict(),
        details=f"Driver {driver.full_name} raised fuel ticket {ticket_num} for Bus #{bus.bus_number} ({requested_litres}L {submitted_fuel_type})."
    )

    return jsonify({
        'message': f'Fuel ticket {ticket_num} raised successfully and submitted to Vice-Chancellor for approval.',
        'ticket': new_ticket.to_dict()
    }), 201

@ticket_bp.route('', methods=['GET'])
@jwt_required()
def list_tickets():
    """
    Lists fuel tickets.
    Drivers see only their own tickets.
    VC and Admin can see all tickets (supports ?status= filter).
    """
    user = get_current_authenticated_user()
    if not user:
        return jsonify({'error': 'Unauthorized'}), 401

    query = FuelTicket.query

    if user.role == 'DRIVER':
        query = query.filter_by(driver_id=user.id)
    else:
        # VC / Admin can filter by driver_id or bus_id
        driver_id = request.args.get('driver_id')
        if driver_id:
            query = query.filter_by(driver_id=int(driver_id))
        bus_id = request.args.get('bus_id')
        if bus_id:
            query = query.filter_by(bus_id=int(bus_id))

    status_filter = request.args.get('status')
    if status_filter:
        statuses = [s.strip().upper() for s in status_filter.split(',') if s.strip()]
        if len(statuses) == 1:
            query = query.filter_by(status=statuses[0])
        elif len(statuses) > 1:
            query = query.filter(FuelTicket.status.in_(statuses))

    tickets = query.order_by(FuelTicket.created_at.desc()).all()
    return jsonify({'tickets': [t.to_dict() for t in tickets]}), 200

@ticket_bp.route('/driver-status', methods=['GET'])
@jwt_required()
@role_required('DRIVER')
def get_driver_ticket_status():
    """
    Returns categorized ticket status for the logged-in driver.
    Used by frontend to enforce mandatory approved ticket before bill submission.
    """
    driver = get_current_authenticated_user()

    # Available approved tickets that have not yet had a bill submitted
    approved_tickets = FuelTicket.query.filter_by(
        driver_id=driver.id,
        status='APPROVED'
    ).order_by(FuelTicket.reviewed_at.desc(), FuelTicket.created_at.desc()).all()

    # Pending tickets waiting for VC
    pending_tickets = FuelTicket.query.filter_by(
        driver_id=driver.id,
        status='PENDING'
    ).order_by(FuelTicket.created_at.desc()).all()

    # Latest rejected ticket (if any)
    rejected_tickets = FuelTicket.query.filter_by(
        driver_id=driver.id,
        status='REJECTED'
    ).order_by(FuelTicket.reviewed_at.desc(), FuelTicket.created_at.desc()).all()

    latest_rejected = rejected_tickets[0] if rejected_tickets else None

    return jsonify({
        'can_submit_bill': len(approved_tickets) > 0,
        'has_approved': len(approved_tickets) > 0,
        'has_pending': len(pending_tickets) > 0,
        'has_rejected': len(rejected_tickets) > 0,
        'approved_tickets': [t.to_dict() for t in approved_tickets],
        'pending_tickets': [t.to_dict() for t in pending_tickets],
        'latest_rejected': latest_rejected.to_dict() if latest_rejected else None,
        'latest_rejected_reason': latest_rejected.rejection_reason if latest_rejected else None
    }), 200

@ticket_bp.route('/<int:ticket_id>', methods=['GET'])
@jwt_required()
def get_ticket_detail(ticket_id):
    """Retrieves full details of a specific fuel ticket."""
    user = get_current_authenticated_user()
    ticket = FuelTicket.query.get_or_404(ticket_id)

    if user.role == 'DRIVER' and ticket.driver_id != user.id:
        return jsonify({'error': 'Forbidden: You cannot view tickets submitted by other drivers.'}), 403

    return jsonify({'ticket': ticket.to_dict()}), 200

@ticket_bp.route('/<int:ticket_id>/approve', methods=['POST'])
@jwt_required()
def approve_ticket(ticket_id):
    """
    Vice-Chancellor (VC) approves a fuel ticket.
    Strictly restricted to VC role only (Admin has read-only access).
    """
    user = get_current_authenticated_user()
    if not user:
        return jsonify({'error': 'Authentication required. Please log in.'}), 401

    if user.role != 'VC':
        print(f"[AUTH ERROR] User {user.username} ({user.role}) attempted to approve ticket {ticket_id} without VC privileges.")
        return jsonify({
            'error': f"Forbidden: Only the Vice Chancellor (VC) has permission to approve fuel tickets. Currently authenticated as '{user.full_name}' ({user.role}). Please log in with a VC account (username: vc, password: VC#123)."
        }), 403

    ticket = FuelTicket.query.get_or_404(ticket_id)
    if ticket.status != 'PENDING':
        return jsonify({'error': f'Ticket cannot be approved because its current status is {ticket.status}.'}), 400

    prev_state = ticket.to_dict()
    ticket.status = 'APPROVED'
    ticket.reviewed_by = user.id
    ticket.reviewed_at = utc_now()
    ticket.updated_at = utc_now()
    ticket.rejection_reason = None

    # Generate QR token for petrol bunk scanning (48-hour validity)
    ticket.generate_qr_token()

    db.session.commit()

    log_audit_action(
        actor_user=user,
        action='FUEL_TICKET_APPROVED',
        entity_type='FUEL_TICKET',
        entity_id=ticket.id,
        previous_state=prev_state,
        new_state=ticket.to_dict(),
        details=f"Vice-Chancellor {user.full_name} approved fuel ticket {ticket.ticket_number} for {ticket.requested_litres}L (Bus #{ticket.bus.bus_number})."
    )

    return jsonify({
        'message': f'Fuel ticket {ticket.ticket_number} successfully approved.',
        'ticket': ticket.to_dict()
    }), 200

@ticket_bp.route('/<int:ticket_id>/reject', methods=['POST'])
@jwt_required()
def reject_ticket(ticket_id):
    """
    Vice-Chancellor (VC) rejects a fuel ticket.
    Strictly restricted to VC role only (Admin has read-only access).
    Requires a rejection reason.
    """
    user = get_current_authenticated_user()
    if not user:
        return jsonify({'error': 'Authentication required. Please log in.'}), 401

    if user.role != 'VC':
        print(f"[AUTH ERROR] User {user.username} ({user.role}) attempted to reject ticket {ticket_id} without VC privileges.")
        return jsonify({
            'error': f"Forbidden: Only the Vice Chancellor (VC) has permission to reject fuel tickets. Currently authenticated as '{user.full_name}' ({user.role}). Please log in with a VC account (username: vc, password: VC#123)."
        }), 403

    ticket = FuelTicket.query.get_or_404(ticket_id)
    if ticket.status != 'PENDING':
        return jsonify({'error': f'Ticket cannot be rejected because its current status is {ticket.status}.'}), 400

    data = request.get_json() or {}
    rejection_reason = (data.get('rejection_reason') or '').strip()
    if not rejection_reason:
        return jsonify({'error': 'A rejection reason is required to reject a fuel ticket.'}), 400

    prev_state = ticket.to_dict()
    ticket.status = 'REJECTED'
    ticket.reviewed_by = user.id
    ticket.reviewed_at = utc_now()
    ticket.updated_at = utc_now()
    ticket.rejection_reason = rejection_reason

    db.session.commit()

    log_audit_action(
        actor_user=user,
        action='FUEL_TICKET_REJECTED',
        entity_type='FUEL_TICKET',
        entity_id=ticket.id,
        previous_state=prev_state,
        new_state=ticket.to_dict(),
        details=f"Vice-Chancellor {user.full_name} rejected fuel ticket {ticket.ticket_number}. Reason: {rejection_reason}"
    )

    return jsonify({
        'message': f'Fuel ticket {ticket.ticket_number} has been rejected.',
        'ticket': ticket.to_dict()
    }), 200
