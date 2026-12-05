import 'package:mysql_client/mysql_client.dart';
import 'config.dart';

class DB {
  static late final MySQLConnectionPool _pool;
  static bool _initialized = false;

  static Future<void> init() async {
    if (_initialized) return;

    _pool = MySQLConnectionPool(
      host: AppConfig.mysqlHost,
      port: AppConfig.mysqlPort,
      userName: AppConfig.mysqlUser,
      password: AppConfig.mysqlPassword,
      maxConnections: 10,
      databaseName: AppConfig.mysqlDatabase,
      secure: AppConfig.mysqlSsl,
    );

    // Test connection
    final res = await _pool.execute('SELECT 1;');
    if (res.rows.isEmpty) {
      throw Exception('Failed to connect to MySQL database: ${AppConfig.mysqlDatabase}');
    }

    _initialized = true;
    print('[Dart DB] Successfully connected to MySQL database: ${AppConfig.mysqlDatabase} (${AppConfig.mysqlHost}:${AppConfig.mysqlPort})');
  }

  static MySQLConnectionPool get pool {
    if (!_initialized) {
      throw StateError('DB is not initialized. Call DB.init() first.');
    }
    return _pool;
  }

  /// Executes a query/statement and returns IResultSet
  static Future<IResultSet> query(String sql, [Map<String, dynamic>? params]) async {
    return await pool.execute(sql, params);
  }

  /// Executes an update/insert/delete statement
  static Future<IResultSet> execute(String sql, [Map<String, dynamic>? params]) async {
    return await pool.execute(sql, params);
  }

  /// Helper to return rows as list of Map<String, dynamic>
  static Future<List<Map<String, dynamic>>> queryRows(String sql, [Map<String, dynamic>? params]) async {
    final result = await pool.execute(sql, params);
    return result.rows.map((r) => r.assoc()).toList();
  }

  /// Helper to return single row as Map<String, dynamic> or null
  static Future<Map<String, dynamic>?> queryOne(String sql, [Map<String, dynamic>? params]) async {
    final rows = await queryRows(sql, params);
    if (rows.isEmpty) return null;
    return rows.first;
  }

  /// Closes database pool cleanly
  static Future<void> close() async {
    if (_initialized) {
      await _pool.close();
      _initialized = false;
      print('[Dart DB] Connection pool closed.');
    }
  }
}
