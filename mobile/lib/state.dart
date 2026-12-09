import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'format.dart';
import 'notify_stub.dart' if (dart.library.js_interop) 'notify_web.dart';

class AppState extends ChangeNotifier {
  AppState._(this._prefs)
    : onboarded = _prefs.getBool('onboarded') ?? false,
      accountName = _prefs.getString('accountName'),
      serverUrl = _prefs.getString('serverUrl') ?? defaultServerUrl(),
      today = _prefs.getString('today') ?? isoDate(DateTime.now()),
      themeMode = ThemeMode.values[_prefs.getInt('themeMode') ?? 0],
      clarificationAnswers = [
        for (final raw
            in _prefs.getStringList('clarificationAnswers') ?? const <String>[])
          ClarificationAnswer.fromJson(jsonDecode(raw)),
      ],
      jarPercentages = _readJarPercentages(_prefs),
      userBudget = _readUserBudget(_prefs),
      userSavingsGoal = _prefs.getInt('userSavingsGoal'),
      noTransactionDays =
          _prefs.getStringList('noTransactionDays')?.toSet() ?? <String>{},
      lastActiveDate = _prefs.getString('lastActiveDate'),
      remindersOn = _prefs.getBool('remindersOn') ?? false,
      monthTotals = _readMonthTotals(_prefs),
      currentStreak = _prefs.getInt('currentStreak') ?? 0,
      items = [
        for (final raw in _prefs.getStringList('items') ?? const <String>[])
          Item.fromJson(jsonDecode(raw)),
      ];

  static Future<AppState> load() async {
    final state = AppState._(await SharedPreferences.getInstance());
    if (state.accountName != null) state.recordDailyVisit();
    state.refresh();
    return state;
  }

  final SharedPreferences _prefs;

  bool onboarded;

  /// Display name of the signed-in account; null while signed out.
  String? accountName;
  String serverUrl;
  ThemeMode themeMode;
  List<Item> items;
  List<ClarificationAnswer> clarificationAnswers;
  List<double> jarPercentages;

  /// Monthly limit per category set by the user, VND. Empty until the user sets it,
  /// so the server's configured limits apply.
  Map<String, int> userBudget;

  /// Savings goal set by the user, VND; null keeps the server's configured goal.
  int? userSavingsGoal;
  Set<String> noTransactionDays;

  /// Last local calendar date on which the signed-in user opened the app.
  String? lastActiveDate;
  int currentStreak;

  /// Date used for entries that don't say when they happened.
  String today;

  /// Spending per category for each month the app has seen, 'YYYY-MM' -> key -> VND.
  /// Earlier months feed the forecast (stage E) for the month being analysed.
  Map<String, Map<String, int>> monthTotals;

  /// Past months' spending per category, oldest first, for the month of [today].
  Map<String, List<int>> get pastMonths {
    final current = today.substring(0, 7);
    final months =
        monthTotals.keys.where((m) => m.compareTo(current) < 0).toList()
          ..sort();
    final keys = {for (final m in months) ...monthTotals[m]!.keys};
    return {
      for (final k in keys)
        k: [for (final m in months) monthTotals[m]![k] ?? 0],
    };
  }

  void _rememberMonth(Report r) {
    monthTotals = {...monthTotals, r.month: r.spending};
    _saveMonthTotals();
  }

  void _saveMonthTotals() =>
      _prefs.setString('monthTotals', jsonEncode(monthTotals));

  /// Short nudges before lunch and dinner (see reminders.dart).
  bool remindersOn;

  /// The meal reminder showing on Home, as (title, message); null when there is none.
  (String, String)? reminderBanner;

  bool get attentionNotifications =>
      _prefs.getBool('attentionNotifications') ?? false;

  void setAttentionNotifications(bool value) {
    _prefs.setBool('attentionNotifications', value);
    notifyListeners();
    if (value) _notifyAttention();
  }

  void _notifyAttention() {
    if (!attentionNotifications || accountName == null || error != null) return;
    final r = report;
    if (r == null) {
      _prefs.remove('financialEventsV2');
      return;
    }
    if (notificationPermission() != 'granted') return;
    final events = <String, (String, String)>{};
    final pending = r.questions
        .where((q) => q.canAnswer || q.kind == 'unreadable')
        .toList();
    for (final q in pending) {
      final key = jsonEncode(['record', q.kind, q.transactionId, q.message]);
      events[key] = (
        'Records need review',
        'Open Pocket to confirm your records.',
      );
    }
    for (final b in r.budget) {
      if (b.level == 'Over budget' || b.percent >= 80) {
        final over = b.level == 'Over budget';
        events[jsonEncode([
          'budget',
          r.month,
          b.category,
          over ? 'over' : 'near',
        ])] = (
          over ? 'Budget exceeded' : 'Budget nearing limit',
          'Review your category budget in Pocket.',
        );
      }
    }
    for (final f in r.forecast.where((f) => f.aboveAlert)) {
      events[jsonEncode(['forecast', r.month, f.category])] = (
        'Unusual spending',
        'Review your spending trends in Pocket.',
      );
    }
    final seen =
        _prefs.getStringList('financialEventsV2')?.toSet() ?? <String>{};
    final active = events.keys.toSet();
    final fresh = active.difference(seen);
    // Group new events by kind, not by transaction, to avoid notification bursts.
    final groups = {for (final key in fresh) events[key]!};
    for (final (title, body) in groups) {
      showNotification('Pocket: $title', body);
    }
    // Retain active events only: a resolved issue can notify again if it recurs.
    _prefs.setStringList('financialEventsV2', active.toList());
  }

  String? month;
  Report? report;
  Map<String, int> categoryBudgets = {};
  int savingsGoal = 0;
  bool busy = false;
  String? error;

  ApiClient get api => ApiClient(serverUrl);

  Future<void> refresh() async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      final config = await api.config();
      categoryBudgets = Map<String, int>.from(config['budget'] as Map);
      savingsGoal = config['savings_goal'] as int;
      report = items.isEmpty
          ? null
          : await api.analyze(
              items,
              today,
              answers: clarificationAnswers,
              pastMonths: pastMonths,
              budget: userBudget,
              savingsGoal: userSavingsGoal,
            );
      if (report != null) _rememberMonth(report!);
      month = report?.month ?? config['month'] as String;
    } on ApiException catch (e) {
      if (e.statusCode == 409 && clarificationAnswers.isNotEmpty) {
        // Local answers may refer to a previous set of transactions. Discard
        // them and retry so the current report and its questions can load.
        clarificationAnswers = [];
        _saveAnswers();
        try {
          report = await api.analyze(
            items,
            today,
            pastMonths: pastMonths,
            budget: userBudget,
            savingsGoal: userSavingsGoal,
          );
          month = report!.month;
          error = 'An old saved answer expired. Please review the current questions.';
        } on ApiException catch (retryError) {
          error = retryError.message;
        }
      } else {
        error = e.message;
      }
    }
    busy = false;
    notifyListeners();
    _notifyAttention();
  }

  Future<void> saveBudgets(Map<String, int> budgets) async {
    categoryBudgets = await api.updateBudget(budgets);
    notifyListeners();
    await refresh();
  }

  Future<void> saveSavingsGoal(int goal) async {
    savingsGoal = await api.updateSavingsGoal(goal);
    notifyListeners();
    await refresh();
  }

  void _saveItems() => _prefs.setStringList('items', [
    for (final i in items) jsonEncode(i.toJson()),
  ]);

  void _saveAnswers() => _prefs.setStringList('clarificationAnswers', [
    for (final answer in clarificationAnswers) jsonEncode(answer.toJson()),
  ]);

  void setJarPercentages(List<double> values) {
    if (values.length != 6 ||
        values.any((value) => !value.isFinite || value < 0) ||
        (values.fold<double>(0, (sum, value) => sum + value) - 100).abs() >
            0.01) {
      throw ArgumentError(
        'Six jar percentages must be non-negative and total 100%.',
      );
    }
    jarPercentages = List<double>.of(values);
    _prefs.setStringList(
      'jarPercentages',
      jarPercentages.map((value) => value.toString()).toList(),
    );
    notifyListeners();
  }

  /// Saves the user's category limits and savings goal, then rebuilds the report.
  Future<void> setBudgetAndGoal(Map<String, int> budget, int savingsGoal) async {
    if (budget.values.any((limit) => limit <= 0) || savingsGoal < 0) {
      throw ArgumentError('Limits must be above 0 and the goal cannot be negative.');
    }
    userBudget = Map<String, int>.of(budget);
    userSavingsGoal = savingsGoal;
    _prefs.setString('userBudget', jsonEncode(userBudget));
    _prefs.setInt('userSavingsGoal', savingsGoal);
    await refresh();
  }

  void markNoTransactions(String date) {
    noTransactionDays = {...noTransactionDays, date};
    _prefs.setStringList(
      'noTransactionDays',
      noTransactionDays.toList()..sort(),
    );
    notifyListeners();
  }

  bool hasTransactionsOn(String date) =>
      report?.transactions.any((t) => t.date == date && t.counted) ?? false;

  bool checkedInOn(String date) =>
      hasTransactionsOn(date) || noTransactionDays.contains(date);

  /// Counts one app visit per local calendar day. Reopening on the same day
  /// does not add to the streak; missing a full day resets it on the next visit.
  void recordDailyVisit() {
    final today = isoDate(DateTime.now());
    if (lastActiveDate == today) return;

    final previous = lastActiveDate;
    if (previous == null) {
      currentStreak = 1;
    } else {
      final last = DateTime.parse(previous);
      final now = DateTime.now();
      final daysSinceLastVisit = DateTime(
        now.year,
        now.month,
        now.day,
      ).difference(DateTime(last.year, last.month, last.day)).inDays;
      currentStreak = daysSinceLastVisit == 1 ? currentStreak + 1 : 1;
    }

    lastActiveDate = today;
    _prefs.setString('lastActiveDate', today);
    _prefs.setInt('currentStreak', currentStreak);
    notifyListeners();
  }

  /// Adds items and returns the answerable questions about the new transactions, so the
  /// app can ask them right away instead of leaving them in the list for later.
  Future<List<Question>> addItems(List<Item> added) async {
    final before = {for (final t in report?.transactions ?? const []) t.id};
    items = [...items, ...added];
    _saveItems();
    await refresh();
    return [
      for (final q in report?.questions ?? const <Question>[])
        if (q.canAnswer && !before.contains(q.transactionId)) q,
    ];
  }

  Future<void> removeItem(int index) async {
    items = [...items]..removeAt(index);
    clarificationAnswers = [];
    _saveAnswers();
    _saveItems();
    await refresh();
  }

  Future<void> replaceItems(List<Item> next, {String? date}) async {
    items = next;
    clarificationAnswers = [];
    _saveAnswers();
    _saveItems();
    if (next.isEmpty) {
      // Clearing everything also forgets earlier months (e.g. the sample's history).
      monthTotals = {};
      _saveMonthTotals();
    }
    if (date != null) {
      today = date;
      _prefs.setString('today', date);
    }
    await refresh();
  }

  Future<void> answerQuestion(Question question, String answer) async {
    final transactionId = question.transactionId;
    if (!question.canAnswer || transactionId == null) return;

    final nextAnswers = [
      ...clarificationAnswers,
      ClarificationAnswer(
        kind: question.kind,
        transactionId: transactionId,
        answer: answer,
      ),
    ];
    busy = true;
    error = null;
    notifyListeners();
    try {
      report = await api.answer(
        items,
        today,
        nextAnswers,
        pastMonths: pastMonths,
        budget: userBudget,
        savingsGoal: userSavingsGoal,
      );
      month = report!.month;
      clarificationAnswers = nextAnswers;
      _saveAnswers();
      _rememberMonth(report!);
      _notifyAttention();
    } on ApiException catch (e) {
      error = e.message;
      rethrow;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> loadSample() async {
    try {
      final (sample, date, history) = await api.sample();
      monthTotals = history;
      _saveMonthTotals();
      await replaceItems(sample, date: date);
    } on ApiException catch (e) {
      error = e.message;
      notifyListeners();
    }
  }

  /// Signs in, or creates the account first when [name] is given. Throws [ApiException].
  Future<void> signIn(String email, String password, {String? name}) async {
    accountName = name == null
        ? await api.signIn(email, password)
        : await api.signUp(name, email, password);
    _prefs.setString('accountName', accountName!);
    recordDailyVisit();
    notifyListeners();
  }

  void signOut() {
    accountName = null;
    _prefs.remove('accountName');
    notifyListeners();
  }

  void finishOnboarding(bool done) {
    onboarded = done;
    _prefs.setBool('onboarded', done);
    notifyListeners();
  }

  Future<void> setServerUrl(String url) async {
    serverUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    _prefs.setString('serverUrl', serverUrl);
    await refresh();
  }

  Future<void> setToday(String date) async {
    today = date;
    _prefs.setString('today', date);
    await refresh();
  }

  void setRemindersOn(bool on) {
    remindersOn = on;
    _prefs.setBool('remindersOn', on);
    if (!on) reminderBanner = null;
    notifyListeners();
  }

  /// The day a meal reminder last fired, so each one fires at most once a day.
  String? lastReminded(String id) => _prefs.getString('reminded_$id');

  void markReminded(String id, String day, String title, String message) {
    _prefs.setString('reminded_$id', day);
    reminderBanner = (title, message);
    notifyListeners();
  }

  void dismissReminder() {
    reminderBanner = null;
    notifyListeners();
  }

  void setThemeMode(ThemeMode mode) {
    themeMode = mode;
    _prefs.setInt('themeMode', mode.index);
    notifyListeners();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required super.notifier, required super.child});

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

Map<String, Map<String, int>> _readMonthTotals(SharedPreferences prefs) {
  try {
    final raw = jsonDecode(prefs.getString('monthTotals') ?? '{}') as Map;
    return {
      for (final m in raw.entries)
        m.key as String: {
          for (final e in (m.value as Map).entries)
            e.key as String: e.value as int,
        },
    };
  } catch (_) {
    return {};
  }
}

Map<String, int> _readUserBudget(SharedPreferences prefs) {
  try {
    final raw = jsonDecode(prefs.getString('userBudget') ?? '{}') as Map;
    final budget = {for (final e in raw.entries) e.key as String: e.value as int};
    return budget.values.every((limit) => limit > 0) ? budget : {};
  } catch (_) {
    return {};
  }
}

List<double> _readJarPercentages(SharedPreferences prefs) {
  const List<double> defaults = [55, 10, 10, 10, 10, 5];
  final saved = prefs.getStringList('jarPercentages');
  if (saved == null || saved.length != 6) return defaults;

  final values = saved.map(double.tryParse).toList();
  if (values.any((value) => value == null || !value.isFinite || value < 0)) {
    return defaults;
  }
  final percentages = [for (final value in values) value!];
  final total = percentages.fold<double>(0, (sum, value) => sum + value);
  return (total - 100).abs() <= 0.01 ? percentages : defaults;
}
