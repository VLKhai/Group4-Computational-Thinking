import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../state.dart';
import '../theme.dart';

const _pages = [
  (
    'assets/photos/coffee.jpg',
    'A clearer view of your money',
    'Bring notes, bank messages and receipts together in one monthly report.',
  ),
  (
    'assets/photos/table.jpg',
    'No double counting',
    'The assistant combines duplicate records and asks when something is unclear.',
  ),
  (
    'assets/photos/desk.jpg',
    'Advice with real numbers',
    'See where your month went and get savings steps based on what you actually spent.',
  ),
];

class Onboarding extends StatefulWidget {
  const Onboarding({super.key});

  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  final _controller = PageController();
  int _page = 0;

  void _next() {
    if (_page == _pages.length - 1) {
      AppScope.of(context).finishOnboarding(true);
    } else {
      _controller.nextPage(
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _skip() => AppScope.of(context).finishOnboarding(true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: brandDeep,
      body: Stack(
        fit: StackFit.expand,
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: _pages.length,
            onPageChanged: (p) => setState(() => _page = p),
            itemBuilder: (_, i) => AnimatedBuilder(
              animation: _controller,
              builder: (_, _) {
                final offset =
                    _controller.hasClients &&
                        _controller.position.haveDimensions
                    ? _controller.page! - i
                    : 0.0;
                return ClipRect(
                  child: Transform.translate(
                    offset: Offset(offset * 90, 0), // parallax
                    child: Transform.scale(
                      scale: 1.2,
                      // The tint keeps the blank phone screen in the photo from standing out.
                      child: Image.asset(
                        _pages[i].$1,
                        fit: BoxFit.cover,
                        color: brandDeep.withValues(alpha: 0.45),
                        colorBlendMode: BlendMode.multiply,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, 0.4, 0.75],
                  colors: [
                    Color(0x330B3B3C),
                    Color(0x660B3B3C),
                    Color(0xFF0B3B3C),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.savings_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Pocket',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _skip,
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Skip'),
                      ),
                    ],
                  ),
                  const Spacer(),
                  if (_pages[_page].$2.isNotEmpty)
                    KeyedSubtree(
                      key: ValueKey(_page),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                                _pages[_page].$2,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 32,
                                  height: 1.15,
                                  fontWeight: FontWeight.w700,
                                ),
                              )
                              .animate()
                              .fadeIn(duration: 400.ms)
                              .slideY(begin: 0.2, end: 0),
                          if (_pages[_page].$3.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text(
                                  _pages[_page].$3,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 15,
                                    height: 1.45,
                                  ),
                                )
                                .animate(delay: 100.ms)
                                .fadeIn(duration: 400.ms)
                                .slideY(begin: 0.2, end: 0),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: 28),
                  Row(
                    children: [
                      for (var i = 0; i < _pages.length; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          margin: const EdgeInsets.only(right: 6),
                          width: i == _page ? 26 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: i == _page ? accent : Colors.white30,
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                      const Spacer(),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: brandDeep,
                          padding: const EdgeInsets.symmetric(horizontal: 28),
                        ),
                        onPressed: _next,
                        child: Text(
                          _page == _pages.length - 1 ? 'Get started' : 'Next',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
