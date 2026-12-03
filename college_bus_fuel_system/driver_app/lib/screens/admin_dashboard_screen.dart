import 'package:flutter/material.dart';
import 'analytics_reports_screen.dart';

class AdminDashboardScreen extends StatelessWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const AnalyticsReportsScreen(embedded: true);
  }
}
