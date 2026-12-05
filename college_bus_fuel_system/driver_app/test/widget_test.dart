import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:college_bus_driver_app/main.dart';
import 'package:college_bus_driver_app/services/auth_provider.dart';

void main() {
  testWidgets('GM University app smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AuthProvider(),
        child: const GmuFuelWebApp(),
      ),
    );
    expect(find.byType(MaterialApp), findsOneWidget);
  });

  test('AuthUser deserialization test', () {
    final user = AuthUser.fromJson({
      'id': 2,
      'username': 'driver_rajesh',
      'email': 'rajesh@college.edu',
      'full_name': 'Rajesh Kumar (Demo)',
      'role': 'DRIVER',
    });
    expect(user.id, 2);
    expect(user.username, 'driver_rajesh');
    expect(user.role, 'DRIVER');

    final student = AuthUser.fromJson({
      'id': 9,
      'username': 'student_demo',
      'email': 'student@gmu.ac.in',
      'full_name': 'Aarav Sharma (Student)',
      'role': 'STUDENT',
    });
    expect(student.role, 'STUDENT');
  });
}
