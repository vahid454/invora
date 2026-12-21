import 'package:material_ui/material_ui.dart';

import 'design.dart';

const shortcutColors = [
  Color(0xFF0F766E),
  Color(0xFF5367AC),
  Color(0xFF087C72),
  Color(0xFF6F50A8),
  Color(0xFF967019),
  Color(0xFF267AA6),
];

class ShopShortcut {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final Color? color;
  const ShopShortcut(this.label, this.icon, this.onTap, {this.color});
}

/// Content-sized tiles retain legible labels and touch targets at large text sizes.
class ShortcutGrid extends StatelessWidget {
  final List<ShopShortcut> actions;
  final bool surface;
  const ShortcutGrid({super.key, required this.actions, this.surface = true});
  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return const SizedBox.shrink();
    final grid = LayoutBuilder(
      builder: (ctx, box) {
        final scale = MediaQuery.textScalerOf(ctx).scale(16) / 16;
        var minimum = 64.0 * scale.clamp(1, 1.6);
        // Measure whole words using the active font and text scale; do not guess
        // that a narrow phone or accessibility font will fit four labels.
        for (final action in actions) {
          for (final word in action.label.split(' ')) {
            final text = TextPainter(
              text: TextSpan(
                text: word,
                style: TextStyle(
                  fontFamily: 'NotoSans',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: .25,
                ),
              ),
              textDirection: Directionality.of(ctx),
              textScaler: MediaQuery.textScalerOf(ctx),
            )..layout();
            if (text.width + 8 > minimum) minimum = text.width + 8;
            text.dispose();
          }
        }
        final desired = ((box.maxWidth + 8) / (minimum + 8)).floor().clamp(
          1,
          4,
        );
        // Four shortcuts use a balanced 2×2 grid when four legible columns do not fit.
        final columns = actions.length == 4 && desired == 3 ? 2 : desired;
        final width = (box.maxWidth - 8 * (columns - 1)) / columns;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < actions.length; i++)
              SizedBox(
                width: width,
                child: Tooltip(
                  message: actions[i].label,
                  excludeFromSemantics: true,
                  child: Material(
                    color: Pro.active(context).withValues(alpha: .045),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: actions[i].onTap,
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 8,
                        ),
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color:
                                    (actions[i].color ??
                                            shortcutColors[i %
                                                shortcutColors.length])
                                        .withValues(alpha: .14),
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: Icon(
                                actions[i].icon,
                                size: 22,
                                color: Pro.semantic(
                                  context,
                                  actions[i].color ??
                                      shortcutColors[i % shortcutColors.length],
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              actions[i].label,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Pro.text(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
    return surface
        ? Panel(padding: const EdgeInsets.all(8), child: grid)
        : grid;
  }
}

class ShopIdentity extends StatelessWidget {
  final String name, detail;
  const ShopIdentity({super.key, required this.name, required this.detail});
  @override
  Widget build(BuildContext context) => Panel(
    child: Row(
      children: [
        Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            color: Pro.blue.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Icon(
            Icons.storefront_rounded,
            color: Pro.active(context),
            size: 30,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Pro.active(context),
                ),
              ),
              const SizedBox(height: 4),
              Text(detail, style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
      ],
    ),
  );
}

class StatisticRow extends StatelessWidget {
  final String label, value, detail;
  final IconData icon;
  final Color tint;
  final VoidCallback? onTap;
  const StatisticRow({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.tint,
    this.detail = '',
    this.onTap,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Material(
      color: tint.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, color: tint, size: 28),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        color: Pro.text(context),
                        letterSpacing: -.5,
                      ),
                    ),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Pro.text(context),
                      ),
                    ),
                    if (detail.isNotEmpty)
                      Text(detail, style: TextStyle(fontSize: 12)),
                  ],
                ),
              ),
              if (onTap != null)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    color: tint,
                    size: 20,
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
