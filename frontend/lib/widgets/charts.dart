import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/utils/formatters.dart';

/// Animated bar chart for label/value pairs.
class SimpleBarChart extends StatelessWidget {
  const SimpleBarChart({super.key, required this.data, this.height = 240, this.color = AppColors.primary, this.money = false,
      this.labelFormatter});

  final List<MapEntry<String, double>> data;
  final double height;
  final Color color;
  final bool money;
  final String Function(String)? labelFormatter;

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) {
      return SizedBox(height: height, child: const Center(child: Text('No data for this period')));
    }
    final maxY = data.map((e) => e.value).fold<double>(0, math.max);
    return SizedBox(
      height: height,
      child: BarChart(
        BarChartData(
          maxY: maxY == 0 ? 5 : maxY * 1.2,
          gridData: FlGridData(
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => const FlLine(color: AppColors.border, strokeWidth: 1, dashArray: [4, 4]),
          ),
          borderData: FlBorderData(show: false),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (_) => AppColors.primaryDark,
              getTooltipItem: (group, _, rod, _) => BarTooltipItem(
                '${data[group.x].key}\n${money ? Fmt.money(rod.toY) : rod.toY.round()}',
                const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12),
              ),
            ),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 44,
                getTitlesWidget: (v, meta) => _offGrid(v, meta)
                    ? const SizedBox.shrink()
                    : SideTitleWidget(
                  meta: meta,
                  child: Text(Fmt.compact(v), style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 30,
                getTitlesWidget: (v, meta) {
                  final i = v.toInt();
                  if (i < 0 || i >= data.length) return const SizedBox.shrink();
                  var label = labelFormatter != null ? labelFormatter!(data[i].key) : data[i].key;
                  if (label.length > 12) label = '${label.substring(0, 11)}…';
                  return SideTitleWidget(
                    meta: meta,
                    child: Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                  );
                },
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < data.length; i++)
              BarChartGroupData(x: i, barRods: [
                BarChartRodData(
                  toY: data[i].value,
                  width: data.length > 10 ? 12 : 22,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                  gradient: LinearGradient(
                    colors: [color.withValues(alpha: 0.65), color],
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                  ),
                ),
              ]),
          ],
        ),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
      ),
    );
  }
}

/// Smooth area line chart for a time series.
class SimpleLineChart extends StatelessWidget {
  const SimpleLineChart({super.key, required this.data, this.height = 240, this.color = AppColors.accent, this.money = false,
      this.labelFormatter});

  final List<MapEntry<String, double>> data;
  final double height;
  final Color color;
  final bool money;
  final String Function(String)? labelFormatter;

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) return SizedBox(height: height, child: const Center(child: Text('No data')));
    final maxY = data.map((e) => e.value).fold<double>(0, math.max);
    return SizedBox(
      height: height,
      child: LineChart(
        LineChartData(
          minY: 0,
          maxY: maxY == 0 ? 5 : maxY * 1.25,
          gridData: FlGridData(
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => const FlLine(color: AppColors.border, strokeWidth: 1, dashArray: [4, 4]),
          ),
          borderData: FlBorderData(show: false),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => AppColors.primaryDark,
              getTooltipItems: (spots) => spots
                  .map((s) => LineTooltipItem(
                        '${data[s.x.toInt()].key}\n${money ? Fmt.money(s.y) : s.y.round()}',
                        const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12),
                      ))
                  .toList(),
            ),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 44,
                getTitlesWidget: (v, meta) => _offGrid(v, meta)
                    ? const SizedBox.shrink()
                    : SideTitleWidget(
                  meta: meta,
                  child: Text(Fmt.compact(v), style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 1,
                reservedSize: 30,
                getTitlesWidget: (v, meta) {
                  final i = v.toInt();
                  if (i < 0 || i >= data.length || v != i.toDouble()) return const SizedBox.shrink();
                  return SideTitleWidget(
                    meta: meta,
                    child: Text(labelFormatter != null ? labelFormatter!(data[i].key) : data[i].key,
                        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                  );
                },
              ),
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [for (var i = 0; i < data.length; i++) FlSpot(i.toDouble(), data[i].value)],
              isCurved: true,
              preventCurveOverShooting: true,
              color: color,
              barWidth: 3,
              dotData: FlDotData(
                getDotPainter: (_, _, _, _) =>
                    FlDotCirclePainter(radius: 4, color: Colors.white, strokeWidth: 2.5, strokeColor: color),
              ),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  colors: [color.withValues(alpha: 0.28), color.withValues(alpha: 0.0)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ],
        ),
        duration: const Duration(milliseconds: 700),
      ),
    );
  }
}

/// Donut chart with legend.
class DonutChart extends StatelessWidget {
  const DonutChart({super.key, required this.data, this.size = 180});

  final List<MapEntry<String, double>> data;
  final double size;

  @override
  Widget build(BuildContext context) {
    final total = data.fold<double>(0, (a, e) => a + e.value);
    if (total == 0) return SizedBox(height: size, child: const Center(child: Text('Nothing to show yet')));
    return Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 24, runSpacing: 16, children: [
      SizedBox(
        width: size,
        height: size,
        child: PieChart(
          PieChartData(
            sectionsSpace: 2,
            centerSpaceRadius: size * 0.3,
            sections: [
              for (var i = 0; i < data.length; i++)
                if (data[i].value > 0)
                  PieChartSectionData(
                    value: data[i].value,
                    color: AppColors.series[i % AppColors.series.length],
                    radius: size * 0.18,
                    showTitle: false,
                  ),
            ],
          ),
          duration: const Duration(milliseconds: 700),
        ),
      ),
      Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < data.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: AppColors.series[i % AppColors.series.length], shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Text('${Fmt.enumLabel(data[i].key)}  ', style: const TextStyle(color: AppColors.textSecondary)),
              Text(data[i].value.round().toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
          ),
      ]),
    ]);
  }
}

/// Hides the auto-added axis label at the top edge when it falls between grid steps (avoids overlapping labels).
bool _offGrid(double v, TitleMeta meta) =>
    v == meta.max && meta.appliedInterval > 0 && (v % meta.appliedInterval).abs() > 1e-6;
