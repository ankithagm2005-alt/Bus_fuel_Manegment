import 'dart:io';

class AppConfig {
  static late final String mysqlHost;
  static late final int mysqlPort;
  static late final String mysqlUser;
  static late final String mysqlPassword;
  static late final String mysqlDatabase;

  static late final String jwtSecretKey;
  static late final int port;
  static late final String uploadFolder;
  static late final bool vcCanApprove;

  static void load() {
    final envMap = <String, String>{};

    // 1. Try reading .env file in dart_backend or parent directory
    final envPaths = [
      File('.env'),
      File('../.env'),
      File('dart_backend/.env'),
    ];

    for (final file in envPaths) {
      if (file.existsSync()) {
        final lines = file.readAsLinesSync();
        for (final line in lines) {
          final trimmed = line.trim();
          if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
          final eqIdx = trimmed.indexOf('=');
          if (eqIdx > 0) {
            final k = trimmed.substring(0, eqIdx).trim();
            final v = trimmed.substring(eqIdx + 1).trim();
            envMap[k] = v;
          }
        }
        break;
      }
    }

    // 2. Platform environment takes precedence over .env file
    String getVal(String key, String fallback) {
      return Platform.environment[key] ?? envMap[key] ?? fallback;
    }

    mysqlHost = getVal('MYSQL_HOST', '127.0.0.1');
    mysqlPort = int.tryParse(getVal('MYSQL_PORT', '3306')) ?? 3306;
    mysqlUser = getVal('MYSQL_USER', 'root');
    mysqlPassword = getVal('MYSQL_PASSWORD', '');
    mysqlDatabase = getVal('MYSQL_DATABASE', 'college_bus_fuel_db');

    jwtSecretKey = getVal('JWT_SECRET_KEY', 'jwt-college-fuel-auth-token-super-secure-key-2026');
    port = int.tryParse(getVal('PORT', '5000')) ?? 5000;
    
    // Resolve upload folder path safely relative to repository root
    final rawUpload = getVal('UPLOAD_FOLDER', 'uploads/bills');
    final scriptDir = Directory.current.path;
    if (Directory('$scriptDir/../backend/$rawUpload').existsSync()) {
      uploadFolder = Directory('$scriptDir/../backend/$rawUpload').absolute.path;
    } else if (Directory('$scriptDir/../backend/uploads/bills').existsSync()) {
      uploadFolder = Directory('$scriptDir/../backend/uploads/bills').absolute.path;
    } else {
      uploadFolder = Directory('$scriptDir/uploads/bills').absolute.path;
    }

    // Ensure uploads directory exists
    Directory(uploadFolder).createSync(recursive: true);

    vcCanApprove = false;
  }
}
