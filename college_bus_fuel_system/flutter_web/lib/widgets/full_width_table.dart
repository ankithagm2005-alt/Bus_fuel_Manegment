import 'package:flutter/material.dart';
import '../theme/gmu_theme.dart';

/// Wraps a [DataTable] with consistent GM University styling so columns stay
/// properly aligned and readable without clipping the rightmost Actions column.
class FullWidthTable extends StatelessWidget {
  final Widget child;

  const FullWidthTable({super.key, required this.child});

  static const TextStyle headerTextStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w800,
    color: GmuColors.slate600,
    letterSpacing: 0.4,
  );

  @override
  Widget build(BuildContext context) {
    return DataTableTheme(
      data: DataTableThemeData(
        headingRowColor: WidgetStateProperty.all(GmuColors.slate50),
        headingRowHeight: 44,
        dataRowMinHeight: 54,
        dataRowMaxHeight: 64,
        columnSpacing: 18,
        horizontalMargin: 16,
        dividerThickness: 1,
        headingTextStyle: headerTextStyle,
        dataTextStyle: const TextStyle(fontSize: 12.5, color: GmuColors.slate800),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: child,
            ),
          );
        },
      ),
    );
  }
}
