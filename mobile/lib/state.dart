import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'format.dart';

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
      jarPercentages =
          _prefs.getStringList('jarPercentages')?.map(double.parse).toList() ??
          [55, 10, 10, 10, 10, 5],
      noTransactionDays =
          _prefs.getStringList('noTransactionDays')?.toSet() ?? {},
      items = [
        for (final raw in _prefs.getStringList('items') ?? const <String>[])
          Item.fromJson(jsonDecode(raw)),
      ];

  static Future<AppState> load() async {
    final state = AppState._(await SharedPreferences.getInstance());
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
  Set<String> noTransactionDays;

  /// Date used for entries that don't say when they happened.
  String today;

  String? month;
  Report? report;
  bool busy = false;
  String? error;

  ApiClient get api => ApiClient(serverUrl);

  Future<void> refresh() async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      final config = await api.config();
      report = items.isEmpty
          ? null
          : await api.analyze(items, today, answers: clarificationAnswers);
      month = report?.month ?? config['month'] as String;
    } on ApiException catch (e) {
      if (e.statusCode == 409 && clarificationAnswers.isNotEmpty) {
        // Local answers may refer to a previous set of transactions. Discard
        // them and retry so the current report and its questions can load.
        clarificationAnswers = [];
        _saveAnswers();
        try {
          report = await api.analyze(items, today);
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
    jarPercentages = values;
    _prefs.setStringList(
      'jarPercentages',
      values.map((v) => v.toString()).toList(),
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

  int get currentStreak {
    var day = DateTime.now();
    if (!checkedInOn(isoDate(day))) day = day.subtract(const Duration(days: 1));
    var streak = 0;
    while (checkedInOn(isoDate(day))) {
      streak++;
      day = day.subtract(const Duration(days: 1));
    }
    return streak;
  }

  Future<void> addItems(List<Item> added) async {
    items = [...items, ...added];
    _saveItems();
    await refresh();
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
      report = await api.answer(items, today, nextAnswers);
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
      final (sample, date) = await api.sample();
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
