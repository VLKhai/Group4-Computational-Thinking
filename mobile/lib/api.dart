import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

/// Override with `--dart-define=API_URL=http://192.168.1.5:8000`, or in Settings.
String defaultServerUrl() {
  const configured = String.fromEnvironment('API_URL');
  if (configured.isNotEmpty) return configured;
  // A release web build is served by the API itself (scripts/serve_phone.py).
  if (kIsWeb && kReleaseMode) return Uri.base.origin;
  // The Android emulator reaches the host computer through 10.0.2.2.
  return !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? 'http://10.0.2.2:8000'
      : 'http://127.0.0.1:8000';
}

class ApiException implements Exception {
  ApiException(this.message, {this.notBuilt = false, this.statusCode});

  final String message;

  /// The backend module behind this feature is not implemented yet (HTTP 501).
  final bool notBuilt;
  final int? statusCode;

  @override
  String toString() => message;
}

const defaultCategoryChoices = [
  'Food/Meals',
  'Food/Coffee',
  'Food/Delivery',
  'Food',
  'Transport',
  'Education',
  'Entertainment',
  'Shopping',
  'Other',
];

class AccountSettings {
  const AccountSettings({
    required this.savingsGoal,
    required this.budget,
    required this.priority,
    required this.keywords,
  });

  factory AccountSettings.fromJson(Map<String, dynamic> j) => AccountSettings(
    savingsGoal: (j['savings_goal'] as num).toInt(),
    budget: {
      for (final e in (j['budget'] as Map? ?? const {}).entries)
        e.key as String: (e.value as num).toInt(),
    },
    priority: {
      for (final e in (j['priority'] as Map? ?? const {}).entries)
        e.key as String: e.value as String,
    },
    keywords: {
      for (final e in (j['keywords'] as Map? ?? const {}).entries)
        e.key as String: [for (final w in e.value as List) w as String],
    },
  );

  final int savingsGoal;
  final Map<String, int> budget;
  final Map<String, String> priority;
  final Map<String, List<String>> keywords;

  List<String> get categories => budget.keys.toList();

  Map<String, List<String>> get subcategories {
    final result = <String, List<String>>{};
    final allowed = {for (final c in budget.keys) c.toLowerCase(): c};
    for (final key in [...priority.keys, ...keywords.keys]) {
      final idx = key.indexOf('/');
      if (idx <= 0 || idx == key.length - 1) continue;
      final cat = allowed[key.substring(0, idx).trim().toLowerCase()];
      final sub = key.substring(idx + 1).trim();
      if (cat != null && sub.isNotEmpty) {
        final list = result.putIfAbsent(cat, () => []);
        if (!list.contains(sub)) list.add(sub);
      }
    }
    return result;
  }

  List<String> get categoryChoices {
    final subs = subcategories;
    final out = <String>[];
    for (final cat in budget.keys) {
      for (final sub in subs[cat] ?? const <String>[]) {
        out.add('$cat/$sub');
      }
      out.add(cat);
    }
    return out;
  }

  AccountSettings copyWith({
    int? savingsGoal,
    Map<String, int>? budget,
    Map<String, String>? priority,
    Map<String, List<String>>? keywords,
  }) => AccountSettings(
    savingsGoal: savingsGoal ?? this.savingsGoal,
    budget: budget ?? this.budget,
    priority: priority ?? this.priority,
    keywords: keywords ?? this.keywords,
  );

  Map<String, dynamic> toJson() => {
    'savings_goal': savingsGoal,
    'budget': budget,
    'priority': priority,
    'keywords': keywords,
  };
}

class Item {
  const Item(this.channel, this.content);

  factory Item.fromJson(Map<String, dynamic> json) =>
      Item(json['channel'] as String, json['content'] as String);

  final String channel;
  final String content;

  Map<String, dynamic> toJson() => {'channel': channel, 'content': content};
}

class Transaction {
  Transaction(Map<String, dynamic> j)
    : id = j['id'],
      date = j['date'],
      amount = j['amount'],
      type = j['type'],
      merchant = j['merchant'] ?? '',
      category = j['category'],
      subcategory = j['subcategory'],
      sources = List<String>.from(j['sources'] ?? const []),
      status = j['status'];

  final String id;
  final String date;
  final int amount;
  final String type;
  final String merchant;
  final String? category;
  final String? subcategory;
  final List<String> sources;
  final String status;

  bool get counted => status == 'Confirmed';
}

class Question {
  Question(Map<String, dynamic> j)
    : kind = j['kind'],
      message = j['message'],
      transactionId = j['transaction_id'];

  final String kind;
  final String message;
  final String? transactionId;

  bool get canAnswer =>
      transactionId != null &&
      {'ambiguous', 'unknown_category', 'missing_field'}.contains(kind);
}

class ClarificationAnswer {
  const ClarificationAnswer({
    required this.kind,
    required this.transactionId,
    required this.answer,
  });

  ClarificationAnswer.fromJson(Map<String, dynamic> json)
    : kind = json['kind'] as String,
      transactionId = json['transaction_id'] as String,
      answer = json['answer'] as String;

  final String kind;
  final String transactionId;
  final String answer;

  Map<String, dynamic> toJson() => {
    'kind': kind,
    'transaction_id': transactionId,
    'answer': answer,
  };
}

class RouteInfo {
  RouteInfo(Map<String, dynamic> j)
    : requested = j['requested'],
      used = j['used'],
      fallback = j['fallback'];

  final String requested;

  /// Null when no reader could use the item.
  final String? used;
  final bool fallback;
}

class CategoryStatus {
  CategoryStatus(Map<String, dynamic> j)
    : category = j['category'],
      spent = j['spent'],
      limit = j['limit'],
      percent = (j['percent'] as num).toDouble(),
      level = j['level'],
      expectedByToday = j['expected_by_today'] as int?,
      aheadOfPace = j['ahead_of_pace'] as bool? ?? false;

  final String category;
  final int spent;
  final int limit;
  final double percent;
  final String level;

  /// What a steady pace would have spent by today (P12); null when unknown.
  final int? expectedByToday;
  final bool aheadOfPace;
}

/// Stage E: this month's spending against the usual level learned from past months.
class Forecast {
  Forecast(Map<String, dynamic> j)
    : category = j['category'],
      months = j['months'],
      alpha = (j['alpha'] as num).toDouble(),
      alphaReason = j['alpha_reason'],
      estimate = j['estimate'],
      alertLevel = j['alert_level'],
      spent = j['spent'],
      aboveAlert = j['above_alert'];

  final String category;
  final int months;
  final double alpha;
  final String alphaReason;
  final int estimate;
  final int alertLevel;
  final int spent;
  final bool aboveAlert;
}

/// E0 (P11): a payment that repeats around the same day every month.
class Recurring {
  Recurring(Map<String, dynamic> j)
    : merchant = j['merchant'],
      amount = j['amount'],
      type = j['type'],
      day = j['day'];

  final String merchant;
  final int amount;
  final String type;
  final int day;
}

class Report {
  Report(Map<String, dynamic> j)
    : month = j['month'],
      income = j['summary']['total_income'],
      expenses = j['summary']['total_expenses'],
      remaining = j['summary']['remaining'],
      savingsGoal = j['summary']['savings_goal'],
      goalAchieved = j['summary']['goal_achieved'],
      budget = [for (final b in j['budget']) CategoryStatus(b)],
      transactions = [for (final t in j['transactions']) Transaction(t)],
      advice = List<String>.from(j['advice']),
      questions = [for (final q in j['questions']) Question(q)],
      routes = [for (final r in j['routes']) RouteInfo(r)],
      daily = {
        for (final d in j['daily_expenses'])
          d['date'] as String: d['amount'] as int,
      },
      outsideMonth = Set<String>.from(j['outside_month']),
      forecast = [for (final f in j['forecast'] ?? const []) Forecast(f)],
      recurring = [for (final r in j['recurring'] ?? const []) Recurring(r)],
      spending = {
        for (final e in (j['spending'] as Map? ?? const {}).entries)
          e.key as String: e.value as int,
      };

  /// The month under analysis, 'YYYY-MM'.
  final String month;
  final int income;
  final int expenses;
  final int remaining;
  final int savingsGoal;
  final bool goalAchieved;
  final List<CategoryStatus> budget;
  final List<Transaction> transactions;
  final List<String> advice;
  final List<Question> questions;
  final List<RouteInfo> routes;
  final Map<String, int> daily;
  final Set<String> outsideMonth;
  final List<Forecast> forecast;
  final List<Recurring> recurring;

  /// This month's spending per category and Food subcategory, kept for later forecasts.
  final Map<String, int> spending;
}

class ReceiptDraft {
  ReceiptDraft(Map<String, dynamic> j)
    : amount = j['amount'],
      date = j['date'],
      description = j['description'] ?? '';

  final int? amount;
  final String? date;
  final String description;
}

/// How the server read one new item, shown for confirmation before it is added.
class PreviewItem {
  PreviewItem(Map<String, dynamic> j)
    : readable = j['readable'] as bool,
      used = j['used'] as String?,
      amount = j['amount'] as int?,
      type = j['type'] as String?,
      date = j['date'] as String?,
      needsDate = j['needs_date'] as bool? ?? false,
      description = j['description'] as String? ?? '',
      category = j['category'] as String?,
      needsCategory = j['needs_category'] as bool? ?? false,
      ambiguous = j['ambiguous'] as bool? ?? false;

  final bool readable;

  /// Reader that understood the item ('bank', 'manual', 'voice', ...).
  final String? used;
  final int? amount;

  /// 'Expense', 'Income' or 'Transfer'.
  final String? type;
  final String? date;
  final bool needsDate;
  final String description;

  /// 'Food/Coffee', 'Transport', 'Income', ...
  final String? category;
  final bool needsCategory;

  /// Incoming money that may be a friend paying back ('tra tien').
  final bool ambiguous;
}

class Scenario {
  Scenario(Map<String, dynamic> j)
    : id = j['id'],
      module = j['module'],
      title = j['title'],
      useCase = j['use_case'],
      items = [for (final i in j['items']) Item.fromJson(i)];

  final String id;
  final String module;
  final String title;
  final String useCase;
  final List<Item> items;
}

class ScenarioCheck {
  ScenarioCheck(Map<String, dynamic> j)
    : type = j['type'],
      expected = j['expected'],
      actual = j['actual'],
      passed = j['passed'];

  final String type;
  final Object? expected;
  final Object? actual;
  final bool passed;
}

class TraceStage {
  TraceStage(Map<String, dynamic> j)
    : stage = j['stage'],
      transactions = [for (final t in j['transactions']) Transaction(t)];

  final String stage;
  final List<Transaction> transactions;
}

class ScenarioResult {
  ScenarioResult(Map<String, dynamic> j)
    : passed = j['passed'],
      checks = [for (final c in j['checks']) ScenarioCheck(c)],
      trace = [for (final s in j['trace']) TraceStage(s)],
      report = Report(j['report']);

  final bool passed;
  final List<ScenarioCheck> checks;
  final List<TraceStage> trace;
  final Report report;
}

class ApiClient {
  ApiClient(this.baseUrl);

  final String baseUrl;
  static const _timeout = Duration(seconds: 30);

  Future<dynamic> _send(
    Future<http.Response> Function() call, {
    Duration timeout = _timeout,
  }) async {
    final http.Response response;
    try {
      response = await call().timeout(timeout);
    } catch (_) {
      throw ApiException(
        "Can't reach the server at $baseUrl. Is the API running?",
      );
    }
    final body = utf8.decode(response.bodyBytes);
    if (response.statusCode < 300) return jsonDecode(body);

    Object? detail;
    try {
      detail = jsonDecode(body)['detail'];
    } catch (_) {}
    final message = detail is Map && detail['message'] is String
        ? detail['message'] as String
        : detail is String
        ? detail
        : 'The server rejected the request (${response.statusCode}).';
    throw ApiException(
      message,
      notBuilt: response.statusCode == 501,
      statusCode: response.statusCode,
    );
  }

  Future<dynamic> _get(String path) =>
      _send(() => http.get(Uri.parse('$baseUrl$path')));

  Future<dynamic> _post(String path, [Object? body]) => _send(
    () => http.post(
      Uri.parse('$baseUrl$path'),
      headers: {'Content-Type': 'application/json'},
      body: body == null ? null : jsonEncode(body),
    ),
  );

  Future<dynamic> _upload(
    String path,
    Uint8List bytes,
    String name,
    MediaType type, {
    Duration timeout = _timeout,
  }) => _send(timeout: timeout, () async {
    final request = http.MultipartRequest('POST', Uri.parse('$baseUrl$path'))
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: name,
          contentType: type,
        ),
      );
    return http.Response.fromStream(await request.send());
  });

  Future<Map<String, dynamic>> config() async => await _get('/api/config');

  /// Returns the account's display name.
  Future<String> signUp(String name, String email, String password) async =>
      (await _post('/api/signup', {
            'name': name,
            'email': email,
            'password': password,
          }))['name']
          as String;

  Future<String> signIn(String email, String password) async =>
      (await _post('/api/signin', {
            'email': email,
            'password': password,
          }))['name']
          as String;

  /// The sample month, its date, and synthetic spending for the months before it.
  Future<(List<Item>, String, Map<String, Map<String, int>>)> sample() async {
    final j = await _get('/api/sample');
    return (
      [for (final i in j['items']) Item.fromJson(i)],
      j['today'] as String,
      {
        for (final m in (j['month_totals'] as Map? ?? const {}).entries)
          m.key as String: {
            for (final e in (m.value as Map).entries) e.key as String: e.value as int,
          },
      },
    );
  }

  Map<String, dynamic> _reportRequest(
    List<Item> items,
    String today,
    List<ClarificationAnswer> answers,
    Map<String, List<int>> pastMonths, {
    AccountSettings? settings,
  }) => {
    'items': [for (final i in items) i.toJson()],
    'today': today,
    'answers': [for (final answer in answers) answer.toJson()],
    'past_months': pastMonths,
    if (settings != null) 'settings': settings.toJson(),
  };

  Future<Report> analyze(
    List<Item> items,
    String today, {
    List<ClarificationAnswer> answers = const [],
    Map<String, List<int>> pastMonths = const {},
    AccountSettings? settings,
  }) async => Report(
    await _post(
      '/api/analyze',
      _reportRequest(items, today, answers, pastMonths, settings: settings),
    ),
  );

  Future<Report> answer(
    List<Item> items,
    String today,
    List<ClarificationAnswer> answers, {
    Map<String, List<int>> pastMonths = const {},
    AccountSettings? settings,
  }) async => Report(
    await _post(
      '/api/answer',
      _reportRequest(items, today, answers, pastMonths, settings: settings),
    ),
  );

  /// Reads new items without adding them, so the user can confirm them first.
  Future<List<PreviewItem>> preview(
    List<Item> items,
    String today, {
    AccountSettings? settings,
  }) async {
    final j = await _post('/api/preview', {
      'items': [for (final i in items) i.toJson()],
      'today': today,
      if (settings != null) 'settings': settings.toJson(),
    });
    return [for (final p in j['items']) PreviewItem(p)];
  }

  /// Remembers the category chosen for a merchant, so it is filed there from now on.
  Future<void> rememberCategory(
    String merchant,
    String category, {
    AccountSettings? settings,
  }) => _post('/api/remember-category', {
    'merchant': merchant,
    'category': category,
    if (settings != null) ...{
      'valid_categories': settings.categories,
      'valid_subcategories': settings.subcategories,
    },
  });

  Future<ReceiptDraft> readReceipt(Uint8List bytes, String mime) async {
    final parts = mime.split('/');
    return ReceiptDraft(
      await _upload(
        '/api/receipt',
        bytes,
        'receipt.${parts[1]}',
        MediaType(parts[0], parts[1]),
      ),
    );
  }

  Future<String> transcribe(Uint8List bytes, String filename) async {
    final j = await _upload(
      '/api/voice',
      bytes,
      filename,
      MediaType('application', 'octet-stream'),
      // Speech-to-text runs on the server's CPU, and its first call loads the model.
      timeout: const Duration(minutes: 2),
    );
    return j['transcript'] as String;
  }

  Future<List<Scenario>> scenarios() async => [
    for (final s in await _get('/api/scenarios')) Scenario(s),
  ];

  Future<ScenarioResult> runScenario(String id) async =>
      ScenarioResult(await _post('/api/scenarios/$id/run'));
}
