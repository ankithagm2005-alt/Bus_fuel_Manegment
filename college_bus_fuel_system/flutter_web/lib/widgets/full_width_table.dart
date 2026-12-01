import 'package:flutter/material.dart';

/// Wraps a [DataTable] so it always spans at least the full available width
/// on desktop while remaining horizontally scrollable on narrow screens.
class FullWidthTable extends StatelessWidget {
  final Widget child;

  const FullWidthTable({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: child,
          ),
        );
      },
    );
  }
}
