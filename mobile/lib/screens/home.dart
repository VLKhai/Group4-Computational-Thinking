import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../format.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/answer_dialog.dart';
import '../widgets/common.dart' hide Banner;
import '../widgets/common.dart' as common show Banner;
import 'add_sheet.dart';
import 'settings.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onSeeAll, required this.onBudget});

  final VoidCallback onSeeAll;
  final VoidCallback onBudget;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final report = state.report;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: state.refresh,
        child: LayoutBuilder(
          builder: (context, constraints) => ListView(
            padding: EdgeInsets.fromLTRB(
              constraints.maxWidth > 1160
                  ? (constraints.maxWidth - 1120) / 2
                  : 16,
              8,
              constraints.maxWidth > 1160
                  ? (constraints.maxWidth - 1120) / 2
                  : 16,
              100,
            ),
            children: [
              _Header(report: report, state: state),
              const SizedBox(height: 14),
              if (state.error != null) ...[
                common.Banner(
                  message: state.error!,
                  color: critical,
                  icon: Icons.cloud_off_rounded,
                  action: TextButton(
                    onPressed: state.refresh,
                    child: const Text('Retry'),
                  ),
                ).rise(0),
                const SizedBox(height: 14),
              ],
              if (state.reminderBanner != null) ...[
                _ReminderCard(state: state).rise(0),
                const SizedBox(height: 14),
              ],
              if (report == null) ...[
                state.busy
                    ? const Padding(
                        padding: EdgeInsets.only(top: 120),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : _Empty(state: state),
                const SizedBox(height: 16),
                _CheckInCard(state: state).rise(3),
              ] else ...[
                LayoutBuilder(
                  builder: (context, constraints) {
                    final primary = Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _BalanceCard(report: report),
                        const SizedBox(height: 14),
                        _AttentionCard(report: report, state: state),
                        const SizedBox(height: 14),
                        const _QuickActions(),
                      ],
                    );
                    final secondary = Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _InsightCard(report: report, onBudget: onBudget),
                        const SizedBox(height: 16),
                        _CheckInCard(state: state),
                      ],
                    );
                    if (constraints.maxWidth < 780) {
                      return Column(
                        children: [
                          primary,
                          const SizedBox(height: 16),
                          secondary,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 5, child: primary),
                        const SizedBox(width: 20),
                        Expanded(flex: 4, child: secondary),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),
                SectionTitle(
                  'Recent transactions',
                  trailing: TextButton(
                    onPressed: onSeeAll,
                    child: const Text('See all'),
                  ),
                ),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (final t in _recent(report))
                        TransactionTile(
                          t,
                          outside: report.outsideMonth.contains(t.id),
                        ),
                    ],
                  ),
                ),
                if (report.outsideMonth.isNotEmpty && state.month != null) ...[
                  const SizedBox(height: 14),
                  common.Banner(
                    message:
                        '${report.outsideMonth.length} of ${report.transactions.length} transactions '
                        'fall outside ${monthLabel(state.month!)} but are still counted.',
                    color: warning,
                    icon: Icons.warning_amber_rounded,
                  ).rise(2),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// The last five entries added (ids follow the order items were added), newest first,
  /// so something just entered shows at the top even when it happened days ago.
  List<Transaction> _recent(Report report) => ([
    ...report.transactions,
  ]..sort((a, b) => _order(b.id).compareTo(_order(a.id)))).take(5).toList();

  static int _order(String id) =>
      int.tryParse(id.replaceAll(RegExp(r'\D'), '')) ?? 0;
}

class _ReminderCard extends StatelessWidget {
  const _ReminderCard({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final (title, message) = state.reminderBanner!;
    return Card(
      color: accent.withValues(alpha: 0.14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
        child: Row(
          children: [
            const Icon(Icons.restaurant_rounded, color: accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(message, style: const TextStyle(fontSize: 12.5)),
                ],
              ),
            ),
            TextButton(
              onPressed: () {
                state.dismissReminder();
                showAddSheet(context);
              },
              child: const Text('Add'),
            ),
            IconButton(
              tooltip: 'Dismiss',
              onPressed: state.dismissReminder,
              icon: const Icon(Icons.close_rounded, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}

class _CheckInCard extends StatelessWidget {
  const _CheckInCard({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = isoDate(now);
    final start = DateTime(now.year, now.month, now.day - now.weekday + 1);
    final days = List.generate(
      7,
      (i) => isoDate(DateTime(start.year, start.month, start.day + i)),
    );
    final count = days
        .where((d) => d.compareTo(today) <= 0 && state.checkedInOn(d))
        .length;
    final checked = state.checkedInOn(today);
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.calendar_month_rounded, color: scheme.primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Weekly check-in',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '$count of ${now.weekday} days recorded so far',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: count / now.weekday, color: good),
            const SizedBox(height: 12),
            Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          ['M', 'T', 'W', 'T', 'F', 'S', 'S'][i],
                          style: const TextStyle(fontSize: 12),
                        ),
                        const SizedBox(height: 5),
                        Icon(
                          days[i].compareTo(today) <= 0 &&
                                  state.checkedInOn(days[i])
                              ? Icons.check_circle_rounded
                              : days[i].compareTo(today) > 0
                              ? Icons.remove_rounded
                              : Icons.radio_button_unchecked,
                          color:
                              days[i].compareTo(today) <= 0 &&
                                  state.checkedInOn(days[i])
                              ? good
                              : days[i].compareTo(today) > 0
                              ? scheme.outline.withValues(alpha: .35)
                              : days[i] == today
                              ? scheme.primary
                              : scheme.outline,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              checked
                  ? 'Today is recorded. Add anything you missed whenever you like.'
                  : 'Record a transaction or confirm that there were none today.',
            ),
            if (!checked) ...[
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () => showAddSheet(context),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add transaction'),
              ),
              TextButton(
                onPressed: () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('No transactions today?'),
                      content: const Text(
                        'Confirm that you have no transactions to record today.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Confirm'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed == true && !state.hasTransactionsOn(today)) {
                    state.markNoTransactions(today);
                  }
                },
                child: const Text('No transactions today'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

List<Question> _actionQuestions(Report report) => [
  for (final q in report.questions)
    if (q.canAnswer || q.kind == 'unreadable') q,
];

void _openAttention(BuildContext context, AppState state) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => _AttentionInbox(state: state),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.report, required this.state});
  final Report? report;
  final AppState state;
  @override
  Widget build(BuildContext context) {
    final count = report == null ? 0 : _actionQuestions(report!).length;
    return Row(
      children: [
        const Expanded(
          child: Text(
            'Pocket',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
          ),
        ),
        IconButton(
          tooltip: 'Review inbox ($count)',
          onPressed: () => _openAttention(context, state),
          icon: Badge(
            isLabelVisible: count > 0,
            label: Text('$count'),
            child: const Icon(Icons.notifications_outlined),
          ),
        ),
        IconButton.filledTonal(
          tooltip: 'Settings',
          onPressed: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
          icon: const Icon(Icons.tune_rounded),
        ),
      ],
    );
  }
}

class _AttentionCard extends StatelessWidget {
  const _AttentionCard({required this.report, required this.state});
  final Report report;
  final AppState state;
  @override
  Widget build(BuildContext context) {
    final count = _actionQuestions(report).length;
    final scheme = Theme.of(context).colorScheme;
    if (count == 0) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.check_circle_outline, color: good),
          title: const Text('All records reviewed'),
          subtitle: const Text('No pending confirmations'),
          onTap: () => _openAttention(context, state),
          trailing: const Icon(Icons.chevron_right),
        ),
      );
    }
    return Card(
      color: warning.withValues(alpha: .10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.warning_amber_rounded, color: warning),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$count ${count == 1 ? 'item' : 'items'} to review',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurface,
                        ),
                      ),
                      const Text(
                        'Confirm unclear records to improve your report.',
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _openAttention(context, state),
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('Review now'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AttentionInbox extends StatelessWidget {
  const _AttentionInbox({required this.state});
  final AppState state;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: state,
    builder: (context, _) {
      final report = state.report;
      final actions = report == null ? <Question>[] : _actionQuestions(report);
      int rank(Question q) => q.kind == 'unreadable'
          ? 0
          : q.kind == 'ambiguous'
          ? 1
          : 2;
      actions.sort((a, b) => rank(a).compareTo(rank(b)));
      final updates =
          report?.questions.where((q) => !actions.contains(q)).toList() ??
          <Question>[];
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .85,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(20),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Review inbox (${actions.length})',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              if (actions.isEmpty) ...[
                const Icon(Icons.check_circle_outline, color: good, size: 48),
                const SizedBox(height: 12),
                const Text(
                  'You are all caught up.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                const Text(
                  'No pending records to confirm.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Done'),
                ),
              ],
              for (final q in actions)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              questionStyles[q.kind]?.$2 ?? Icons.info_outline,
                              color: warning,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                questionStyles[q.kind]?.$1 ?? q.kind,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(q.message),
                        if (q.canAnswer)
                          TextButton(
                            onPressed: state.busy
                                ? null
                                : () async {
                                    final ok = await answerQuestion(
                                      context,
                                      state,
                                      q,
                                    );
                                    if (ok && context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                            const SnackBar(
                                              content: Text('Record updated'),
                                            ),
                                          );
                                    }
                                  },
                            child: const Text('Review'),
                          ),
                        if (q.kind == 'unreadable')
                          TextButton(
                            onPressed: state.busy
                                ? null
                                : () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => const SettingsScreen(),
                                      ),
                                    );
                                  },
                            child: const Text('Manage source records'),
                          ),
                      ],
                    ),
                  ),
                ),
              if (updates.isNotEmpty)
                ExpansionTile(
                  title: Text('Processing updates (${updates.length})'),
                  children: [
                    for (final q in updates)
                      ListTile(
                        title: Text(questionStyles[q.kind]?.$1 ?? q.kind),
                        subtitle: Text(q.message),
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

class _InsightCard extends StatelessWidget {
  const _InsightCard({required this.report, required this.onBudget});
  final Report report;
  final VoidCallback onBudget;
  @override
  Widget build(BuildContext context) {
    final over = report.budget.where((b) => b.level == 'Over budget').toList()
      ..sort((a, b) => (b.spent - b.limit).compareTo(a.spent - a.limit));
    final near = report.budget.where((b) => b.level == 'Warning').toList()
      ..sort((a, b) => b.percent.compareTo(a.percent));
    final b = over.isNotEmpty
        ? over.first
        : near.isNotEmpty
        ? near.first
        : null;
    final scheme = Theme.of(context).colorScheme;
    final forecasts = report.forecast.where((f) => f.aboveAlert).toList()
      ..sort((a, b) => (b.spent - b.estimate).compareTo(a.spent - a.estimate));
    final advice = report.advice
        .skip(1)
        .where((line) => line.contains(' to save '))
        .toList();
    final headline = b != null && over.isNotEmpty
        ? '${b.category}: ${vnd(b.spent - b.limit)} over budget'
        : b != null
        ? '${b.category}: ${b.percent.round()}% of budget used'
        : forecasts.isNotEmpty
        ? '${forecasts.first.category}: higher than usual'
        : advice.isNotEmpty
        ? 'Potential savings'
        : 'Review your spending plan';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.lightbulb_outline_rounded, color: scheme.primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Smart insight',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              headline,
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w700,
                color: over.isNotEmpty
                    ? scheme.error
                    : b != null
                    ? warning
                    : scheme.onSurface,
              ),
            ),
            if (b != null) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: (b.percent / 100).clamp(0.0, 1.0).toDouble(),
                color: over.isNotEmpty ? critical : warning,
              ),
              const SizedBox(height: 5),
              Text('${vnd(b.spent)} / ${vnd(b.limit)}'),
            ],
            const SizedBox(height: 8),
            if (b != null)
              Text(
                over.isNotEmpty
                    ? 'Review discretionary spending in this category.'
                    : '${vnd(b.limit - b.spent)} remaining in this category.',
              )
            else if (forecasts.isNotEmpty)
              Text(
                '${vnd(forecasts.first.spent)} spent vs ${vnd(forecasts.first.estimate)} usual.',
              )
            else if (advice.isNotEmpty)
              Text(advice.first)
            else
              const Text('Compare category spending with your monthly limits.'),
            TextButton(onPressed: onBudget, child: const Text('Review budget')),
            if (report.advice.isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('All advice'),
                children: [
                  for (final line in report.advice)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(line),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.report});

  final Report report;

  @override
  Widget build(BuildContext context) {
    final goal = report.savingsGoal;
    final progress = goal > 0 ? report.remaining / goal : 1.0;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [brand, brandDeep],
        ),
        boxShadow: [
          BoxShadow(
            color: brand.withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Remaining this month',
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 4),
          CountUp(
            value: report.remaining,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 38,
              fontWeight: FontWeight.w700,
              letterSpacing: -1,
            ),
          ),
          const SizedBox(height: 16),
          AnimatedMeter(
            fraction: progress,
            color: accent,
            track: Colors.white.withValues(alpha: 0.18),
          ),
          const SizedBox(height: 8),
          Text(
            report.goalAchieved
                ? 'Savings goal of ${vnd(goal)} reached'
                : '${vnd(goal - report.remaining)} short of your ${vnd(goal)} goal',
            style: const TextStyle(color: Colors.white70, fontSize: 12.5),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _Flow(
                  label: 'Income',
                  value: report.income,
                  icon: Icons.south_west_rounded,
                ),
              ),
              Expanded(
                child: _Flow(
                  label: 'Expenses',
                  value: report.expenses,
                  icon: Icons.north_east_rounded,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Flow extends StatelessWidget {
  const _Flow({required this.label, required this.value, required this.icon});

  final String label;
  final int value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        CircleAvatar(
          radius: 15,
          backgroundColor: Colors.white.withValues(alpha: 0.15),
          child: Icon(icon, size: 15, color: Colors.white),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(color: Colors.white70, fontSize: 11.5),
              ),
              CountUp(
                value: value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) {
    const actions = [
      (AddTab.receipt, Icons.document_scanner_rounded, 'Scan bill'),
      (AddTab.voice, Icons.mic_rounded, 'Speak'),
      (AddTab.text, Icons.edit_rounded, 'Type / SMS'),
      (AddTab.platformText, Icons.apps_rounded, 'App text'),
    ];
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        for (final (tab, icon, label) in actions)
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => showAddSheet(context, tab: tab),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Icon(icon, color: scheme.primary),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: Stack(
            alignment: Alignment.bottomLeft,
            children: [
              Image.asset(
                'assets/photos/desk.jpg',
                height: 260,
                width: double.infinity,
                fit: BoxFit.cover,
              ),
              Container(
                height: 260,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, brandDeep],
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Start with your first record',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ).rise(0),
        const SizedBox(height: 16),
        const _QuickActions().rise(1),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
          onPressed: state.loadSample,
          icon: const Icon(Icons.auto_awesome_rounded),
          label: const Text('Try the sample month'),
        ).rise(2),
      ],
    );
  }
}
