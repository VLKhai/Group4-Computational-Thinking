import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../reminders.dart';
import '../state.dart';
import '../theme.dart';
import 'categories.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final _server = TextEditingController(text: AppScope.of(context).serverUrl);

  @override
  void dispose() {
    _server.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final settings = state.accountSettings;
    final totalBudget =
        settings?.budget.values.fold<int>(0, (sum, value) => sum + value) ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.account_circle_rounded),
              title: Text(state.accountName ?? ''),
              trailing: TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  state.signOut();
                },
                child: const Text('Sign out'),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.savings_rounded),
                  title: const Text('Monthly savings goal'),
                  subtitle: Text(
                    settings == null
                        ? 'Connect to server to load defaults'
                        : vnd(settings.savingsGoal),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => settings == null
                      ? state.refresh()
                      : _editSavingsGoal(context, state, settings.savingsGoal),
                ),
                ListTile(
                  leading: const Icon(Icons.category_rounded),
                  title: const Text('Category budgets & priorities'),
                  subtitle: Text(
                    settings == null
                        ? 'Connect to server to load defaults'
                        : '${settings.budget.length} categories · Total ${vnd(totalBudget)}',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const CategoriesScreen()),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _server,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'Server address',
              helperText: 'On a real phone, use your computer\'s Wi-Fi address',
              suffixIcon: IconButton(
                tooltip: 'Save and connect',
                icon: const Icon(Icons.check_rounded),
                onPressed: () => state.setServerUrl(_server.text),
              ),
            ),
            onSubmitted: state.setServerUrl,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                state.error == null ? Icons.check_circle_rounded : Icons.cloud_off_rounded,
                size: 16,
                color: state.error == null ? good : critical,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  state.busy ? 'Connecting…' : (state.error ?? 'Connected'),
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.event_rounded),
                  title: const Text('Date for undated entries'),
                  subtitle: Text(longDate(state.today)),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                      initialDate: DateTime.parse(state.today),
                    );
                    if (picked != null) state.setToday(isoDate(picked));
                  },
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.notifications_active_rounded),
                  title: const Text('Meal reminders'),
                  subtitle: Text(
                    'A short note before lunch and dinner '
                    '(${mealReminders.map((m) => m.time).join(' and ')})',
                  ),
                  value: state.remindersOn,
                  onChanged: (on) async {
                    final messenger = ScaffoldMessenger.of(context);
                    state.setRemindersOn(on);
                    if (!on) return;
                    final permission = await requestNotificationPermission();
                    if (permission != 'granted') {
                      messenger.showSnackBar(const SnackBar(
                        content: Text(
                          'Notifications are not allowed here, so reminders show '
                          'on the Home screen while the app is open.',
                        ),
                      ));
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.dark_mode_rounded),
                  title: const Text('Theme'),
                  trailing: DropdownButton<ThemeMode>(
                    value: state.themeMode,
                    underline: const SizedBox.shrink(),
                    onChanged: (m) => state.setThemeMode(m!),
                    items: const [
                      DropdownMenuItem(value: ThemeMode.system, child: Text('System')),
                      DropdownMenuItem(value: ThemeMode.light, child: Text('Light')),
                      DropdownMenuItem(value: ThemeMode.dark, child: Text('Dark')),
                    ],
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.auto_awesome_rounded),
                  title: const Text('Load the sample month'),
                  subtitle: const Text('Replaces your current records'),
                  onTap: state.loadSample,
                ),
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded),
                  title: const Text('Clear all records'),
                  // Back to the real month after the sample moved the date to October.
                  onTap: () => state.replaceItems(const [], date: isoDate(DateTime.now())),
                ),
                ListTile(
                  leading: const Icon(Icons.replay_rounded),
                  title: const Text('Show the welcome screens again'),
                  onTap: () {
                    Navigator.of(context).pop();
                    state.finishOnboarding(false);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Records (${state.items.length})',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          for (final (i, item) in state.items.indexed)
            Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                dense: true,
                tileColor: _unread(state, i) ? critical.withValues(alpha: 0.12) : null,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                title: Text(item.content, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(item.channel),
                trailing: IconButton(
                  tooltip: 'Remove',
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () => state.removeItem(i),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The report is older than [AppState.items] while a refresh is running.
bool _unread(AppState state, int index) {
  final routes = state.report?.routes;
  return routes != null && index < routes.length && routes[index].used == null;
}

Future<void> _editSavingsGoal(
  BuildContext context,
  AppState state,
  int current,
) async {
  final nextGoal = await showDialog<int>(
    context: context,
    builder: (_) => _EditSavingsGoalDialog(initialGoal: current),
  );
  if (nextGoal != null) {
    await state.updateSavingsGoal(nextGoal);
  }
}

class _EditSavingsGoalDialog extends StatefulWidget {
  const _EditSavingsGoalDialog({required this.initialGoal});

  final int initialGoal;

  @override
  State<_EditSavingsGoalDialog> createState() => _EditSavingsGoalDialogState();
}

class _EditSavingsGoalDialogState extends State<_EditSavingsGoalDialog> {
  late final _controller = TextEditingController(text: widget.initialGoal.toString());
  String? _validationError;

  static const _presets = [
    (0, '0 ₫'),
    (500000, '500k'),
    (1000000, '1M'),
    (2000000, '2M'),
    (5000000, '5M'),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = int.tryParse(
      _controller.text.replaceAll(RegExp(r'[,.\s]'), ''),
    );
    if (parsed == null || parsed < 0) {
      setState(() => _validationError = 'Enter 0 or a positive amount');
      return;
    }
    Navigator.pop(context, parsed);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Monthly savings goal'),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _controller,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Target savings (VND)',
                errorText: _validationError,
              ),
              onChanged: (_) {
                if (_validationError != null) {
                  setState(() => _validationError = null);
                }
              },
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final (amount, label) in _presets)
                  ActionChip(
                    label: Text(label),
                    onPressed: () {
                      _controller.text = amount.toString();
                      if (_validationError != null) {
                        setState(() => _validationError = null);
                      }
                    },
                  ),
              ],
            ),
          ],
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
