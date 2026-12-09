import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../state.dart';
import '../widgets/common.dart' hide Banner;

const _filters = ['All', 'Income', 'Expense', 'Not counted'];

class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  String _filter = 'All';
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final report = state.report;
    final rows = (report?.transactions ?? []).where((t) {
      if (_filter == 'Not counted' && t.counted) return false;
      if ((_filter == 'Income' || _filter == 'Expense') &&
          (t.type != _filter || !t.counted)) {
        return false;
      }
      final text = '${t.merchant} ${t.category ?? ''}'.toLowerCase();
      return text.contains(_query.trim().toLowerCase());
    }).toList()..sort((a, b) => b.date.compareTo(a.date));

    final children = <Widget>[];
    String? day;
    for (final t in rows) {
      if (t.date != day) {
        day = t.date;
        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Text(
              longDate(t.date),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        );
      }
      children.add(
        TransactionTile(t, outside: report!.outsideMonth.contains(t.id)),
      );
    }

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Text(
              'Activity',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                hintText: 'Search transactions',
                prefixIcon: Icon(Icons.search_rounded),
                isDense: true,
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
            child: Row(
              children: [
                for (final f in _filters)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(f),
                      selected: _filter == f,
                      onSelected: (_) => setState(() => _filter = f),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: rows.isEmpty
                ? Center(
                    child: Text(
                      report == null
                          ? 'Add a record to see it here.'
                          : 'No transactions match.',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.only(bottom: 100),
                    children: children,
                  ),
          ),
        ],
      ),
    );
  }
}
