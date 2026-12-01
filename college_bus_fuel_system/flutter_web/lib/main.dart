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
  String _currentRoute = '/';
  bool _showInitialSetup = false;
  int? _reviewRecordId;
  int? _submitTicketId;

  void _navigate(String route) {
    setState(() {
      _currentRoute = route;
      if (!route.startsWith('/requests/')) _reviewRecordId = null;
      if (route != '/submit-bill') _submitTicketId = null;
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
      if (_showInitialSetup) {
        return InitialSetupScreen(
          onBackToLogin: () => setState(() => _showInitialSetup = false),
        );
      }
      return LoginScreen(
        onGoInitialSetup: () => setState(() => _showInitialSetup = true),
      );
    }

    // Petrol Bunk Operator gets dedicated full-screen portal
    if (auth.isBunk) {
      return const BunkDashboardScreen();
    }

    // Admin & Driver share the GM University Maroon Sidebar/Header Shell
    Widget body;
    if (auth.isDriver) {
      switch (_currentRoute) {
        case '/raise-ticket':
          body = RaiseFuelTicketScreen(
            onProceedToSubmitBill: (ticketId) {
              setState(() {
                _submitTicketId = ticketId;
                _currentRoute = '/submit-bill';
              });
            },
          );
          break;
        case '/submit-bill':
          body = SubmitFuelBillScreen(
            preselectedTicketId: _submitTicketId,
            onSuccessNavigateToBills: () => _navigate('/my-bills'),
            onGoRaiseTicket: () => _navigate('/raise-ticket'),
          );
          break;
        case '/my-bills':
        case '/driver-bills':
          body = const DriverMyBillsScreen();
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
          onBack: () => _navigate('/requests'),
        );
      } else {
        switch (_currentRoute) {
          case '/tickets':
            body = const FuelTicketsScreen();
            break;
          case '/requests':
            body = FuelRequestsScreen(
              onReviewRecord: (id) {
                setState(() {
                  _reviewRecordId = id;
                  _currentRoute = '/requests/$id';
                });
              },
            );
            break;
          case '/drivers':
            body = const DriverBillsScreen();
            break;
          case '/fleet':
            body = const FleetManagementScreen();
            break;
          case '/users':
            body = const UserManagementScreen();
            break;
          case '/analytics':
            body = const AnalyticsReportsScreen();
            break;
          case '/audit':
            body = const AuditLogsScreen();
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
