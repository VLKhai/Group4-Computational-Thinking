import 'package:intl/intl.dart';

class TemporalResult {
  final String date;
  final String cleanedTranscript;

  TemporalResult({required this.date, required this.cleanedTranscript});
}

class TemporalLogicProcessor {
  static TemporalResult process(String inputTranscript) {
    if (inputTranscript.isEmpty) {
      return TemporalResult(
        date: DateFormat('dd/MM/yyyy').format(DateTime.now()),
        cleanedTranscript: '',
      );
    }

    String lowerInput = inputTranscript.toLowerCase();
    DateTime targetDate = DateTime.now();
    String cleanedStr = inputTranscript;

    final List<String> todayKeywords = ['hôm nay', 'today'];
    final List<String> yesterdayKeywords = ['hôm qua', 'yesterday'];

    bool dateFound = false;

    for (String keyword in yesterdayKeywords) {
      if (lowerInput.contains(keyword)) {
        targetDate = DateTime.now().subtract(const Duration(days: 1));
        cleanedStr = cleanedStr.replaceAll(RegExp(keyword, caseSensitive: false), '').trim();
        dateFound = true;
        break;
      }
    }

    if (!dateFound) {
      for (String keyword in todayKeywords) {
        if (lowerInput.contains(keyword)) {
          cleanedStr = cleanedStr.replaceAll(RegExp(keyword, caseSensitive: false), '').trim();
          break;
        }
      }
    }

    cleanedStr = cleanedStr.replaceAll(RegExp(r'\s+'), ' ').trim();

    return TemporalResult(
      date: DateFormat('dd/MM/yyyy').format(targetDate),
      cleanedTranscript: cleanedStr,
    );
  }
}