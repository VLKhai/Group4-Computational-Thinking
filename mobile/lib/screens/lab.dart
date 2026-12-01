import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../format.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart' hide Banner;
import '../widgets/common.dart' as common show Banner;

/// Team test screen: each scenario runs the real pipeline and shows what every stage produced.
class LabScreen extends StatefulWidget {
  const LabScreen({super.key});

  @override
  State<LabScreen> createState() => _LabScreenState();
}

class _LabScreenState extends State<LabScreen> {
  List<Scenario>? _scenarios;
  final _results = <String, ScenarioResult>{};
  final _errors = <String, String>{};
  bool _running = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_scenarios == null && !_running) _runAll();
  }

  Future<void> _runAll() async {
    final api = AppScope.of(context).api;
    setState(() {
      _running = true;
      _error = null;
    });
    try {
      final scenarios = await api.scenarios();
      if (mounted) setState(() => _scenarios = scenarios);
      for (final s in scenarios) {
        try {
          final result = await api.runScenario(s.id);
          if (mounted) {
            setState(() {
              _results[s.id] = result;
              _errors.remove(s.id);
            });
          }
        } on ApiException catch (e) {
          if (mounted) setState(() => _errors[s.id] = e.message);
        }
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
    if (mounted) setState(() => _running = false);
  }

  @override
  Widget build(BuildContext context) {
    final scenarios = _scenarios ?? const <Scenario>[];
    final passed = _results.values.where((r) => r.passed).length;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _runAll,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Test Lab',
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: _running ? null : _runAll,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Run all'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Restart the API after changing Python code, then run again.',
              style: TextStyle(
                fontSize: 12.5,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            if (_error != null) ...[
              common.Banner(
                message: _error!,
                color: critical,
                icon: Icons.cloud_off_rounded,
              ),
              const SizedBox(height: 14),
            ],
            if (scenarios.isNotEmpty) ...[
              Text(
                '$passed of ${scenarios.length} passing',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              AnimatedMeter(fraction: passed / scenarios.length, color: good),
              const SizedBox(height: 14),
            ],
            for (final (i, s) in scenarios.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _ScenarioCard(
                  scenario: s,
                  result: _results[s.id],
                  error: _errors[s.id],
                ).rise(i),
              ),
          ],
        ),
      ),
    );
  }
}

class _ScenarioCard extends StatelessWidget {
  const _ScenarioCard({required this.scenario, this.result, this.error});

  final Scenario scenario;
  final ScenarioResult? result;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final (color, icon, label) = error != null
        ? (critical, Icons.error_rounded, 'Error')
        : result == null
        ? (muted, Icons.hourglass_empty_rounded, 'Running')
        : result!.passed
        ? (good, Icons.check_circle_rounded, 'Pass')
        : (critical, Icons.cancel_rounded, 'Fail');
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: result == null
            ? null
            : () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      _ScenarioDetail(scenario: scenario, result: result!),
                ),
              ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      scenario.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${scenario.module} · ${scenario.useCase}',
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                    if (error != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        error!,
                        style: const TextStyle(fontSize: 12, color: critical),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 4),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScenarioDetail extends StatelessWidget {
  const _ScenarioDetail({required this.scenario, required this.result});

  final Scenario scenario;
  final ScenarioResult result;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Scaffold(
      appBar: AppBar(title: Text(scenario.useCase)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Text(
            scenario.title,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(scenario.module, style: TextStyle(fontSize: 12.5, color: muted)),
          const SectionTitle('Checks'),
          Card(
            child: Column(
              children: [
                for (final c in result.checks)
                  ListTile(
                    dense: true,
                    leading: Icon(
                      c.passed
                          ? Icons.check_circle_rounded
                          : Icons.cancel_rounded,
                      color: c.passed ? good : critical,
                    ),
                    title: Text(
                      c.type,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      'Expected: ${c.expected}\nActual: ${c.actual}',
                    ),
                  ),
              ],
            ),
          ),
          const SectionTitle('Input'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final i in scenario.items)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: SelectableText(
                        '${i.channel} :: ${i.content}',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SectionTitle('Routing'),
          Card(
            child: Column(
              children: [
                for (final r in result.report.routes)
                  ListTile(
                    dense: true,
                    leading: Icon(
                      r.used == null
                          ? Icons.help_outline_rounded
                          : r.fallback
                          ? Icons.alt_route_rounded
                          : Icons.arrow_forward_rounded,
                      color: r.used == null
                          ? critical
                          : (r.fallback ? warning : good),
                    ),
                    title: Text(
                      '${r.requested} → ${r.used ?? 'asks the user'}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: r.fallback ? const Text('Fallback') : null,
                  ),
              ],
            ),
          ),
          const SectionTitle('Pipeline stages'),
          for (final stage in result.trace)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: ExpansionTile(
                  shape: const Border(),
                  title: Text(
                    stage.stage,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: Text(
                    '${stage.transactions.length} transactions',
                    style: const TextStyle(fontSize: 12),
                  ),
                  children: [
                    for (final t in stage.transactions) TransactionTile(t),
                  ],
                ),
              ),
            ),
          const SectionTitle('Result'),
          Text(
            'Income ${vnd(result.report.income)} · Expenses ${vnd(result.report.expenses)}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          for (final q in result.report.questions)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text(
                '[${q.kind}] ${q.message}',
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
          for (final a in result.report.advice)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text('Advice: $a', style: const TextStyle(fontSize: 12.5)),
            ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50)),
            onPressed: () async {
              final navigator = Navigator.of(context);
              await state.replaceItems(scenario.items, date: '2026-10-20');
              navigator.pop();
            },
            icon: const Icon(Icons.open_in_new_rounded),
            label: const Text('Open this data in the app'),
          ),
        ],
      ),
    );
  }
}
