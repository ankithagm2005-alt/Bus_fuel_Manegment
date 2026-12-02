import 'package:flutter/material.dart';
import '../theme/gmu_theme.dart';

class StatusBadge extends StatelessWidget {
  final String status;
  final bool ticketMode;

  const StatusBadge({
    super.key,
    required this.status,
    this.ticketMode = false,
  });

  @override
  Widget build(BuildContext context) {
    final s = status.toUpperCase();
    Color bg;
    Color fg;
    Color border;
    IconData icon;
    String label;

    if (s == 'APPROVED') {
      bg = GmuColors.emerald50;
      fg = GmuColors.emerald700;
      border = GmuColors.emerald200;
      icon = Icons.check_circle_outline;
      label = 'Approved';
    } else if (s == 'REJECTED') {
      bg = GmuColors.rose50;
      fg = GmuColors.rose700;
      border = GmuColors.rose200;
      icon = Icons.cancel_outlined;
      label = 'Rejected';
    } else if (s == 'CORRECTION_REQUIRED') {
      bg = GmuColors.amber50;
      fg = GmuColors.amber800;
      border = GmuColors.amber200;
      icon = Icons.error_outline;
      label = 'Correction Needed';
    } else if (s == 'BILL_SUBMITTED') {
      bg = GmuColors.blue50;
      fg = GmuColors.blue800;
      border = GmuColors.blue200;
      icon = Icons.receipt_long;
      label = 'Bill Submitted';
    } else {
      if (ticketMode) {
        bg = GmuColors.amber50;
        fg = GmuColors.amber800;
        border = GmuColors.amber200;
        icon = Icons.schedule;
        label = 'Pending Admin Approval';
      } else {
        bg = GmuColors.blue50;
        fg = GmuColors.blue700;
        border = GmuColors.blue200;
        icon = Icons.schedule;
        label = 'Pending Review';
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 5),
          Text(
            label,
            softWrap: false,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
