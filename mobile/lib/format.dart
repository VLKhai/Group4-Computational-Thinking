String vnd(num amount) {
  final digits = amount.abs().round().toString();
  final grouped = digits.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+$)'),
    (_) => ',',
  );
  return '${amount < 0 ? '−' : ''}$grouped ₫';
}

String compact(num amount) {
  if (amount >= 1000000) return '${_trim(amount / 1000000)}M';
  if (amount >= 1000) return '${_trim(amount / 1000)}k';
  return amount.round().toString();
}

String _trim(num value) =>
    value.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '');

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
const _longMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String shortDate(String iso) {
  final d = DateTime.parse(iso);
  return '${_months[d.month - 1]} ${d.day}';
}

String longDate(String iso) {
  final d = DateTime.parse(iso);
  return '${_longMonths[d.month - 1]} ${d.day}, ${d.year}';
}

String monthLabel(String month) {
  final parts = month.split('-');
  return '${_longMonths[int.parse(parts[1]) - 1]} ${parts[0]}';
}

String isoDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
