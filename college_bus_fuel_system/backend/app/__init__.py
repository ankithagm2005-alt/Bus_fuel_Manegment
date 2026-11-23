import os
from flask import Flask, jsonify
from flask_cors import CORS
from sqlalchemy import create_engine
from config import Config
from app.extensions import db, jwt
from app.routes import register_blueprints

def create_app(config_class=Config):
    app = Flask(__name__)
    app.config.from_object(config_class)

    # Establish database URI with safe fallback
    db_uri = config_class.get_database_uri()
    
    # Test connection if MySQL URI is configured
    if 'mysql' in db_uri:
        try:
            test_engine = create_engine(db_uri, connect_args={'connect_timeout': 3})
            with test_engine.connect() as conn:
                pass
            app.config['SQLALCHEMY_DATABASE_URI'] = db_uri
            print(f"[DB] Successfully connected to MySQL database: {config_class.MYSQL_DATABASE}")
        except Exception as e:
            fallback_uri = f"sqlite:///{config_class.SQLITE_PATH}"
            app.config['SQLALCHEMY_DATABASE_URI'] = fallback_uri
            print(f"[DB] Notice: MySQL connection could not be established ({e}). Gracefully falling back to SQLite ({config_class.SQLITE_PATH}) without losing any data.")
    else:
        app.config['SQLALCHEMY_DATABASE_URI'] = db_uri
        print(f"[DB] Using database: {app.config['SQLALCHEMY_DATABASE_URI']}")

    app.config['SQLALCHEMY_TRACK_MODIFICATIONS'] = False

    # Initialize extensions
    db.init_app(app)
    jwt.init_app(app)
    CORS(app, resources={r"/api/*": {"origins": "*"}}, supports_credentials=True)

    # Ensure secure upload directory exists
    os.makedirs(app.config['UPLOAD_FOLDER'], exist_ok=True)

    # Register blueprints
    register_blueprints(app)

    # JWT Error handlers
    @jwt.unauthorized_loader
    def unauthorized_callback(callback):
        return jsonify({'error': 'Missing or invalid Authorization header.'}), 401

    @jwt.invalid_token_loader
    def invalid_token_callback(callback):
        return jsonify({'error': 'Signature verification failed or token is malformed.'}), 401

    @jwt.expired_token_loader
    def expired_token_callback(jwt_header, jwt_payload):
        return jsonify({'error': 'Session token has expired. Please log in again.'}), 401

    # Safe table creation (preserves existing data, creates only missing tables)
    with app.app_context():
        db.create_all()

    # Health check route
    @app.route('/api/health', methods=['GET'])
    def health_check():
        from app.models.user import User
        admin_count = User.query.filter_by(role='ADMIN').count()
        return jsonify({
            'status': 'healthy',
            'service': 'College Bus Fuel Management System API',
            'needs_initial_setup': (admin_count == 0),
            'vc_can_approve': app.config.get('VC_CAN_APPROVE', False)
        }), 200

    # -------------------------------------------------------------------------
    # All-In-One Unified Port: Static Serving for Frontend & Driver App
    # -------------------------------------------------------------------------
    import mimetypes
    from flask import send_from_directory

    mimetypes.add_type('application/wasm', '.wasm')
    mimetypes.add_type('application/javascript', '.js')
    mimetypes.add_type('text/javascript', '.js')

    BASE_SYSTEM_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
    FRONTEND_DIST = os.path.join(BASE_SYSTEM_DIR, 'frontend', 'dist')
    DRIVER_APP_DIST = os.path.join(BASE_SYSTEM_DIR, 'driver_app', 'build', 'web')

    # 1. Driver App Web Routes (/driver and /driver/*)
    @app.route('/driver')
    @app.route('/driver/')
    def serve_driver_index():
        if os.path.exists(DRIVER_APP_DIST):
            return send_from_directory(DRIVER_APP_DIST, 'index.html')
        return "Driver App build not found. Please run: flutter build web --base-href /driver/", 404

    @app.route('/driver/<path:filename>')
    def serve_driver_static(filename):
        target_file = os.path.join(DRIVER_APP_DIST, filename)
        if os.path.exists(target_file) and os.path.isfile(target_file):
            return send_from_directory(DRIVER_APP_DIST, filename)
        return send_from_directory(DRIVER_APP_DIST, 'index.html')

    # 2. APK Download Route for Android Mobile Installation
    @app.route('/download/app.apk')
    @app.route('/download/gmu-bus-fuel.apk')
    def download_apk():
        apk_paths = [
            os.path.join(BASE_SYSTEM_DIR, 'GMU_Bus_Fuel.apk'),
            os.path.join(BASE_SYSTEM_DIR, 'frontend', 'android', 'app', 'build', 'outputs', 'apk', 'release', 'app-release.apk'),
            os.path.join(BASE_SYSTEM_DIR, 'frontend', 'android', 'app', 'build', 'outputs', 'apk', 'debug', 'app-debug.apk'),
        ]
        for p in apk_paths:
            if os.path.exists(p):
                return send_from_directory(
                    os.path.dirname(p), 
                    os.path.basename(p), 
                    as_attachment=True, 
                    download_name='GMU_Bus_Fuel.apk',
                    mimetype='application/vnd.android.package-archive'
                )
        return "APK build not found.", 404

    # 3. React Admin / VC Portal SPA Routes (/ and /*)
    @app.route('/', defaults={'path': ''})
    @app.route('/<path:path>')
    def serve_frontend(path):
        if path.startswith('api/'):
            return jsonify({'error': 'Endpoint not found'}), 404
        if path == 'driver' or path.startswith('driver/'):
            sub = path[7:] if path.startswith('driver/') else ''
            if not sub:
                return send_from_directory(DRIVER_APP_DIST, 'index.html')
            target_file = os.path.join(DRIVER_APP_DIST, sub)
            if os.path.exists(target_file) and os.path.isfile(target_file):
                return send_from_directory(DRIVER_APP_DIST, sub)
            return send_from_directory(DRIVER_APP_DIST, 'index.html')

        if os.path.exists(FRONTEND_DIST):
            file_path = os.path.join(FRONTEND_DIST, path)
            if path != '' and os.path.exists(file_path) and os.path.isfile(file_path):
                return send_from_directory(FRONTEND_DIST, path)
            return send_from_directory(FRONTEND_DIST, 'index.html')
        return "Frontend build not found. Please run npm run build in frontend directory.", 404

    return app
