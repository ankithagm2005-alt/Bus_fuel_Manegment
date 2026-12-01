import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:college_bus_fuel_web/main.dart';
import 'package:college_bus_fuel_web/services/auth_provider.dart';

void main() {
  testWidgets('App renders smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AuthProvider(),
        child: const GmuFuelWebApp(),
      ),
    );
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
