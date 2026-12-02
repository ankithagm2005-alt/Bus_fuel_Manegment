import 'package:flutter/material.dart';
import '../theme/gmu_theme.dart';

class StatCard extends StatelessWidget {
  final String title;
  final String value;
  final String? subtitle;
  final IconData? icon;
  final String color; // blue, amber, emerald, rose, indigo

  const StatCard({
    super.key,
    required this.title,
    required this.value,
    this.subtitle,
    this.icon,
    this.color = 'blue',
  });

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;
    Color border;
    switch (color) {
      case 'amber':
        bg = GmuColors.amber50;
        fg = GmuColors.amber800;
        border = GmuColors.amber200;
        break;
      case 'emerald':
        bg = GmuColors.emerald50;
        fg = GmuColors.emerald700;
        border = GmuColors.emerald200;
        break;
      case 'rose':
        bg = GmuColors.rose50;
        fg = GmuColors.rose700;
        border = GmuColors.rose200;
        break;
      case 'indigo':
        bg = const Color(0xFFEEF2FF);
        fg = const Color(0xFF4338CA);
        border = const Color(0xFFC7D2FE);
        break;
      case 'blue':
      default:
        bg = GmuColors.blue50;
        fg = GmuColors.blue700;
        border = GmuColors.blue200;
        break;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: GmuColors.slate200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: GmuColors.slate500,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 28,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: GmuColors.slate900,
                      ),
                    ),
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: GmuColors.slate500,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (icon != null)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: border),
              ),
              child: Icon(icon, size: 20, color: fg),
            ),
        ],
      ),
    );
  }
}
