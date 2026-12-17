import 'package:material_ui/material_ui.dart';

import 'design.dart';

class PageIntro extends StatelessWidget {
  final String title, subtitle;
  final Widget? trailing;
  const PageIntro({
    super.key,
    required this.title,
    required this.subtitle,
    this.trailing,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 16),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        if (trailing != null) trailing!,
      ],
    ),
  );
}

/// Equal-height rows without a fixed card aspect ratio; large text can grow.
class SummaryGrid extends StatelessWidget {
  final List<Widget> children;
  final double minWidth;
  const SummaryGrid({super.key, required this.children, this.minWidth = 220});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (c, box) {
      final scale = MediaQuery.textScalerOf(c).scale(14) / 14;
      final columns = (box.maxWidth / (minWidth * scale.clamp(1, 1.5)))
          .floor()
          .clamp(1, 4);
      return Column(
        children: [
          for (var i = 0; i < children.length; i += columns)
            Padding(
              padding: EdgeInsets.only(
                bottom: i + columns < children.length ? 12 : 0,
              ),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = 0; j < columns; j++) ...[
                      if (j > 0) const SizedBox(width: 12),
                      Expanded(
                        child: i + j < children.length
                            ? children[i + j]
                            : const SizedBox(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// Static skeletons avoid timers, fake numbers, and motion while scanning.
class LoadingSurface extends StatelessWidget {
  const LoadingSurface({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading records',
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LinearProgressIndicator(minHeight: 2),
          for (var i = 0; i < 3; i++)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 12,
                      width: 100,
                      decoration: BoxDecoration(
                        color: Pro.border(context),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      height: 12,
                      decoration: BoxDecoration(
                        color: Pro.border(context).withValues(alpha: .5),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class ScannerFrame extends StatelessWidget {
  final String label;
  const ScannerFrame({super.key, this.label = 'Align label here'});
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Center(
      child: FractionallySizedBox(
        widthFactor: .78,
        heightFactor: .55,
        child: Container(
          alignment: Alignment.bottomCenter,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFF6DDAC0), width: 2),
            borderRadius: BorderRadius.circular(20),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: .7),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The same fields and Form ancestor; only the visual columns change on desktop.
class PosSections extends StatelessWidget {
  final List<Widget> children;
  const PosSections({super.key, required this.children});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (c, box) {
      final split = children.indexWhere(
        (w) => w is Section && w.title == 'Payment & finance',
      );
      if (box.maxWidth < Ui.desktop ||
          split < 0 ||
          MediaQuery.textScalerOf(c).scale(16) > 24) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 6,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children.take(split).toList(),
            ),
          ),
          const SizedBox(width: 24),
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children.skip(split).toList(),
            ),
          ),
        ],
      );
    },
  );
}
