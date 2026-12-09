import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../format.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/budget_dialog.dart';
import '../widgets/common.dart' hide Banner;

const _levels = <String, (Color, IconData)>{
  'OK': (good, Icons.check_circle_rounded),
  'Warning': (warning, Icons.warning_rounded),
  'Over budget': (critical, Icons.error_rounded),
};

const _budgetCategories = [
  'Food',
  'Transport',
  'Education',
  'Entertainment',
  'Shopping',
  'Other',
];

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
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 12),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Budget',
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => editBudgetAndGoal(context),
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('Limits & goal'),
                ),
              ],
            ),
          ),
          _SixJarsCard(income: report?.income ?? 0),
          const SizedBox(height: 14),
          _SavingsGoalCard(goal: state.savingsGoal),
          const SizedBox(height: 14),
          SectionTitle(
            'Monthly category limits',
            trailing: TextButton.icon(
              onPressed: state.categoryBudgets.isEmpty
                  ? null
                  : () => _editBudgets(context, state.categoryBudgets),
              icon: const Icon(Icons.edit_rounded, size: 17),
              label: const Text('Edit'),
            ),
          ),
          Card(
            child: report == null
                ? Column(
                    children: [
                      for (final category in _budgetCategories)
                        ListTile(
                          dense: true,
                          title: Text(category),
                          trailing: Text(
                            vnd(state.categoryBudgets[category] ?? 0),
                          ),
                        ),
                    ],
                  )
                : Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [for (final b in report.budget) _BudgetRow(b)],
                    ),
                  ),
          ),
          const SizedBox(height: 14),
          if (report == null)
            const Padding(
              padding: EdgeInsets.only(top: 100),
              child: Center(child: Text('Add a record to see your budget.')),
            )
          else ...[
            if (report.expenses > 0) _SpendingDonut(report: report).rise(0),
            const SizedBox(height: 14),
            if (report.forecast.isNotEmpty) ...[
              const SizedBox(height: 16),
              const SectionTitle('Compared with your usual month').rise(2),
              _ForecastCard(report.forecast).rise(2),
            ],
            if (report.recurring.isNotEmpty) ...[
              const SizedBox(height: 16),
              const SectionTitle('Repeats every month').rise(2),
              _RecurringCard(report.recurring).rise(2),
            ],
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

const _jarNames = [
  'Needs',
  'Financial freedom',
  'Long-term savings',
  'Education',
  'Play',
  'Giving',
];

class _SixJarsCard extends StatelessWidget {
  const _SixJarsCard({required this.income});
  final int income;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Six jars',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton(
                  onPressed: () => _editJars(context, state.jarPercentages),
                  child: const Text('Edit split'),
                ),
              ],
            ),
            Text(
              income > 0
                  ? 'Allocation preview from this month’s income'
                  : 'Add income to see the allocation amounts',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < 6; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _jarNames[i],
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    Text(
                      '${state.jarPercentages[i].toStringAsFixed(0)}%  ·  ${vnd(income * state.jarPercentages[i] / 100)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
            Text(
              'Splits are a planning guide; they do not move money between accounts.',
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SavingsGoalCard extends StatelessWidget {
  const _SavingsGoalCard({required this.goal});

  final int goal;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.savings_outlined),
        title: const Text('Monthly savings goal'),
        subtitle: Text(vnd(goal)),
        trailing: TextButton(
          onPressed: () => _editSavingsGoal(context, goal),
          child: const Text('Edit'),
        ),
      ),
    );
  }
}

Future<void> _editJars(BuildContext context, List<double> current) async {
  final controllers = [
    for (final value in current)
      TextEditingController(text: value.toStringAsFixed(0)),
  ];
  final state = AppScope.of(context);
  final values = await showDialog<List<double>>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Set six jar percentages'),
      content: SizedBox(
        width: 360,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (var i = 0; i < 6; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: TextField(
                  controller: controllers[i],
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: _jarNames[i],
                    suffixText: '%',
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final parsed = controllers
                .map((c) => double.tryParse(c.text))
                .toList();
            if (parsed.any((v) => v == null || v < 0) ||
                (parsed.fold<double>(0, (s, v) => s + v!) - 100).abs() > 0.01) {
              return;
            }
            Navigator.pop(dialogContext, parsed.cast<double>());
          },
          child: const Text('Save (must total 100%)'),
        ),
      ],
    ),
  );
  for (final controller in controllers) {
    controller.dispose();
  }
  if (values != null) state.setJarPercentages(values);
}

Future<void> _editBudgets(
  BuildContext context,
  Map<String, int> current,
) async {
  final controllers = [
    for (final category in _budgetCategories)
      TextEditingController(text: (current[category] ?? 0).toString()),
  ];
  final state = AppScope.of(context);
  final values = await showDialog<Map<String, int>>(
    context: context,
    builder: (dialogContext) {
      String? error;
      return StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Set monthly limits'),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Limits are saved on this server and used in your budget report.',
                    style: TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  for (var i = 0; i < _budgetCategories.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: TextField(
                        controller: controllers[i],
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: _budgetCategories[i],
                          suffixText: 'VND',
                        ),
                      ),
                    ),
                  if (error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final parsed = [
                  for (final controller in controllers)
                    int.tryParse(controller.text.replaceAll(',', '').trim()),
                ];
                if (parsed.any((value) => value == null || value <= 0)) {
                  setDialogState(
                    () => error =
                        'Enter a positive whole VND amount for every category.',
                  );
                  return;
                }
                Navigator.pop(dialogContext, {
                  for (var i = 0; i < _budgetCategories.length; i++)
                    _budgetCategories[i]: parsed[i]!,
                });
              },
              child: const Text('Save limits'),
            ),
          ],
        ),
      );
    },
  );
  for (final controller in controllers) {
    controller.dispose();
  }
  if (values == null || !context.mounted) return;

  try {
    await state.saveBudgets(values);
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Budget limits saved.')));
    }
  } on ApiException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save budget: ${e.message}')),
      );
    }
  }
}

Future<void> _editSavingsGoal(BuildContext context, int current) async {
  final controller = TextEditingController(text: current.toString());
  final state = AppScope.of(context);
  final goal = await showDialog<int>(
    context: context,
    builder: (dialogContext) {
      String? error;
      return StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Set monthly savings goal'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This goal updates the savings progress and advice in your report.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Savings goal',
                  suffixText: 'VND',
                  errorText: error,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final value = int.tryParse(
                  controller.text.replaceAll(',', '').trim(),
                );
                if (value == null || value <= 0 || value > 100_000_000_000) {
                  setDialogState(
                    () => error =
                        'Enter a positive VND amount up to 100 billion.',
                  );
                  return;
                }
                Navigator.pop(dialogContext, value);
              },
              child: const Text('Save goal'),
            ),
          ],
        ),
      );
    },
  );
  controller.dispose();
  if (goal == null || !context.mounted) return;

  try {
    await state.saveSavingsGoal(goal);
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Savings goal saved.')));
    }
  } on ApiException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save savings goal: ${e.message}')),
      );
    }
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
    final focus = _touched != null && _touched! < spending.length
        ? spending[_touched!]
        : null;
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
                        touchCallback: (_, response) => setState(
                          () => _touched =
                              response?.touchedSection?.touchedSectionIndex,
                        ),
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
                      Text(
                        focus?.category ?? 'Spent',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        compact(focus?.spent ?? total),
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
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
                    Expanded(
                      child: Text(
                        b.category,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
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
    final (color, icon) =
        _levels[b.level] ?? (good, Icons.check_circle_rounded);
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
                      child: Text(
                        b.category,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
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
                    Text(
                      '${vnd(b.spent)} of ${vnd(b.limit)}',
                      style: TextStyle(fontSize: 11.5, color: muted),
                    ),
                    Text(
                      '${b.percent}%',
                      style: TextStyle(fontSize: 11.5, color: muted),
                    ),
                  ],
                ),
                if (b.aheadOfPace && b.expectedByToday != null) ...[
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      const Icon(Icons.speed_rounded, size: 14, color: warning),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          'Ahead of pace: a steady month would be at '
                          '${vnd(b.expectedByToday!)} by today',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: warning,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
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
                getDrawingHorizontalLine: (_) => FlLine(
                  color: scheme.outlineVariant.withValues(alpha: 0.5),
                  strokeWidth: 1,
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 42,
                    interval: top / 2,
                    getTitlesWidget: (v, _) => Text(
                      compact(v),
                      style: TextStyle(
                        fontSize: 10.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: 1,
                    getTitlesWidget: (v, _) => (v.toInt() - 1) % 7 == 0
                        ? Text(
                            '${v.toInt()}',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
              ),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipItem: (group, _, rod, _) => BarTooltipItem(
                    'Day ${group.x}\n${vnd(rod.toY)}',
                    const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
              barGroups: [
                for (var d = 1; d <= days; d++)
                  BarChartGroupData(
                    x: d,
                    barRods: [
                      BarChartRodData(
                        toY: (byDay[d] ?? 0).toDouble(),
                        width: 6,
                        color: scheme.primary,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Stage E: this month so far against the usual level learned from earlier months, with
/// the alert line (usual + 2 x typical deviation) that triggers a warning.
class _ForecastCard extends StatelessWidget {
  const _ForecastCard(this.forecast);

  final List<Forecast> forecast;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final rows = [...forecast]
      ..sort((a, b) => (b.aboveAlert ? 1 : 0).compareTo(a.aboveAlert ? 1 : 0));
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Usual level from your past months; a warning shows when this month '
              'passes the alert line.',
              style: TextStyle(fontSize: 12, color: muted),
            ),
            const SizedBox(height: 6),
            for (final f in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Icon(
                      f.aboveAlert
                          ? Icons.trending_up_rounded
                          : Icons.check_circle_outline_rounded,
                      size: 18,
                      color: f.aboveAlert ? critical : good,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            f.category.replaceAll('/', ' · '),
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                          Text(
                            'Usual ${vnd(f.estimate)} · alert ${vnd(f.alertLevel)} · '
                            'α ${f.alpha.toStringAsFixed(2)} from ${f.months} months',
                            style: TextStyle(fontSize: 11.5, color: muted),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      vnd(f.spent),
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: f.aboveAlert ? critical : null,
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

/// E0 (P11): payments that came around the same day for several months in a row.
class _RecurringCard extends StatelessWidget {
  const _RecurringCard(this.recurring);

  final List<Recurring> recurring;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Card(
      child: Column(
        children: [
          for (final r in recurring)
            ListTile(
              leading: Icon(
                r.type == 'Income'
                    ? Icons.south_west_rounded
                    : Icons.event_repeat_rounded,
              ),
              title: Text(r.merchant),
              subtitle: Text(
                'Around day ${r.day} each month',
                style: TextStyle(fontSize: 12, color: muted),
              ),
              trailing: Text(
                '${r.type == 'Income' ? '+' : '−'}${vnd(r.amount)}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
        ],
      ),
    );
  }
}
