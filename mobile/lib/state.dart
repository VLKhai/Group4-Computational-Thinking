import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'format.dart';

class AppState extends ChangeNotifier {
  AppState._(this._prefs)
    : onboarded = _prefs.getBool('onboarded') ?? false,
      accountName = _prefs.getString('accountName'),
      accountEmail = _prefs.getString('accountEmail'),
      serverUrl = _prefs.getString('serverUrl') ?? defaultServerUrl(),
      today = _prefs.getString('today') ?? isoDate(DateTime.now()),
      themeMode = ThemeMode.values[_prefs.getInt('themeMode') ?? 0],
      clarificationAnswers = [
        for (final raw
            in _prefs.getStringList('clarificationAnswers') ?? const <String>[])
          ClarificationAnswer.fromJson(jsonDecode(raw)),
      ],
      jarPercentages = _readJarPercentages(_prefs),
      noTransactionDays =
          _prefs.getStringList('noTransactionDays')?.toSet() ?? <String>{},
      lastActiveDate = _prefs.getString('lastActiveDate'),
      remindersOn = _prefs.getBool('remindersOn') ?? false,
      monthTotals = _readMonthTotals(_prefs),
      currentStreak = _prefs.getInt('currentStreak') ?? 0,
      items = [
        for (final raw in _prefs.getStringList('items') ?? const <String>[])
          Item.fromJson(jsonDecode(raw)),
      ] {
    accountSettings = _readAccountSettings(_prefs, _settingsKey);
  }

  /// Creates an [AppState] backed by [prefs] without firing an initial network refresh.
  static AppState fromPrefs(SharedPreferences prefs) => AppState._(prefs);

  static Future<AppState> load() async {
    final state = AppState._(await SharedPreferences.getInstance());
    if (state.accountName != null) state.recordDailyVisit();
    state.refresh();
    return state;
  }

  final SharedPreferences _prefs;

  bool onboarded;

  /// Display name and normalized email of the signed-in account; null while signed out.
  String? accountName;
  String? accountEmail;
  AccountSettings? accountSettings;
  String serverUrl;
  ThemeMode themeMode;
  List<Item> items;
  List<ClarificationAnswer> clarificationAnswers;
  List<double> jarPercentages;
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
    final months = monthTotals.keys.where((m) => m.compareTo(current) < 0).toList()..sort();
    final keys = {for (final m in months) ...monthTotals[m]!.keys};
    return {
      for (final k in keys) k: [for (final m in months) monthTotals[m]![k] ?? 0],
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

  String? month;
  Report? report;
  bool busy = false;
  String? error;

  ApiClient get api => ApiClient(serverUrl);

  String get _settingsKey => 'settings_${accountEmail ?? 'default'}';

  List<String> get categoryChoices =>
      accountSettings?.categoryChoices ?? defaultCategoryChoices;

  void _saveAccountSettings() {
    final settings = accountSettings;
    if (settings == null) return;
    _prefs.setString(_settingsKey, jsonEncode(settings.toJson()));
  }

  Future<void> refresh() async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      final config = await api.config();
      if (accountSettings == null &&
          config.containsKey('budget') &&
          config.containsKey('savings_goal')) {
        accountSettings = AccountSettings.fromJson(config);
        _saveAccountSettings();
      }
      report = items.isEmpty
          ? null
          : await api.analyze(
              items,
              today,
              answers: clarificationAnswers,
              pastMonths: pastMonths,
              settings: accountSettings,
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
            settings: accountSettings,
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
        settings: accountSettings,
      );
      month = report!.month;
      clarificationAnswers = nextAnswers;
      _saveAnswers();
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
    final normalizedEmail = email.trim().toLowerCase();
    accountName = name == null
        ? await api.signIn(email, password)
        : await api.signUp(name, email, password);
    accountEmail = normalizedEmail;
    _prefs.setString('accountName', accountName!);
    _prefs.setString('accountEmail', normalizedEmail);
    accountSettings = _readAccountSettings(_prefs, _settingsKey);
    recordDailyVisit();
    refresh();
  }

  void signOut() {
    accountName = null;
    accountEmail = null;
    accountSettings = null;
    _prefs.remove('accountName');
    _prefs.remove('accountEmail');
    notifyListeners();
  }

  Future<void> updateSavingsGoal(int goal) async {
    if (goal < 0) throw ArgumentError('Savings goal must be non-negative.');
    final current = accountSettings;
    if (current == null) return;
    accountSettings = current.copyWith(savingsGoal: goal);
    _saveAccountSettings();
    if (items.isNotEmpty) {
      await refresh();
    } else {
      notifyListeners();
    }
  }

  Future<void> addCategory({
    required String name,
    required int limit,
    required String priority,
    required List<String> keywords,
  }) async {
    final trimmed = name.trim();
    final current = accountSettings;
    if (current == null) return;
    _validateCategoryName(trimmed, current.budget.keys);
    if (limit <= 0) throw ArgumentError('Monthly limit must be greater than 0.');

    final nextBudget = {...current.budget, trimmed: limit};
    final nextPriority = {...current.priority, trimmed: priority};
    final nextKeywords = {
      ...current.keywords,
      trimmed: _normalizeKeywords(keywords),
    };
    accountSettings = current.copyWith(
      budget: nextBudget,
      priority: nextPriority,
      keywords: nextKeywords,
    );
    _saveAccountSettings();
    if (items.isNotEmpty) {
      await refresh();
    } else {
      notifyListeners();
    }
  }

  Future<void> updateCategory({
    required String oldName,
    required String newName,
    required int limit,
    required String priority,
    required List<String> keywords,
    Map<String, String>? subPriorities,
    Map<String, List<String>>? subKeywords,
  }) async {
    final current = accountSettings;
    if (current == null || !current.budget.containsKey(oldName)) return;
    final trimmed = newName.trim();
    if (oldName.toLowerCase() == 'other' && trimmed.toLowerCase() != 'other') {
      throw ArgumentError('The Other category cannot be renamed.');
    }
    _validateCategoryName(
      trimmed,
      current.budget.keys.where((k) => k != oldName),
    );
    if (limit <= 0) throw ArgumentError('Monthly limit must be greater than 0.');

    final nextBudget = <String, int>{};
    for (final entry in current.budget.entries) {
      nextBudget[entry.key == oldName ? trimmed : entry.key] =
          entry.key == oldName ? limit : entry.value;
    }

    final oldPrefix = '${oldName.toLowerCase()}/';
    final nextPriority = <String, String>{};
    for (final entry in current.priority.entries) {
      if (entry.key == oldName) continue;
      if (entry.key.toLowerCase().startsWith(oldPrefix)) {
        final sub = entry.key.substring(oldPrefix.length);
        nextPriority['$trimmed/$sub'] = subPriorities?[sub] ?? entry.value;
      } else {
        nextPriority[entry.key] = entry.value;
      }
    }
    if (subPriorities != null) {
      for (final entry in subPriorities.entries) {
        nextPriority['$trimmed/${entry.key}'] = entry.value;
      }
    }
    nextPriority[trimmed] = priority;

    final nextKeywords = <String, List<String>>{};
    for (final entry in current.keywords.entries) {
      if (entry.key == oldName) continue;
      if (entry.key.toLowerCase().startsWith(oldPrefix)) {
        final sub = entry.key.substring(oldPrefix.length);
        nextKeywords['$trimmed/$sub'] = _normalizeKeywords(
          subKeywords?[sub] ?? entry.value,
        );
      } else {
        nextKeywords[entry.key] = entry.value;
      }
    }
    if (subKeywords != null) {
      for (final entry in subKeywords.entries) {
        nextKeywords['$trimmed/${entry.key}'] = _normalizeKeywords(entry.value);
      }
    }
    nextKeywords[trimmed] = _normalizeKeywords(keywords);

    if (oldName != trimmed) {
      _migrateCategoryReferences(oldName, trimmed);
    }

    accountSettings = current.copyWith(
      budget: nextBudget,
      priority: nextPriority,
      keywords: nextKeywords,
    );
    _saveAccountSettings();
    if (items.isNotEmpty) {
      await refresh();
    } else {
      notifyListeners();
    }
  }

  Future<void> deleteCategory(String name) async {
    final current = accountSettings;
    if (current == null || !current.budget.containsKey(name)) return;
    if (name.toLowerCase() == 'other') {
      throw ArgumentError('The Other category cannot be deleted.');
    }

    final prefix = '${name.toLowerCase()}/';
    final nextBudget = {...current.budget}..remove(name);
    final nextPriority = {
      for (final e in current.priority.entries)
        if (e.key != name && !e.key.toLowerCase().startsWith(prefix))
          e.key: e.value,
    };
    final nextKeywords = {
      for (final e in current.keywords.entries)
        if (e.key != name && !e.key.toLowerCase().startsWith(prefix))
          e.key: e.value,
    };

    _migrateCategoryReferences(name, 'Other', stripSubcategory: true);

    accountSettings = current.copyWith(
      budget: nextBudget,
      priority: nextPriority,
      keywords: nextKeywords,
    );
    _saveAccountSettings();
    if (items.isNotEmpty) {
      await refresh();
    } else {
      notifyListeners();
    }
  }

  Future<void> resetAccountSettings() async {
    _prefs.remove(_settingsKey);
    accountSettings = null;
    await refresh();
  }

  void _migrateCategoryReferences(
    String oldName,
    String newName, {
    bool stripSubcategory = false,
  }) {
    final oldLower = oldName.toLowerCase();
    final oldPrefix = '$oldLower/';
    var answersChanged = false;
    final nextAnswers = <ClarificationAnswer>[];
    for (final a in clarificationAnswers) {
      if (a.kind == 'unknown_category') {
        final ansLower = a.answer.toLowerCase();
        if (ansLower == oldLower) {
          nextAnswers.add(ClarificationAnswer(
            kind: a.kind,
            transactionId: a.transactionId,
            answer: newName,
          ));
          answersChanged = true;
          continue;
        }
        if (ansLower.startsWith(oldPrefix)) {
          final sub = a.answer.substring(oldPrefix.length);
          nextAnswers.add(ClarificationAnswer(
            kind: a.kind,
            transactionId: a.transactionId,
            answer: stripSubcategory ? newName : '$newName/$sub',
          ));
          answersChanged = true;
          continue;
        }
      }
      nextAnswers.add(a);
    }
    if (answersChanged) {
      clarificationAnswers = nextAnswers;
      _saveAnswers();
    }

    if (!stripSubcategory) {
      var totalsChanged = false;
      final nextTotals = <String, Map<String, int>>{};
      for (final monthEntry in monthTotals.entries) {
        final updatedMonth = <String, int>{};
        for (final catEntry in monthEntry.value.entries) {
          final key = catEntry.key;
          final keyLower = key.toLowerCase();
          if (keyLower == oldLower) {
            updatedMonth[newName] =
                (updatedMonth[newName] ?? 0) + catEntry.value;
            totalsChanged = true;
          } else if (keyLower.startsWith(oldPrefix)) {
            final sub = key.substring(oldPrefix.length);
            final mapped = '$newName/$sub';
            updatedMonth[mapped] =
                (updatedMonth[mapped] ?? 0) + catEntry.value;
            totalsChanged = true;
          } else {
            updatedMonth[key] = catEntry.value;
          }
        }
        nextTotals[monthEntry.key] = updatedMonth;
      }
      if (totalsChanged) {
        monthTotals = nextTotals;
        _saveMonthTotals();
      }
    }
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
          for (final e in (m.value as Map).entries) e.key as String: e.value as int,
        },
    };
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

AccountSettings? _readAccountSettings(SharedPreferences prefs, String key) {
  final raw = prefs.getString(key);
  if (raw == null || raw.isEmpty) return null;
  try {
    return AccountSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  } catch (_) {
    return null;
  }
}

void _validateCategoryName(String name, Iterable<String> existing) {
  final lower = name.toLowerCase();
  if (name.isEmpty ||
      name.contains('/') ||
      lower == 'income' ||
      lower == 'transfer') {
    throw ArgumentError('Enter a valid category name (cannot be Income, Transfer, or contain /).');
  }
  if (existing.any((c) => c.toLowerCase() == lower)) {
    throw ArgumentError('A category named "$name" already exists.');
  }
}

List<String> _normalizeKeywords(List<String> raw) {
  final seen = <String>[];
  for (final word in raw) {
    final cleaned = word.trim().toLowerCase();
    if (cleaned.isNotEmpty && !seen.contains(cleaned)) {
      seen.add(cleaned);
    }
  }
  return seen;
}
