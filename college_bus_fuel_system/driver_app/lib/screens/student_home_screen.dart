import 'package:flutter/material.dart';

/// Clean Student landing screen displaying the Bus Route entry button
/// before opening the Bus Route schedule & timetable screen.
class StudentHomeScreen extends StatelessWidget {
  final VoidCallback onOpenBusRoute;

  const StudentHomeScreen({
    super.key,
    required this.onOpenBusRoute,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Align(
        alignment: Alignment.topLeft,
        child: Material(
          color: const Color(0xFFFFF1F1),
          borderRadius: BorderRadius.circular(24),
          child: InkWell(
            onTap: onOpenBusRoute,
            borderRadius: BorderRadius.circular(24),
            hoverColor: const Color(0xFFFFE5E7),
            splashColor: const Color(0x1AE53935),
            child: Container(
              width: 172,
              height: 172,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: const Color(0xFFF1BFC3),
                  width: 1.5,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: const BoxDecoration(
                      color: Color(0xFFFAD4D8),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.directions_bus,
                      color: Color(0xFFE53935),
                      size: 34,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Bus Route',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF1A1A1A),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
