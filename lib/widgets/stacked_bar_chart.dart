// 積み上げ棒グラフ（推移・1年の振り返りで使用）

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class BarSegment {
  final Color color;
  final double value;
  const BarSegment(this.color, this.value);
}

class StackedBarChart extends StatelessWidget {
  const StackedBarChart({
    super.key,
    required this.columns,
    required this.labels,
    this.maxValue,
    this.selected,
    this.onSelect,
    this.gridStep,
    this.formatAxis,
  });

  final List<List<BarSegment>> columns;

  /// 各列の下の文字（空文字なら表示しない）
  final List<String> labels;
  final double? maxValue;
  final int? selected;
  final ValueChanged<int>? onSelect;
  final double? gridStep;
  final String Function(double v)? formatAxis;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final totals = columns.map((c) => c.fold<double>(0, (s, b) => s + b.value)).toList();
    final maxTotal = totals.fold<double>(0, math.max);
    var max = maxValue ?? maxTotal;
    if (max <= 0) max = 1;
    final step = gridStep ?? max / 4;

    return LayoutBuilder(
      builder: (context, c) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: onSelect == null
              ? null
              : (d) {
                  const axisW = 32.0;
                  final w = (c.maxWidth - axisW) / columns.length;
                  final i = ((d.localPosition.dx - axisW) / w).floor();
                  if (i >= 0 && i < columns.length) onSelect!(i);
                },
          child: CustomPaint(
            size: Size(c.maxWidth, c.maxHeight),
            painter: _BarPainter(
              columns: columns,
              labels: labels,
              max: max,
              step: step,
              selected: selected,
              gridColor: scheme.outlineVariant,
              textColor: scheme.onSurfaceVariant,
              highlight: scheme.primary,
              formatAxis: formatAxis ?? (v) => v.toStringAsFixed(0),
            ),
          ),
        );
      },
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter({
    required this.columns,
    required this.labels,
    required this.max,
    required this.step,
    required this.selected,
    required this.gridColor,
    required this.textColor,
    required this.highlight,
    required this.formatAxis,
  });

  final List<List<BarSegment>> columns;
  final List<String> labels;
  final double max;
  final double step;
  final int? selected;
  final Color gridColor;
  final Color textColor;
  final Color highlight;
  final String Function(double) formatAxis;

  @override
  void paint(Canvas canvas, Size size) {
    const axisW = 32.0;
    const labelH = 18.0;
    final chartH = size.height - labelH;
    final chartW = size.width - axisW;
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 0.5;

    // 目盛り
    for (var v = 0.0; v <= max + 0.001; v += step) {
      final y = chartH - v / max * chartH;
      canvas.drawLine(Offset(axisW, y), Offset(size.width, y), grid);
      final tp = TextPainter(
        text: TextSpan(
          text: formatAxis(v),
          style: TextStyle(fontSize: 9, color: textColor),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(axisW - tp.width - 4, y - tp.height / 2));
    }

    final n = columns.length;
    if (n == 0) return;
    final w = chartW / n;
    final barW = math.max(2.0, w * 0.7);
    for (var i = 0; i < n; i++) {
      final x = axisW + i * w + (w - barW) / 2;
      var y = chartH;
      if (selected == i) {
        canvas.drawRect(Rect.fromLTWH(axisW + i * w, 0, w, chartH), Paint()..color = highlight.withValues(alpha: 0.10));
      }
      for (final seg in columns[i]) {
        final h = seg.value / max * chartH;
        if (h <= 0) continue;
        canvas.drawRect(Rect.fromLTWH(x, y - h, barW, h), Paint()..color = seg.color);
        y -= h;
      }
      if (i < labels.length && labels[i].isNotEmpty) {
        final tp = TextPainter(
          text: TextSpan(
            text: labels[i],
            style: TextStyle(
              fontSize: 9,
              color: selected == i ? highlight : textColor,
              fontWeight: selected == i ? FontWeight.w700 : FontWeight.normal,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(axisW + i * w + w / 2 - tp.width / 2, chartH + 3));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BarPainter old) => true;
}
