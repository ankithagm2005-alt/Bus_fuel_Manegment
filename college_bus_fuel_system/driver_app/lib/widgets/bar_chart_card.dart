import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/gmu_theme.dart';

class BarChartItem {
  final String shortLabel;
  final String fullLabel;
  final double value;

  BarChartItem({
    required this.shortLabel,
    required this.fullLabel,
    required this.value,
  });
}

class GmuBarChartCard extends StatefulWidget {
  final String title;
  final String badgeText;
  final Color barColor;
  final List<BarChartItem> items;
  final String Function(double) yAxisFormatter;
  final String Function(double) tooltipFormatter;

  const GmuBarChartCard({
    super.key,
    required this.title,
    required this.badgeText,
    required this.barColor,
    required this.items,
    required this.yAxisFormatter,
    required this.tooltipFormatter,
  });

  @override
  State<GmuBarChartCard> createState() => _GmuBarChartCardState();
}

class _GmuBarChartCardState extends State<GmuBarChartCard> {
  int? _hoveredIndex;

  @override
  Widget build(BuildContext context) {
    final maxVal = widget.items.fold<double>(0, (prev, e) => math.max(prev, e.value));
    final effectiveMax = maxVal <= 0 ? 100.0 : maxVal * 1.15;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: GmuColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: widget.barColor, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.title,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: GmuColors.slate800),
                ),
              ),
              Text(
                widget.badgeText.toUpperCase(),
                style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: GmuColors.slate400),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_hoveredIndex != null && _hoveredIndex! < widget.items.length)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: GmuColors.slate50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: GmuColors.slate200),
              ),
              child: Text(
                '${widget.items[_hoveredIndex!].fullLabel}: ${widget.tooltipFormatter(widget.items[_hoveredIndex!].value)}',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: widget.barColor),
              ),
            )
          else
            const SizedBox(height: 31),
          SizedBox(
            height: 210,
            child: widget.items.isEmpty
                ? const Center(
                    child: Text('No data for this period', style: TextStyle(fontSize: 12, color: GmuColors.slate400)),
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Y-axis ticks (aligned with bar area above X-axis labels)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 22),
                        child: SizedBox(
                          width: 52,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(widget.yAxisFormatter(effectiveMax), style: const TextStyle(fontSize: 10, color: GmuColors.slate500)),
                              Text(widget.yAxisFormatter(effectiveMax * 0.66), style: const TextStyle(fontSize: 10, color: GmuColors.slate500)),
                              Text(widget.yAxisFormatter(effectiveMax * 0.33), style: const TextStyle(fontSize: 10, color: GmuColors.slate500)),
                              Text(widget.yAxisFormatter(0), style: const TextStyle(fontSize: 10, color: GmuColors.slate500)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Bars
                      Expanded(
                        child: Stack(
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(bottom: 22),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  for (int g = 0; g < 4; g++)
                                    Container(
                                      height: 1,
                                      color: g == 3 ? GmuColors.slate300 : GmuColors.slate100,
                                    ),
                                ],
                              ),
                            ),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: List.generate(widget.items.length, (i) {
                                final item = widget.items[i];
                                final ratio = (item.value / effectiveMax).clamp(0.0, 1.0);
                                final isHovered = _hoveredIndex == i;
                                return Expanded(
                                  child: MouseRegion(
                                    onEnter: (_) => setState(() => _hoveredIndex = i),
                                    onExit: (_) => setState(() => _hoveredIndex = null),
                                    child: GestureDetector(
                                      onTap: () => setState(() => _hoveredIndex = _hoveredIndex == i ? null : i),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 4),
                                        child: Column(
                                          mainAxisAlignment: MainAxisAlignment.end,
                                          children: [
                                            Expanded(
                                              child: Column(
                                                mainAxisAlignment: MainAxisAlignment.end,
                                                children: [
                                                  if (item.value > 0)
                                                    Padding(
                                                      padding: const EdgeInsets.only(bottom: 3),
                                                      child: SizedBox(
                                                        height: 13,
                                                        child: FittedBox(
                                                          fit: BoxFit.scaleDown,
                                                          child: Text(
                                                            widget.yAxisFormatter(item.value),
                                                            style: const TextStyle(
                                                              fontSize: 9.5,
                                                              fontWeight: FontWeight.w700,
                                                              color: GmuColors.slate600,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  Expanded(
                                                    child: Align(
                                                      alignment: Alignment.bottomCenter,
                                                      child: FractionallySizedBox(
                                                        heightFactor: item.value > 0 ? math.max(ratio, 0.06) : 0.02,
                                                        widthFactor: 0.68,
                                                        child: Tooltip(
                                                          message: '${item.fullLabel}\n${widget.tooltipFormatter(item.value)}',
                                                          child: Container(
                                                            decoration: BoxDecoration(
                                                              color: isHovered ? widget.barColor.withValues(alpha: 0.8) : widget.barColor,
                                                              borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            SizedBox(
                                              height: 16,
                                              child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Text(
                                                  item.shortLabel,
                                                  maxLines: 1,
                                                  style: const TextStyle(fontSize: 10, color: GmuColors.slate500, fontWeight: FontWeight.w500),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
