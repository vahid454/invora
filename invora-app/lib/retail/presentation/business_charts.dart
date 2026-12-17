import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../domain/records.dart';
import 'design.dart';

class ChartValue {
  final String label;
  final int value;
  const ChartValue(this.label, this.value);
}

enum BusinessChartKind { line, bars, donut }

/// Presentation-only integer values. Never posts or recomputes business totals.
class BusinessChart extends StatefulWidget {
  final String title, caption;
  final List<ChartValue> values;
  final BusinessChartKind kind;
  final bool money;
  final ValueChanged<int>? onOpen;
  const BusinessChart({
    super.key,
    required this.title,
    required this.values,
    this.caption = '',
    this.kind = BusinessChartKind.bars,
    this.money = true,
    this.onOpen,
  });
  @override
  State<BusinessChart> createState() => _BusinessChartState();
}

class _BusinessChartState extends State<BusinessChart> {
  int selected = 0, valuesPage = 0;
  String format(int v) => widget.money ? inr(Money.fromPaise(v)) : '$v';
  @override
  Widget build(BuildContext context) {
    final all = widget.values;
    valuesPage = valuesPage.clamp(0, math.max(0, (all.length - 1) ~/ 20));
    final offset = widget.kind == BusinessChartKind.line
        ? math.max(0, all.length - 120)
        : 0;
    final values = all.skip(offset).take(120).toList();
    final active = values.isEmpty ? 0 : selected.clamp(0, values.length - 1);
    final signed = values.any((v) => v.value < 0);
    final kind =
        widget.kind == BusinessChartKind.donut && (signed || values.length > 5)
        ? BusinessChartKind.bars
        : widget.kind;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
          if (widget.caption.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                widget.caption,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          if (values.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text('No data for these filters. Choose another period.'),
            )
          else ...[
            const SizedBox(height: 12),
            Semantics(
              label:
                  '${widget.title}. ${values[active].label}: ${format(values[active].value)}. Use previous and next value or expand all values.',
              child: LayoutBuilder(
                builder: (c, box) {
                  void pick(double x) {
                    final next = ((x / box.maxWidth) * values.length)
                        .floor()
                        .clamp(0, values.length - 1);
                    if (next != selected) setState(() => selected = next);
                  }

                  return MouseRegion(
                    onHover: (e) => pick(e.localPosition.dx),
                    child: GestureDetector(
                      onTapDown: (e) => pick(e.localPosition.dx),
                      child: SizedBox(
                        height: 160,
                        width: double.infinity,
                        child: CustomPaint(
                          painter: _BusinessPainter(
                            values,
                            kind,
                            active,
                            Pro.active(context),
                            Pro.border(context),
                            Pro.negative(context),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (kind == BusinessChartKind.donut)
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < values.length; i++)
                    Text(
                      '${i + 1}. ${values[i].label}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
            Row(
              children: [
                IconButton(
                  tooltip: 'Previous chart value',
                  onPressed: active > 0
                      ? () => setState(() => selected = active - 1)
                      : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    '${values[active].label}\n${format(values[active].value)}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Pro.text(context),
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Next chart value',
                  onPressed: active < values.length - 1
                      ? () => setState(() => selected = active + 1)
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            if (all.length > 120)
              Text(
                'Chart shows the ${widget.kind == BusinessChartKind.line ? 'latest' : 'first'} 120 of ${all.length} values. All values are listed below.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            if (signed && widget.kind == BusinessChartKind.donut)
              const Text(
                'Signed values shown as bars; negative amounts are not shares.',
              ),
            if (values.every((v) => v.value == 0))
              const Text('All values are zero for this selection.'),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('View exact values'),
              children: [
                if (all.length > 20)
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Previous values page',
                        onPressed: valuesPage > 0
                            ? () => setState(() => valuesPage--)
                            : null,
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Expanded(
                        child: Text(
                          'Exact values · page ${math.min(valuesPage, (all.length - 1) ~/ 20) + 1} of ${(all.length + 19) ~/ 20}',
                          textAlign: TextAlign.center,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Next values page',
                        onPressed: (valuesPage + 1) * 20 < all.length
                            ? () => setState(() => valuesPage++)
                            : null,
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                for (
                  var i = math.min(
                    valuesPage * 20,
                    ((all.length - 1) ~/ 20) * 20,
                  );
                  i <
                      math.min(
                        math.min(
                              valuesPage * 20,
                              ((all.length - 1) ~/ 20) * 20,
                            ) +
                            20,
                        all.length,
                      );
                  i++
                )
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(all[i].label),
                    subtitle: Text(
                      format(all[i].value),
                      style: const TextStyle(
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    trailing: widget.onOpen == null
                        ? null
                        : const Icon(Icons.north_east, size: 18),
                    onTap: widget.onOpen == null
                        ? null
                        : () => widget.onOpen!(i),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _BusinessPainter extends CustomPainter {
  final List<ChartValue> data;
  final BusinessChartKind kind;
  final int selected;
  final Color color, grid, negative;
  _BusinessPainter(
    this.data,
    this.kind,
    this.selected,
    this.color,
    this.grid,
    this.negative,
  );
  @override
  void paint(Canvas c, Size size) {
    if (data.isEmpty) return;
    final total = data.fold<double>(0, (sum, d) => sum + math.max(0, d.value));
    if (kind == BusinessChartKind.donut) {
      final center = Offset(size.width / 2, size.height / 2),
          radius = math.min(size.width, size.height) / 2 - 16;
      final rect = Rect.fromCircle(center: center, radius: radius);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 22;
      if (total == 0) {
        c.drawCircle(center, radius, paint..color = grid);
        return;
      }
      var angle = -math.pi / 2;
      for (var i = 0; i < data.length; i++) {
        final sweep = data[i].value / total * math.pi * 2;
        c.drawArc(
          rect,
          angle,
          sweep,
          false,
          paint
            ..color = color.withValues(
              alpha: i == selected ? 1 : .22 + .55 * (i % 4) / 4,
            ),
        );
        angle += sweep;
      }
      return;
    }
    var minValue = math
        .min(0, data.map((d) => d.value).reduce(math.min))
        .toDouble();
    var maxValue = math
        .max(0, data.map((d) => d.value).reduce(math.max))
        .toDouble();
    if (maxValue == minValue) maxValue = minValue + 1;
    final height = size.height - 16, width = size.width - 16;
    double y(num value) =>
        8 + height - (value - minValue) / (maxValue - minValue) * height;
    final zero = y(0);
    c.drawLine(
      Offset(8, zero),
      Offset(size.width - 8, zero),
      Paint()
        ..color = grid
        ..strokeWidth = 1,
    );
    for (var i = 1; i < 4; i++) {
      c.drawLine(
        Offset(8, 8 + height * i / 4),
        Offset(size.width - 8, 8 + height * i / 4),
        Paint()..color = grid.withValues(alpha: .45),
      );
    }
    final step = width / data.length;
    final path = Path();
    for (var i = 0; i < data.length; i++) {
      final x = 8 + step * (i + .5), py = y(data[i].value);
      if (kind == BusinessChartKind.bars) {
        final w = math.max(1.0, math.min(40.0, step * .6));
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(
              x - w / 2,
              math.min(py, zero),
              x + w / 2,
              math.max(py, zero) + .5,
            ),
            const Radius.circular(3),
          ),
          Paint()
            ..color = (data[i].value < 0 ? negative : color).withValues(
              alpha: i == selected ? 1 : .55,
            ),
        );
      } else {
        if (i == 0) {
          path.moveTo(x, py);
        } else {
          path.lineTo(x, py);
        }
      }
    }
    if (kind == BusinessChartKind.line) {
      c.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round,
      );
      final x = 8 + step * (selected + .5), py = y(data[selected].value);
      c.drawLine(
        Offset(x, 8),
        Offset(x, size.height - 8),
        Paint()..color = grid,
      );
      c.drawCircle(Offset(x, py), 5, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_BusinessPainter old) =>
      old.data != data ||
      old.selected != selected ||
      old.color != color ||
      old.grid != grid ||
      old.kind != kind;
}
