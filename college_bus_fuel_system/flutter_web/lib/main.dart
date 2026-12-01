import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'screens/admin_dashboard_screen.dart';
import 'screens/analytics_reports_screen.dart';
import 'screens/audit_logs_screen.dart';
import 'screens/bunk_dashboard_screen.dart';
import 'screens/driver_bills_screen.dart';
import 'screens/driver_dashboard_screen.dart';
import 'screens/driver_my_bills_screen.dart';
import 'screens/fleet_management_screen.dart';
import 'screens/fuel_detail_review_screen.dart';
import 'screens/fuel_requests_screen.dart';
import 'screens/fuel_tickets_screen.dart';
import 'screens/initial_setup_screen.dart';
import 'screens/login_screen.dart';
import 'screens/raise_fuel_ticket_screen.dart';
import 'screens/submit_fuel_bill_screen.dart';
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
  int? _submitTicketId;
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
      if (route != '/submit-bill') _submitTicketId = null;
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
      if (_currentRoute != '/submit-bill') {
        _submitTicketId = null;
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
        _submitTicketId = null;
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
      _submitTicketId = null;
    }

    // Petrol Bunk Operator gets dedicated full-screen portal (main dashboard, no back arrow)
    if (auth.isBunk) {
      return const BunkDashboardScreen();
    }

    // Admin & Driver share the GM University Maroon Sidebar/Header Shell
    Widget body;
    if (auth.isDriver) {
      switch (_currentRoute) {
        case '/raise-ticket':
          body = RaiseFuelTicketScreen(
            onBack: _goBack,
            onProceedToSubmitBill: (ticketId) {
              setState(() {
                _submitTicketId = ticketId;
                if (_history.isEmpty || _history.last != '/submit-bill') {
                  _history.add('/submit-bill');
                }
                _currentRoute = '/submit-bill';
              });
            },
          );
          break;
        case '/submit-bill':
          body = SubmitFuelBillScreen(
            onBack: _goBack,
            preselectedTicketId: _submitTicketId,
            onSuccessNavigateToBills: () => _navigate('/my-bills'),
            onGoRaiseTicket: () => _navigate('/raise-ticket'),
          );
          break;
        case '/my-bills':
        case '/driver-bills':
          body = DriverMyBillsScreen(onBack: _goBack);
          break;
        case '/':
        default:
          body = const DriverDashboardScreen();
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
