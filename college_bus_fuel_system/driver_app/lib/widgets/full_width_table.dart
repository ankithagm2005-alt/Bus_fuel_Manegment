import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/gmu_theme.dart';

/// Renders a [DataTable] as a true 100%-width responsive table so columns span
/// the full card width cleanly on desktop (eliminating right-side whitespace)
/// while gracefully scrolling horizontally on narrow mobile screens.
class FullWidthTable extends StatelessWidget {
  final Widget child;

  const FullWidthTable({super.key, required this.child});

  static const TextStyle headerTextStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w800,
    color: GmuColors.slate600,
    letterSpacing: 0.4,
  );

  static const TextStyle dataTextStyle = TextStyle(
    fontSize: 12.5,
    color: GmuColors.slate800,
  );

  @override
  Widget build(BuildContext context) {
    if (child is! DataTable) {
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
          dataTextStyle: dataTextStyle,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              primary: false,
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

    final dt = child as DataTable;
    final cols = dt.columns;
    final rows = dt.rows;
    final Color headingBg =
        dt.headingRowColor?.resolve(<WidgetState>{}) ?? GmuColors.slate50;

    final columnWidths = <int, TableColumnWidth>{
      for (int i = 0; i < cols.length; i++)
        i: cols[i].numeric
            ? const IntrinsicColumnWidth(flex: 0.35)
            : const IntrinsicColumnWidth(flex: 1.0),
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final double minTableWidth = cols.length * 108.0;
        final double targetWidth = math.max(constraints.maxWidth, minTableWidth);

        return SingleChildScrollView(
          primary: false,
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: targetWidth,
            child: Table(
              columnWidths: columnWidths,
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              border: const TableBorder(
                horizontalInside: BorderSide(color: GmuColors.slate200, width: 1),
              ),
              children: [
                TableRow(
                  decoration: BoxDecoration(color: headingBg),
                  children: [
                    for (int i = 0; i < cols.length; i++)
                      Padding(
                        padding: EdgeInsets.only(
                          left: i == 0 ? 18 : 10,
                          right: i == cols.length - 1 ? 18 : 10,
                          top: 13,
                          bottom: 13,
                        ),
                        child: Align(
                          alignment: cols[i].numeric
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: DefaultTextStyle(
                            style: headerTextStyle,
                            child: cols[i].label,
                          ),
                        ),
                      ),
                  ],
                ),
                for (final row in rows)
                  TableRow(
                    decoration: BoxDecoration(
                      color: row.color?.resolve(<WidgetState>{}) ?? Colors.white,
                    ),
                    children: [
                      for (int i = 0; i < row.cells.length; i++)
                        _buildCell(
                          cell: row.cells[i],
                          isFirst: i == 0,
                          isLast: i == cols.length - 1,
                          isNumeric: i < cols.length ? cols[i].numeric : false,
                        ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCell({
    required DataCell cell,
    required bool isFirst,
    required bool isLast,
    required bool isNumeric,
  }) {
    final content = Container(
      constraints: const BoxConstraints(minHeight: 54),
      padding: EdgeInsets.only(
        left: isFirst ? 18 : 10,
        right: isLast ? 18 : 10,
        top: 10,
        bottom: 10,
      ),
      alignment: isNumeric ? Alignment.centerRight : Alignment.centerLeft,
      child: DefaultTextStyle(
        style: dataTextStyle,
        child: cell.child,
      ),
    );

    if (cell.onTap != null) {
      return InkWell(onTap: cell.onTap, child: content);
    }
    return content;
  }
}
