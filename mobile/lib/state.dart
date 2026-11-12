import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'format.dart';

class AppState extends ChangeNotifier {
  AppState._(this._prefs)
    : onboarded = _prefs.getBool('onboarded') ?? false,
      serverUrl = _prefs.getString('serverUrl') ?? defaultServerUrl(),
      today = _prefs.getString('today') ?? isoDate(DateTime.now()),
      themeMode = ThemeMode.values[_prefs.getInt('themeMode') ?? 0],
      clarificationAnswers = [
        for (final raw
            in _prefs.getStringList('clarificationAnswers') ?? const <String>[])
          ClarificationAnswer.fromJson(jsonDecode(raw)),
      ],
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
  String serverUrl;
  ThemeMode themeMode;
  List<Item> items;
  List<ClarificationAnswer> clarificationAnswers;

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
      month = (await api.config())['month'] as String;
      report = items.isEmpty
          ? null
          : await api.analyze(items, today, answers: clarificationAnswers);
    } on ApiException catch (e) {
      error = e.message;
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
