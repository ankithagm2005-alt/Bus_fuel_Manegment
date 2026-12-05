import '../constants/bus_routes.dart';
import '../db.dart';
import '../utils/auth_helpers.dart';
import '../utils/date_utils.dart';

class StudentSchemaService {
  static String? _parseTimeToSql24h(String rawTime) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)$', caseSensitive: false).firstMatch(rawTime.trim());
    if (m == null) return null;
    var hour = int.parse(m.group(1)!);
    final minute = int.parse(m.group(2)!);
    final meridiem = m.group(3)!.toUpperCase();
    if (meridiem == 'AM') {
      if (hour == 12) hour = 0;
    } else if (hour != 12) {
      hour += 12;
    }
    return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}:00';
  }

  static Future<void> ensureInitialized() async {
    await DB.execute('''
      CREATE TABLE IF NOT EXISTS bus_routes (
        id INT AUTO_INCREMENT PRIMARY KEY,
        route_name VARCHAR(120) NOT NULL UNIQUE,
        direction VARCHAR(80) NOT NULL DEFAULT 'Campus Loop',
        is_active TINYINT(1) NOT NULL DEFAULT 1,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ''');

    await DB.execute('''
      CREATE TABLE IF NOT EXISTS route_stops (
        id INT AUTO_INCREMENT PRIMARY KEY,
        route_id INT NOT NULL,
        stop_order INT NOT NULL,
        stop_name VARCHAR(150) NOT NULL,
        default_arrival_time TIME NULL,
        UNIQUE KEY uq_route_stop_order (route_id, stop_order),
        INDEX ix_route_stops_name (stop_name),
        CONSTRAINT fk_route_stops_route FOREIGN KEY (route_id) REFERENCES bus_routes(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ''');

    await DB.execute('''
      CREATE TABLE IF NOT EXISTS bus_schedules (
        id INT AUTO_INCREMENT PRIMARY KEY,
        bus_id INT NOT NULL,
        route_id INT NOT NULL,
        shift_period VARCHAR(16) NOT NULL,
        shift_number TINYINT NOT NULL,
        is_active TINYINT(1) NOT NULL DEFAULT 1,
        created_by INT NULL,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        UNIQUE KEY uq_bus_shift (bus_id, shift_period, shift_number),
        INDEX ix_bs_route_shift (route_id, shift_period, shift_number),
        CONSTRAINT fk_bs_bus FOREIGN KEY (bus_id) REFERENCES buses(id) ON DELETE RESTRICT,
        CONSTRAINT fk_bs_route FOREIGN KEY (route_id) REFERENCES bus_routes(id) ON DELETE RESTRICT,
        CONSTRAINT fk_bs_creator FOREIGN KEY (created_by) REFERENCES users(id) ON DELETE SET NULL
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ''');

    await DB.execute('''
      CREATE TABLE IF NOT EXISTS bus_schedule_stop_times (
        id INT AUTO_INCREMENT PRIMARY KEY,
        schedule_id INT NOT NULL,
        route_stop_id INT NOT NULL,
        arrival_time TIME NOT NULL,
        UNIQUE KEY uq_sched_stop (schedule_id, route_stop_id),
        CONSTRAINT fk_bsst_schedule FOREIGN KEY (schedule_id) REFERENCES bus_schedules(id) ON DELETE CASCADE,
        CONSTRAINT fk_bsst_stop FOREIGN KEY (route_stop_id) REFERENCES route_stops(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ''');

    await DB.execute('''
      CREATE TABLE IF NOT EXISTS student_profiles (
        user_id INT PRIMARY KEY,
        selected_stop_name VARCHAR(150) NULL,
        updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        CONSTRAINT fk_student_profile_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ''');

    // Sync the 12 canonical routes & stops from BusRouteCatalog idempotently
    final timeSuffixRe = RegExp(r'^(.*?)\s*[–-]\s*(\d{1,2}:\d{2}\s*(?:AM|PM))$', caseSensitive: false);
    for (final entry in BusRouteCatalog.routes.entries) {
      final routeName = entry.key;
      final rawStops = entry.value;

      await DB.execute(
        'INSERT IGNORE INTO bus_routes (route_name, direction, is_active) VALUES (:rn, :dir, 1)',
        {'rn': routeName, 'dir': 'GMIT Campus Route'},
      );

      final routeRow = await DB.queryOne('SELECT id FROM bus_routes WHERE route_name = :rn', {'rn': routeName});
      if (routeRow == null) continue;
      final routeId = int.parse(routeRow['id'].toString());

      final existingStops = await DB.queryOne(
        'SELECT COUNT(*) as cnt FROM route_stops WHERE route_id = :rid',
        {'rid': routeId},
      );
      final stopsCount = int.tryParse(existingStops?['cnt']?.toString() ?? '0') ?? 0;
      if (stopsCount == 0) {
        final parts = rawStops.split('→').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
        for (var i = 0; i < parts.length; i++) {
          final segment = parts[i];
          String stopName = segment;
          String? sqlTime;
          final match = timeSuffixRe.firstMatch(segment);
          if (match != null) {
            stopName = match.group(1)!.trim();
            sqlTime = _parseTimeToSql24h(match.group(2)!);
          }
          await DB.execute(
            'INSERT IGNORE INTO route_stops (route_id, stop_order, stop_name, default_arrival_time) '
            'VALUES (:rid, :ord, :sn, :tm)',
            {
              'rid': routeId,
              'ord': i + 1,
              'sn': stopName,
              'tm': sqlTime,
            },
          );
        }
      }
    }

    // Add optional route_id FK on buses table if not already present (links BUS -> ROUTE formally)
    final busRouteIdCol = await DB.queryOne(
      "SELECT column_name FROM information_schema.columns "
      "WHERE table_schema = DATABASE() AND table_name = 'buses' AND column_name = 'route_id'",
    );
    if (busRouteIdCol == null) {
      await DB.execute(
        'ALTER TABLE buses ADD COLUMN route_id INT NULL AFTER assigned_driver_id, '
        'ADD INDEX ix_buses_route_id (route_id), '
        'ADD CONSTRAINT fk_buses_route FOREIGN KEY (route_id) REFERENCES bus_routes(id) ON DELETE SET NULL',
      );
    }
    await DB.execute('''
      UPDATE buses b
      INNER JOIN bus_routes br ON br.route_name = b.bus_route
      SET b.route_id = br.id
      WHERE b.bus_route IS NOT NULL AND (b.route_id IS NULL OR b.route_id != br.id)
    ''');

    // Ensure at least one active Student account exists for Student Portal testing
    final studentCountRow = await DB.queryOne("SELECT COUNT(*) as cnt FROM users WHERE role = 'STUDENT'");
    final studentCount = int.tryParse(studentCountRow?['cnt']?.toString() ?? '0') ?? 0;
    if (studentCount == 0) {
      final now = IstDateUtils.nowUtc();
      final nowStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
      final hash = AuthHelpers.hashPassword('Student@2026');
      await DB.execute(
        'INSERT IGNORE INTO users (username, email, password_hash, full_name, phone_number, role, is_active, created_at, updated_at) '
        'VALUES (:u, :e, :h, :fn, :pn, :r, 1, :ca, :ua)',
        {
          'u': 'student_demo',
          'e': 'student@gmu.ac.in',
          'h': hash,
          'fn': 'Aarav Sharma (Student)',
          'pn': '+91 98450 22001',
          'r': 'STUDENT',
          'ca': nowStr,
          'ua': nowStr,
        },
      );
    }

    // Ensure every STUDENT user has a student_profiles row
    await DB.execute('''
      INSERT IGNORE INTO student_profiles (user_id, selected_stop_name)
      SELECT id, NULL FROM users WHERE role = 'STUDENT'
    ''');
  }
}
