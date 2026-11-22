import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../format.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart' hide Banner;

const _levels = <String, (Color, IconData)>{
  'OK': (good, Icons.check_circle_rounded),
  'Warning': (warning, Icons.warning_rounded),
  'Over budget': (critical, Icons.error_rounded),
};

class BudgetScreen extends StatelessWidget {
  const BudgetScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final report = state.report;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 12),
            child: Text('Budget', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
          ),
          if (report == null)
            const Padding(
              padding: EdgeInsets.only(top: 100),
              child: Center(child: Text('Add a record to see your budget.')),
            )
          else ...[
            if (report.expenses > 0) _SpendingDonut(report: report).rise(0),
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    for (final b in report.budget) _BudgetRow(b),
                  ],
                ),
              ),
            ).rise(1),
            if (state.month != null && report.daily.isNotEmpty) ...[
              const SizedBox(height: 16),
              const SectionTitle('Daily spending').rise(2),
              _DailyBars(month: state.month!, daily: report.daily).rise(2),
            ],
          ],
        ],
      ),
    );
  }
}

class _SpendingDonut extends StatefulWidget {
  const _SpendingDonut({required this.report});

  final Report report;

  @override
  State<_SpendingDonut> createState() => _SpendingDonutState();
}

class _SpendingDonutState extends State<_SpendingDonut> {
  int? _touched;

  @override
  Widget build(BuildContext context) {
    final spending = widget.report.budget.where((b) => b.spent > 0).toList();
    final total = spending.fold<int>(0, (sum, b) => sum + b.spent);
    final focus = _touched != null && _touched! < spending.length ? spending[_touched!] : null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            SizedBox(
              height: 200,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  PieChart(
                    PieChartData(
                      sectionsSpace: 3,
                      centerSpaceRadius: 68,
                      pieTouchData: PieTouchData(
                        touchCallback: (_, response) => setState(() =>
                            _touched = response?.touchedSection?.touchedSectionIndex),
                      ),
                      sections: [
                        for (var i = 0; i < spending.length; i++)
                          PieChartSectionData(
                            value: spending[i].spent.toDouble(),
                            color: categoryStyle(spending[i].category).$1,
                            radius: i == _touched ? 30 : 24,
                            showTitle: false,
                          ),
                      ],
                    ),
                    duration: const Duration(milliseconds: 500),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(focus?.category ?? 'Spent',
                          style: TextStyle(
                              fontSize: 12.5,
                              color: Theme.of(context).colorScheme.onSurfaceVariant)),
                      Text(compact(focus?.spent ?? total),
                          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            for (final b in spending)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: categoryStyle(b.category).$1,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(b.category, style: const TextStyle(fontSize: 13))),
                    Text(vnd(b.spent), style: const TextStyle(fontSize: 13)),
                    SizedBox(
                      width: 52,
                      child: Text(
                        '${(b.spent / total * 100).toStringAsFixed(1)}%',
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BudgetRow extends StatelessWidget {
  const _BudgetRow(this.b);

  final CategoryStatus b;

  @override
  Widget build(BuildContext context) {
    final (color, icon) = _levels[b.level] ?? (good, Icons.check_circle_rounded);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          CategoryIcon(b.category, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(b.category,
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                    ),
                    Icon(icon, size: 14, color: color),
                    const SizedBox(width: 4),
                    Text(b.level, style: TextStyle(fontSize: 12, color: muted)),
                  ],
                ),
                const SizedBox(height: 7),
                AnimatedMeter(fraction: b.percent / 100, color: color),
                const SizedBox(height: 5),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${vnd(b.spent)} of ${vnd(b.limit)}',
                        style: TextStyle(fontSize: 11.5, color: muted)),
                    Text('${b.percent}%', style: TextStyle(fontSize: 11.5, color: muted)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DailyBars extends StatelessWidget {
  const _DailyBars({required this.month, required this.daily});

  final String month;
  final Map<String, int> daily;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final parts = month.split('-').map(int.parse).toList();
    final days = DateTime(parts[0], parts[1] + 1, 0).day;
    final byDay = <int, int>{
      for (final e in daily.entries)
        if (e.key.startsWith(month)) int.parse(e.key.substring(8)): e.value,
    };
    final top = byDay.values.fold<int>(1, max).toDouble();
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 20, 16, 10),
        child: SizedBox(
          height: 180,
          child: BarChart(
            BarChartData(
              maxY: top * 1.15,
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                drawVerticalLine: false,
                horizontalInterval: top / 2,
                getDrawingHorizontalLine: (_) =>
                    FlLine(color: scheme.outlineVariant.withValues(alpha: 0.5), strokeWidth: 1),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 42,
                    interval: top / 2,
                    getTitlesWidget: (v, _) => Text(compact(v),
                        style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant)),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: 1,
                    getTitlesWidget: (v, _) => (v.toInt() - 1) % 7 == 0
                        ? Text('${v.toInt()}',
                            style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant))
                        : const SizedBox.shrink(),
                  ),
                ),
              ),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipItem: (group, _, rod, _) => BarTooltipItem(
                    'Day ${group.x}\n${vnd(rod.toY)}',
                    const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                ),
              ),
              barGroups: [
                for (var d = 1; d <= days; d++)
                  BarChartGroupData(x: d, barRods: [
                    BarChartRodData(
                      toY: (byDay[d] ?? 0).toDouble(),
                      width: 6,
                      color: scheme.primary,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                    ),
                  ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
