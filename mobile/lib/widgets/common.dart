import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../api.dart';
import '../format.dart';
import '../theme.dart';

extension Entrance on Widget {
  /// The staggered rise-in used for content on every screen.
  Widget rise(int index) => animate(delay: (60 * index).ms)
      .fadeIn(duration: 380.ms, curve: Curves.easeOut)
      .slideY(
        begin: 0.08,
        end: 0,
        duration: 380.ms,
        curve: Curves.easeOutCubic,
      );
}

class CountUp extends StatelessWidget {
  const CountUp({super.key, required this.value, required this.style});

  final int value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.toDouble()),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(vnd(v), style: style),
      ),
    );
  }
}

class AnimatedMeter extends StatelessWidget {
  const AnimatedMeter({
    super.key,
    required this.fraction,
    required this.color,
    this.track,
  });

  final double fraction;
  final Color color;
  final Color? track;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: fraction.clamp(0.0, 1.0)),
        duration: const Duration(milliseconds: 800),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => LinearProgressIndicator(
          value: v,
          minHeight: 8,
          color: color,
          backgroundColor:
              track ?? Theme.of(context).colorScheme.surfaceContainerHighest,
        ),
      ),
    );
  }
}

class CategoryIcon extends StatelessWidget {
  const CategoryIcon(this.category, {super.key, this.size = 44});

  final String? category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (color, icon) = categoryStyle(category);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(icon, color: color, size: size * 0.5),
    );
  }
}

class TransactionTile extends StatelessWidget {
  const TransactionTile(this.t, {super.key, this.outside = false, this.onTap});

  final Transaction t;
  final bool outside;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sign = t.type == 'Income' ? '+' : (t.type == 'Expense' ? '−' : '');
    final subtitle = [
      t.subcategory ?? t.category ?? t.type,
      ...t.sources,
      if (t.status == 'Excluded') 'Not counted',
      if (t.status == 'NeedsClarification') 'Needs your answer',
    ].join(' · ');
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: CategoryIcon(t.category),
      title: Text(
        t.merchant.isEmpty ? '—' : t.merchant,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
      ),
      subtitle: Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            '$sign${vnd(t.amount)}',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 14,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: !t.counted
                  ? scheme.onSurfaceVariant
                  : (t.type == 'Income' ? good : scheme.onSurface),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (outside)
                const Padding(
                  padding: EdgeInsets.only(right: 3),
                  child: Icon(
                    Icons.warning_amber_rounded,
                    size: 13,
                    color: warning,
                  ),
                ),
              Text(
                shortDate(t.date),
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class Banner extends StatelessWidget {
  const Banner({
    super.key,
    required this.message,
    required this.color,
    this.icon,
    this.action,
  });

  final String message;
  final Color color;
  final IconData? icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(icon ?? Icons.info_outline_rounded, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: const TextStyle(fontSize: 13))),
          ?action,
        ],
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
