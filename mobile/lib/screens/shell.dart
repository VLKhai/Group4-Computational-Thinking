import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'activity.dart';
import 'add_sheet.dart';
import 'budget.dart';
import 'calendar.dart';
import 'home.dart';
import 'lab.dart';

/// The Test Lab is for the team; a release build shows it only with --dart-define=SHOW_LAB=true.
const _showLabFlag = bool.fromEnvironment('SHOW_LAB');
final _showLab = _showLabFlag || !kReleaseMode;

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(
        onSeeAll: () => setState(() => _tab = 1),
        onBudget: () => setState(() => _tab = 2),
      ),
      const ActivityScreen(),
      const BudgetScreen(),
      const CalendarScreen(),
      if (_showLab) const LabScreen(),
    ];
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final destinations = <(IconData, IconData, String)>[
      (Icons.home_outlined, Icons.home_rounded, 'Home'),
      (Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Activity'),
      (Icons.pie_chart_outline_rounded, Icons.pie_chart_rounded, 'Budget'),
      (Icons.calendar_month_outlined, Icons.calendar_month_rounded, 'Calendar'),
      if (_showLab) (Icons.science_outlined, Icons.science_rounded, 'Test Lab'),
    ];
    final page = AnimatedSwitcher(
      duration: const Duration(milliseconds: 240),
      child: KeyedSubtree(key: ValueKey(_tab), child: pages[_tab]),
    );
    return Scaffold(
      body: wide
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _tab,
                  extended: true,
                  onDestinationSelected: (t) => setState(() => _tab = t),
                  destinations: [
                    for (final (icon, selected, label) in destinations)
                      NavigationRailDestination(
                        icon: Icon(icon),
                        selectedIcon: Icon(selected),
                        label: Text(label),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1160),
                      child: page,
                    ),
                  ),
                ),
              ],
            )
          : page,
      floatingActionButton: _showLab && _tab == pages.length - 1
          ? null
          : FloatingActionButton.extended(
              onPressed: () => showAddSheet(context),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add'),
            ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (t) => setState(() => _tab = t),
              destinations: [
                for (final (icon, selected, label) in destinations)
                  NavigationDestination(
                    icon: Icon(icon),
                    selectedIcon: Icon(selected),
                    label: label,
                  ),
              ],
            ),
    );
  }
}
