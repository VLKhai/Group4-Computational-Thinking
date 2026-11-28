import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart' hide Banner;
import '../widgets/common.dart' as common show Banner;

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});
  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late DateTime _month = DateTime.now();
  late String _selected = isoDate(DateTime.now());

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final report = state.report;
    final first = DateTime(_month.year, _month.month, 1);
    final count = DateTime(_month.year, _month.month + 1, 0).day;
    final offset = (first.weekday + 6) % 7;
    final selectedTransactions = (report?.transactions ?? [])
        .where((t) => t.date == _selected)
        .toList();
    final today = isoDate(DateTime.now());
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
        children: [
          const Text(
            'Calendar',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.local_fire_department_rounded,
                        color: accent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${state.currentStreak} day streak',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (state.lastActiveDate == today)
                        const Chip(label: Text('Visit counted today')),
                    ],
                  ),
                  if (!state.noTransactionDays.contains(today) &&
                      !state.hasTransactionsOn(today))
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => _checkIn(context, state, today),
                        child: const Text('Confirm no transactions'),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (_consecutiveNoTransactionDays(state, today) >= 3)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: common.Banner(
                message: 'Several no-transaction days in a row. Check if any cash or offline purchases were missed.',
                color: warning,
                icon: Icons.info_outline_rounded,
              ),
            ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => setState(
                          () =>
                              _month = DateTime(_month.year, _month.month - 1),
                        ),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Expanded(
                        child: Center(
                          child: Text(
                            monthLabel(
                              '${_month.year}-${_month.month.toString().padLeft(2, '0')}',
                            ),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => setState(
                          () =>
                              _month = DateTime(_month.year, _month.month + 1),
                        ),
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      for (final d in ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                        Expanded(
                          child: Center(
                            child: Text(
                              d,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: offset + count,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 7,
                          mainAxisSpacing: 5,
                          crossAxisSpacing: 5,
                        ),
                    itemBuilder: (context, index) {
                      if (index < offset) return const SizedBox.shrink();
                      final day = index - offset + 1;
                      final iso = isoDate(
                        DateTime(_month.year, _month.month, day),
                      );
                      final hasTx = state.hasTransactionsOn(iso);
                      final noTx = state.noTransactionDays.contains(iso);
                      final selected = iso == _selected;
                      final color = hasTx
                          ? good
                          : noTx
                          ? warning
                          : Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest;
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => _selected = iso),
                        child: Container(
                          decoration: BoxDecoration(
                            color: selected
                                ? Theme.of(context).colorScheme.primaryContainer
                                : null,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: selected
                                  ? Theme.of(context).colorScheme.primary
                                  : Colors.transparent,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('$day'),
                              const SizedBox(height: 3),
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: (hasTx || noTx)
                                      ? color
                                      : Colors.transparent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 14,
                    children: const [
                      _Legend(color: good, label: 'Transactions'),
                      _Legend(color: warning, label: 'No transactions'),
                      _Legend(color: Colors.grey, label: 'Not checked in'),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          SectionTitle(longDate(_selected)),
          if (selectedTransactions.isEmpty)
            Card(
              child: ListTile(
                leading: Icon(
                  state.noTransactionDays.contains(_selected)
                      ? Icons.check_circle
                      : Icons.event_note,
                ),
                title: Text(
                  state.noTransactionDays.contains(_selected)
                      ? 'Confirmed no transactions'
                      : 'No transactions recorded',
                ),
                subtitle: Text(
                  _selected == today && !state.checkedInOn(today)
                      ? 'You can confirm that there were no transactions.'
                      : '',
                ),
              ),
            )
          else
            Card(
              child: Column(
                children: [
                  for (final t in selectedTransactions)
                    ListTile(
                      leading: Icon(
                        t.type == 'Income'
                            ? Icons.south_west
                            : Icons.north_east,
                      ),
                      title: Text(t.merchant),
                      subtitle: Text('${t.category ?? t.type} · ${t.status}'),
                      trailing: Text(vnd(t.amount)),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  int _consecutiveNoTransactionDays(AppState state, String today) {
    var date = DateTime.parse(today);
    var count = 0;
    while (state.noTransactionDays.contains(isoDate(date))) {
      count++;
      date = date.subtract(const Duration(days: 1));
    }
    return count;
  }

  Future<void> _checkIn(
    BuildContext context,
    AppState state,
    String today,
  ) async {
    if (state.hasTransactionsOn(today)) return;
    final yesterday = isoDate(DateTime.now().subtract(const Duration(days: 1)));
    final repeated = _consecutiveNoTransactionDays(state, yesterday) >= 2;
    if (repeated) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Confirm no transactions'),
          content: const Text(
            'You have marked several days without transactions. Did you also have cash or offline purchases to add?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Review later'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Yes, none to add'),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    }
    state.markNoTransactions(today);
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 5),
      Text(label, style: const TextStyle(fontSize: 10)),
    ],
  );
}
