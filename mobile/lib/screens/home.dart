import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../format.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart' hide Banner;
import '../widgets/common.dart' as common show Banner;
import 'add_sheet.dart';
import 'settings.dart';

const _questionStyles = <String, (String, IconData)>{
  'ambiguous': ('Needs your decision', Icons.help_outline_rounded),
  'unknown_category': ('Unknown category', Icons.sell_outlined),
  'unreadable': ("Couldn't be read", Icons.broken_image_outlined),
  'missing_field': ('Missing date', Icons.event_busy_rounded),
  'duplicate': ('Duplicate merged', Icons.copy_rounded),
  'transfer': ('Internal transfer', Icons.swap_horiz_rounded),
  'routed': ('Read another way', Icons.alt_route_rounded),
};

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onSeeAll});

  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final report = state.report;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: state.refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          children: [
            const _Header(),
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
            _CheckInCard(state: state).rise(0),
            const SizedBox(height: 14),
            if (report == null)
              state.busy
                  ? const Padding(
                      padding: EdgeInsets.only(top: 120),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : _Empty(state: state)
            else ...[
              _BalanceCard(report: report).rise(0),
              const SizedBox(height: 14),
              const _QuickActions().rise(1),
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
              if (report.questions.isNotEmpty) ...[
                const SizedBox(height: 16),
                SectionTitle(
                  'Needs your attention (${report.questions.length})',
                ).rise(2),
                SizedBox(
                  height: report.questions.any((q) => q.canAnswer) ? 190 : 132,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.none,
                    itemCount: report.questions.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (_, i) {
                      final question = report.questions[i];
                      return _QuestionCard(
                        question,
                        onAnswer: question.canAnswer && !state.busy
                            ? () => _answerQuestion(context, state, question)
                            : null,
                      ).rise(i + 2);
                    },
                  ),
                ),
              ],
              const SizedBox(height: 16),
              SectionTitle('Advice').rise(3),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      for (final line in report.advice)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.lightbulb_outline_rounded,
                                size: 18,
                                color: accent,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  line,
                                  style: const TextStyle(fontSize: 13.5),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ).rise(3),
              const SizedBox(height: 16),
              SectionTitle(
                'Recent',
                trailing: TextButton(
                  onPressed: onSeeAll,
                  child: const Text('See all'),
                ),
              ).rise(4),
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
              ).rise(4),
            ],
          ],
        ),
      ),
    );
  }

  List<Transaction> _recent(Report report) => ([
    ...report.transactions,
  ]..sort((a, b) => b.date.compareTo(a.date))).take(5).toList();
}

class _CheckInCard extends StatelessWidget {
  const _CheckInCard({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final today = isoDate(DateTime.now());
    final hasTransaction = state.hasTransactionsOn(today);
    final checkedIn = state.checkedInOn(today);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Icon(Icons.local_fire_department_rounded, color: accent),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${state.currentStreak} day streak',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    checkedIn
                        ? hasTransaction
                              ? 'Today counted from a transaction'
                              : 'You checked in today'
                        : 'Keep your daily money log going',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
            if (checkedIn)
              const Icon(Icons.check_circle_rounded, color: good)
            else
              TextButton(
                onPressed: () => _checkIn(context, today),
                child: const Text('Check in'),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _checkIn(BuildContext context, String today) async {
    if (state.hasTransactionsOn(today)) return;
    final yesterday = isoDate(DateTime.now().subtract(const Duration(days: 1)));
    final repeated = _consecutiveNoTransactionDays(yesterday) >= 2;
    if (repeated) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Confirm no transactions'),
          content: const Text(
            'Several days in a row have no transactions. Did you have cash or offline purchases to add?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Review later'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('No purchases to add'),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    }
    state.markNoTransactions(today);
  }

  int _consecutiveNoTransactionDays(String fromDay) {
    var date = DateTime.parse(fromDay);
    var count = 0;
    while (state.noTransactionDays.contains(isoDate(date))) {
      count++;
      date = date.subtract(const Duration(days: 1));
    }
    return count;
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(
          child: Text(
            'Pocket',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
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
      (AddTab.receipt, Icons.document_scanner_rounded, 'Scan'),
      (AddTab.voice, Icons.mic_rounded, 'Speak'),
      (AddTab.manual, Icons.edit_rounded, 'Type'),
      (AddTab.bank, Icons.sms_rounded, 'Paste SMS'),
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

class _QuestionCard extends StatelessWidget {
  const _QuestionCard(this.question, {this.onAnswer});

  final Question question;
  final VoidCallback? onAnswer;

  @override
  Widget build(BuildContext context) {
    final (title, icon) =
        _questionStyles[question.kind] ??
        (question.kind, Icons.help_outline_rounded);
    return SizedBox(
      width: 280,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 18, color: accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Text(
                  question.message,
                  maxLines: onAnswer == null ? 4 : 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (onAnswer != null) ...[
                const SizedBox(height: 2),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: onAnswer,
                    icon: const Icon(Icons.edit_note_rounded, size: 18),
                    label: const Text('Answer'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _answerQuestion(
  BuildContext context,
  AppState state,
  Question question,
) async {
  final answer = await showDialog<String>(
    context: context,
    builder: (_) => _AnswerDialog(question: question),
  );
  if (answer == null) return;
  try {
    await state.answerQuestion(question, answer);
  } on ApiException catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(e.message)));
  }
}

class _AnswerDialog extends StatefulWidget {
  const _AnswerDialog({required this.question});

  final Question question;

  @override
  State<_AnswerDialog> createState() => _AnswerDialogState();
}

class _AnswerDialogState extends State<_AnswerDialog> {
  static const _categories = [
    'Food',
    'Food/Meals',
    'Food/Coffee',
    'Food/Delivery',
    'Transport',
    'Education',
    'Entertainment',
    'Shopping',
    'Other',
  ];

  final _date = TextEditingController();
  String? _selected;

  @override
  void initState() {
    super.initState();
    _selected = switch (widget.question.kind) {
      'ambiguous' => 'income',
      'unknown_category' => 'Food',
      _ => null,
    };
  }

  @override
  void dispose() {
    _date.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.question.kind;
    final choices = switch (kind) {
      'ambiguous' => const {
        'income': 'Income',
        'repayment': 'Repayment / shared money',
      },
      'unknown_category' => {
        for (final category in _categories) category: category,
      },
      _ => const <String, String>{},
    };

    return AlertDialog(
      title: Text(_questionStyles[kind]?.$1 ?? 'Answer question'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.question.message),
          const SizedBox(height: 16),
          if (choices.isNotEmpty)
            DropdownButtonFormField<String>(
              initialValue: _selected,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: kind == 'ambiguous'
                    ? 'Choose an answer'
                    : 'Category',
              ),
              items: [
                for (final entry in choices.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (value) => setState(() => _selected = value),
            )
          else
            TextField(
              controller: _date,
              autofocus: true,
              keyboardType: TextInputType.datetime,
              decoration: const InputDecoration(
                labelText: 'Date',
                hintText: '12/10 or 12/10/2026',
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final answer = choices.isNotEmpty ? _selected : _date.text.trim();
            if (answer != null && answer.isNotEmpty) {
              Navigator.pop(context, answer);
            }
          },
          child: const Text('Apply answer'),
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
