import 'package:material_ui/material_ui.dart';

import 'screens/auth.dart';
import 'screens/onboarding.dart';
import 'screens/shell.dart';
import 'state.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = await AppState.load();
  runApp(AppScope(notifier: state, child: const FinanceApp()));
}

class FinanceApp extends StatelessWidget {
  const FinanceApp({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return MaterialApp(
      title: 'Pocket',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: state.themeMode,
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 450),
        child: !state.onboarded
            ? const Onboarding()
            : state.accountName == null
            ? const AuthScreen()
            : const Shell(),
      ),
    );
  }
}
