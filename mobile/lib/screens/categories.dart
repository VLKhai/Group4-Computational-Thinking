import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../format.dart';
import '../state.dart';
import '../widgets/common.dart';

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final settings = state.accountSettings;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Categories'),
        actions: [
          if (settings != null)
            TextButton(
              onPressed: () => _confirmReset(context, state),
              child: const Text('Reset'),
            ),
        ],
      ),
      body: settings == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Connect to the server to load your default categories.'),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: state.busy ? null : state.refresh,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Text(
                  'Adjust monthly limits and mark categories as Essential or Low priority '
                  'for savings advice.',
                  style: TextStyle(fontSize: 13, color: muted),
                ),
                const SizedBox(height: 10),
                Text(
                  'Total monthly budget: ${vnd(settings.budget.values.fold<int>(0, (s, v) => s + v))}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                const SizedBox(height: 12),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (final entry in settings.budget.entries)
                        ListTile(
                          leading: CategoryIcon(entry.key, size: 40),
                          title: Text(
                            entry.key,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${vnd(entry.value)} · ${_prioritySummary(settings, entry.key)}',
                            style: TextStyle(fontSize: 12.5, color: muted),
                          ),
                          trailing: const Icon(Icons.edit_outlined, size: 20),
                          onTap: () => _editCategory(context, state, settings, entry.key),
                        ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

String _prioritySummary(AccountSettings settings, String category) {
  final keys = settings.priorityKeysFor(category);
  if (keys.isEmpty) return 'Essential';
  if (keys.length == 1 && keys.first == category) {
    return settings.priority[category] ?? 'Essential';
  }
  return [
    for (final k in keys) '${k.split('/').last}: ${settings.priority[k] ?? 'Essential'}',
  ].join(', ');
}

Future<void> _confirmReset(BuildContext context, AppState state) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Reset defaults?'),
      content: const Text(
        'Restore the default savings goal, category budgets, and priorities for this account.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Reset'),
        ),
      ],
    ),
  );
  if (confirmed == true) {
    await state.resetAccountSettings();
  }
}

Future<void> _editCategory(
  BuildContext context,
  AppState state,
  AccountSettings settings,
  String category,
) async {
  final saved = await showDialog<({int limit, String? top, Map<String, String>? subs})>(
    context: context,
    builder: (_) => _EditCategoryDialog(settings: settings, category: category),
  );

  if (saved != null) {
    await state.updateCategorySettings(
      category: category,
      limit: saved.limit,
      priority: saved.top,
      subPriorities: saved.subs,
    );
  }
}

class _EditCategoryDialog extends StatefulWidget {
  const _EditCategoryDialog({required this.settings, required this.category});

  final AccountSettings settings;
  final String category;

  @override
  State<_EditCategoryDialog> createState() => _EditCategoryDialogState();
}

class _EditCategoryDialogState extends State<_EditCategoryDialog> {
  late final _limitController = TextEditingController(
    text: (widget.settings.budget[widget.category] ?? 0).toString(),
  );
  late final List<String> _keys = widget.settings.priorityKeysFor(widget.category);
  late final bool _hasSubcategories = _keys.any((k) => k.contains('/'));
  late String _topPriority = widget.settings.priority[widget.category] ?? 'Essential';
  late final Map<String, String> _subPriorities = {
    for (final k in _keys)
      if (k.contains('/')) k: widget.settings.priority[k] ?? 'Essential',
  };
  String? _validationError;

  @override
  void dispose() {
    _limitController.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = int.tryParse(
      _limitController.text.replaceAll(RegExp(r'[,.\s]'), ''),
    );
    if (parsed == null || parsed <= 0) {
      setState(() => _validationError = 'Enter an amount greater than 0');
      return;
    }
    Navigator.pop(context, (
      limit: parsed,
      top: _hasSubcategories ? null : _topPriority,
      subs: _hasSubcategories ? Map<String, String>.of(_subPriorities) : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          CategoryIcon(widget.category, size: 32),
          const SizedBox(width: 10),
          Expanded(child: Text(widget.category)),
        ],
      ),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _limitController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Monthly budget limit (VND)',
                  errorText: _validationError,
                ),
                onChanged: (_) {
                  if (_validationError != null) {
                    setState(() => _validationError = null);
                  }
                },
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 16),
              const Text(
                'Priority (for savings advice)',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              if (_hasSubcategories)
                for (final key in _subPriorities.keys) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 4),
                    child: Text(
                      key.split('/').last,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
                    ),
                  ),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'Essential', label: Text('Essential')),
                      ButtonSegment(value: 'Low', label: Text('Low')),
                    ],
                    selected: {_subPriorities[key]!},
                    onSelectionChanged: (s) =>
                        setState(() => _subPriorities[key] = s.first),
                  ),
                ]
              else
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 'Essential', label: Text('Essential')),
                    ButtonSegment(value: 'Low', label: Text('Low')),
                  ],
                  selected: {_topPriority},
                  onSelectionChanged: (s) =>
                      setState(() => _topPriority = s.first),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}
