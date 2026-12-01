import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'notify_stub.dart' if (dart.library.js_interop) 'notify_web.dart';
import 'state.dart';

export 'notify_stub.dart'
    if (dart.library.js_interop) 'notify_web.dart'
    show notificationPermission, requestNotificationPermission;

/// A short nudge shortly before a meal, when people are about to spend.
class MealReminder {
  const MealReminder(this.id, this.hour, this.minute, this.title, this.body);

  final String id;
  final int hour;
  final int minute;
  final String title;
  final String body;

  String get time =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  /// Due from its time until an hour later, so opening the app at 11:40 still shows it.
  bool dueAt(DateTime now) {
    final start = DateTime(now.year, now.month, now.day, hour, minute);
    return !now.isBefore(start) &&
        now.difference(start) < const Duration(hours: 1);
  }
}

const mealReminders = [
  MealReminder(
    'lunch',
    11,
    0,
    'Lunch soon',
    'Add what you spend on lunch right after paying. It takes 5 seconds.',
  ),
  MealReminder(
    'dinner',
    17,
    30,
    'Dinner soon',
    'Add what you spend on dinner right after paying. It takes 5 seconds.',
  ),
];

/// Checks once a minute while the app is open and fires each reminder once a day: a system
/// notification when the browser allows it, and a banner on the Home screen either way.
class ReminderScheduler extends StatefulWidget {
  const ReminderScheduler({super.key, required this.child});

  final Widget child;

  @override
  State<ReminderScheduler> createState() => _ReminderSchedulerState();
}

class _ReminderSchedulerState extends State<ReminderScheduler> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _check());
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _check() {
    if (!mounted) return;
    final state = AppScope.of(context);
    if (!state.remindersOn) return;
    final now = DateTime.now();
    final today = isoDate(now);
    for (final meal in mealReminders) {
      if (meal.dueAt(now) && state.lastReminded(meal.id) != today) {
        state.markReminded(meal.id, today, meal.title, meal.body);
        showNotification(meal.title, meal.body);
      }
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
