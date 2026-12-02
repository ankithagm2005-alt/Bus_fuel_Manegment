import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'screens/admin_dashboard_screen.dart';
import 'screens/analytics_reports_screen.dart';
import 'screens/audit_logs_screen.dart';
import 'screens/bunk_analytics_screen.dart';
import 'screens/bunk_dashboard_screen.dart';
import 'screens/bunk_scanned_bills_screen.dart';
import 'screens/driver_bills_screen.dart';
import 'screens/driver_dashboard_screen.dart';
import 'screens/driver_qr_code_screen.dart';
import 'screens/fleet_management_screen.dart';
import 'screens/fuel_detail_review_screen.dart';
import 'screens/fuel_requests_screen.dart';
import 'screens/fuel_tickets_screen.dart';
import 'screens/initial_setup_screen.dart';
import 'screens/login_screen.dart';
import 'screens/raise_fuel_ticket_screen.dart';
import 'screens/user_management_screen.dart';
import 'services/auth_provider.dart';
import 'theme/gmu_theme.dart';
import 'widgets/app_shell.dart';

void main() {
  runApp(
    ChangeNotifierProvider(
      create: (_) => AuthProvider()..init(),
      child: const GmuFuelWebApp(),
    ),
  );
}

class GmuFuelWebApp extends StatelessWidget {
  const GmuFuelWebApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GM University • Bus Fuel Management System',
      debugShowCheckedModeBanner: false,
      theme: GmuColors.buildTheme(),
      home: const _RootRouter(),
    );
  }
}

class _RootRouter extends StatefulWidget {
  const _RootRouter();

  @override
  State<_RootRouter> createState() => _RootRouterState();
}

class _RootRouterState extends State<_RootRouter> {
  final List<String> _history = ['/'];
  String _currentRoute = '/';
  bool _showInitialSetup = false;
  int? _reviewRecordId;
  int? _lastAuthUserId;

  void _navigate(String route) {
    if (route == _currentRoute) return;
    setState(() {
      if (route == '/') {
        _history
          ..clear()
          ..add('/');
      } else {
        if (_history.isEmpty) _history.add('/');
        _history.add(route);
      }
      _currentRoute = route;
      if (!route.startsWith('/requests/')) _reviewRecordId = null;
    });
  }

  void _goBack() {
    setState(() {
      if (_history.length > 1) {
        _history.removeLast();
        _currentRoute = _history.last;
      } else {
        _currentRoute = '/';
      }
      if (_currentRoute.startsWith('/requests/')) {
        _reviewRecordId = int.tryParse(_currentRoute.split('/').last);
      } else {
        _reviewRecordId = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    if (auth.initializing) {
      return const Scaffold(
        backgroundColor: GmuColors.maroonDark,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: GmuColors.gold),
              SizedBox(height: 14),
              Text('Loading GM University Fuel Portal...', style: TextStyle(color: GmuColors.gold, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      );
    }

    if (!auth.isAuthenticated) {
      if (_lastAuthUserId != null) {
        _lastAuthUserId = null;
        _currentRoute = '/';
        _history
          ..clear()
          ..add('/');
        _reviewRecordId = null;
      }
      if (_showInitialSetup) {
        return InitialSetupScreen(
          onBackToLogin: () => setState(() => _showInitialSetup = false),
        );
      }
      return LoginScreen(
        onGoInitialSetup: () => setState(() => _showInitialSetup = true),
      );
    }

    // Reset navigation stack when switching user accounts
    if (_lastAuthUserId != auth.user?.id) {
      _lastAuthUserId = auth.user?.id;
      _currentRoute = '/';
      _history
        ..clear()
        ..add('/');
      _reviewRecordId = null;
    }

    // Admin, Driver & Petrol Bunk share the GM University Maroon Sidebar/Header Shell
    Widget body;
    if (auth.isBunk) {
      switch (_currentRoute) {
        case '/bunk-bills':
          body = BunkScannedBillsScreen(onBack: _goBack);
          break;
        case '/bunk-analytics':
          body = BunkAnalyticsScreen(onBack: _goBack);
          break;
        case '/':
        default:
          body = BunkDashboardScreen(
            onOpenScannedBills: () => _navigate('/bunk-bills'),
          );
          break;
      }
    } else if (auth.isDriver) {
      switch (_currentRoute) {
        case '/raise-ticket':
          body = RaiseFuelTicketScreen(
            onBack: _goBack,
            onGoMyQr: () => _navigate('/my-qr'),
          );
          break;
        case '/my-qr':
          body = DriverQrCodeScreen(
            onBack: _goBack,
            onGoRaiseTicket: () => _navigate('/raise-ticket'),
          );
          break;
        case '/':
        default:
          body = DriverDashboardScreen(
            onOpenMyQr: () => _navigate('/my-qr'),
          );
          break;
      }
    } else {
      if (_currentRoute.startsWith('/requests/') && _reviewRecordId != null) {
        body = FuelDetailReviewScreen(
          recordId: _reviewRecordId!,
          onBack: _goBack,
        );
      } else {
        switch (_currentRoute) {
          case '/tickets':
            body = FuelTicketsScreen(onBack: _goBack);
            break;
          case '/requests':
            body = FuelRequestsScreen(
              onBack: _goBack,
              onReviewRecord: (id) {
                setState(() {
                  _reviewRecordId = id;
                  final target = '/requests/$id';
                  _history.add(target);
                  _currentRoute = target;
                });
              },
            );
            break;
          case '/drivers':
            body = DriverBillsScreen(onBack: _goBack);
            break;
          case '/fleet':
            body = FleetManagementScreen(onBack: _goBack);
            break;
          case '/users':
            body = UserManagementScreen(onBack: _goBack);
            break;
          case '/analytics':
            body = AnalyticsReportsScreen(onBack: _goBack);
            break;
          case '/audit':
            body = AuditLogsScreen(onBack: _goBack);
            break;
          case '/':
          default:
            body = const AdminDashboardScreen();
            break;
        }
      }
    }

    return AppShell(
      currentRoute: _currentRoute,
      onNavigate: _navigate,
      child: body,
    );
  }
}
