from flask import Blueprint, jsonify
from flask_jwt_extended import jwt_required

bunk_bp = Blueprint('bunks', __name__, url_prefix='/api/bunks')

@bunk_bp.route('', methods=['GET'])
@jwt_required()
def list_bunks():
    """Bunk locations are captured directly on fuel records (fuel_station_name)."""
    return jsonify({'bunks': []}), 200
