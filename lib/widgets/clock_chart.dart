// 24時間の円グラフ（仕様書 5-1, 5-2）
//  - 0時を真上、時計回り。1分 = 0.25度
//  - 予定のない時間帯は薄いグレー
//  - 外周に 0・3・6…21時 の数字
//  - タップ：空き時間なら新規作成、予定なら編集
//  - 長押し：移動モード。円の外で離すと削除
//  - 履歴チップを円グラフへドロップすると、その時刻から予定を作成

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../logic.dart';
import '../models.dart';
import '../palette.dart';

class ClockChart extends StatefulWidget {
  const ClockChart({
    super.key,
    required this.events,
    this.now,
    this.compact = false,
    this.onTapEmpty,
    this.onTapEvent,
    this.onMoveEvent,
    this.onDeleteEvent,
    this.onDropHistory,
    this.center,
  });

  final List<Event> events;

  /// 現在時刻の針を描くときに指定する（0時からの分、小数可）
  final double? now;

  /// カレンダー用の小さな表示（数字・予定名なし、操作なし）
  final bool compact;

  final void Function(int minute)? onTapEmpty;
  final void Function(Event e)? onTapEvent;
  final void Function(Event e, int newStart)? onMoveEvent;
  final void Function(Event e)? onDeleteEvent;
  final void Function(HistoryItem item, int minute)? onDropHistory;

  /// 円の中心に表示するウィジェット
  final Widget? center;

  @override
  State<ClockChart> createState() => _ClockChartState();
}

class _ClockChartState extends State<ClockChart> {
  final GlobalKey _boxKey = GlobalKey();

  Event? _moving;
  double _pressMinute = 0;
  double _delta = 0;
  bool _outside = false;
  double? _dropHoverMinute;

  _Geometry _geometry(Size size) => _Geometry(size, widget.compact);

  int _movedStart(Event e) => roundToStep(e.startMinute + _delta).clamp(0, kMinutesPerDay - e.duration);

  Offset? _toLocal(Offset global) {
    final box = _boxKey.currentContext?.findRenderObject() as RenderBox?;
    return box?.globalToLocal(global);
  }

  void _onTapUp(TapUpDetails d, _Geometry g) {
    final dist = (d.localPosition - g.center).distance;
    if (dist > g.radius || dist < g.innerRadius * 0.6) return;
    final m = offsetToMinute(d.localPosition, g.center);
    final hit = eventAt(widget.events, m);
    if (hit != null) {
      widget.onTapEvent?.call(hit);
    } else {
      // 5分単位に丸める。丸めた結果が予定の中なら切り下げ
      var start = offsetToStepMinute(d.localPosition, g.center);
      if (eventAt(widget.events, start.toDouble()) != null) start = (m ~/ kStep) * kStep;
      widget.onTapEmpty?.call(start);
    }
  }

  void _onLongPressStart(LongPressStartDetails d, _Geometry g) {
    final dist = (d.localPosition - g.center).distance;
    if (dist > g.radius) return;
    final m = offsetToMinute(d.localPosition, g.center);
    final hit = eventAt(widget.events, m);
    if (hit == null) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _moving = hit;
      _pressMinute = m;
      _delta = 0;
      _outside = false;
    });
  }

  void _onLongPressMove(LongPressMoveUpdateDetails d, _Geometry g) {
    if (_moving == null) return;
    final m = offsetToMinute(d.localPosition, g.center);
    final dist = (d.localPosition - g.center).distance;
    setState(() {
      // 少しずつ動かしても 0時をまたいで飛ばないよう、差分を積み上げる
      _delta += wrapDelta(m - _pressMinute);
      _pressMinute = m;
      _outside = dist > g.radius + 8;
    });
  }

  void _onLongPressEnd(LongPressEndDetails d) {
    final e = _moving;
    if (e == null) return;
    final outside = _outside;
    final newStart = _movedStart(e);
    setState(() {
      _moving = null;
      _delta = 0;
      _outside = false;
    });
    if (outside) {
      widget.onDeleteEvent?.call(e);
    } else if (newStart != e.startMinute) {
      widget.onMoveEvent?.call(e, newStart);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, c) {
        final side = math.min(c.maxWidth, c.maxHeight.isFinite ? c.maxHeight : c.maxWidth);
        final size = Size.square(side);
        final g = _geometry(size);

        final moving = _moving;
        final previewStart = moving == null ? null : _movedStart(moving);
        final painter = _ClockPainter(
          events: widget.events,
          geometry: g,
          compact: widget.compact,
          now: widget.now,
          movingId: moving?.id,
          movingStart: previewStart,
          movingOutside: _outside,
          dropHoverMinute: _dropHoverMinute,
          emptyColor: scheme.surfaceContainerHighest,
          tickColor: scheme.onSurfaceVariant,
          innerColor: scheme.surface,
          handColor: scheme.error,
        );

        Widget chart = SizedBox(
          key: _boxKey,
          width: side,
          height: side,
          child: Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: painter)),
              if (widget.center != null && !widget.compact)
                Positioned.fromRect(
                  rect: Rect.fromCircle(center: g.center, radius: g.innerRadius * 0.9),
                  child: Center(child: widget.center!),
                ),
              if (moving != null)
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: _MoveBadge(
                    text: _outside ? '🗑' : '${formatHM(previewStart!)} - ${formatHM(previewStart + moving.duration)}',
                    danger: _outside,
                  ),
                ),
            ],
          ),
        );

        if (widget.compact) return chart;

        chart = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => _onTapUp(d, g),
          onLongPressStart: (d) => _onLongPressStart(d, g),
          onLongPressMoveUpdate: (d) => _onLongPressMove(d, g),
          onLongPressEnd: _onLongPressEnd,
          child: chart,
        );

        if (widget.onDropHistory != null) {
          final inner = chart;
          chart = DragTarget<HistoryItem>(
            onMove: (d) {
              final p = _toLocal(d.offset);
              if (p == null) return;
              final inside = (p - g.center).distance <= g.radius;
              final m = inside ? offsetToStepMinute(p, g.center).toDouble() : null;
              if (m != _dropHoverMinute) setState(() => _dropHoverMinute = m);
            },
            onLeave: (_) => setState(() => _dropHoverMinute = null),
            onAcceptWithDetails: (d) {
              setState(() => _dropHoverMinute = null);
              final p = _toLocal(d.offset);
              if (p == null || (p - g.center).distance > g.radius) return;
              widget.onDropHistory!(d.data, offsetToStepMinute(p, g.center));
            },
            builder: (context, candidate, rejected) => inner,
          );
        }
        return Center(child: chart);
      },
    );
  }
}

class _MoveBadge extends StatelessWidget {
  const _MoveBadge({required this.text, required this.danger});
  final String text;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: danger ? scheme.errorContainer : scheme.inverseSurface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: danger ? scheme.onErrorContainer : scheme.onInverseSurface,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

class _Geometry {
  _Geometry(this.size, bool compact)
    : center = Offset(size.width / 2, size.height / 2),
      radius = size.shortestSide / 2 - (compact ? 1 : 26),
      innerRadius = compact ? 0 : (size.shortestSide / 2 - 26) * 0.34;

  final Size size;
  final Offset center;
  final double radius;
  final double innerRadius;
}

class _ClockPainter extends CustomPainter {
  _ClockPainter({
    required this.events,
    required this.geometry,
    required this.compact,
    required this.now,
    required this.movingId,
    required this.movingStart,
    required this.movingOutside,
    required this.dropHoverMinute,
    required this.emptyColor,
    required this.tickColor,
    required this.innerColor,
    required this.handColor,
  });

  final List<Event> events;
  final _Geometry geometry;
  final bool compact;
  final double? now;
  final String? movingId;
  final int? movingStart;
  final bool movingOutside;
  final double? dropHoverMinute;
  final Color emptyColor;
  final Color tickColor;
  final Color innerColor;
  final Color handColor;

  static const double _twoPi = 2 * math.pi;

  @override
  void paint(Canvas canvas, Size size) {
    final c = geometry.center;
    final r = geometry.radius;
    final rect = Rect.fromCircle(center: c, radius: r);

    // 予定のない時間帯（薄いグレー）
    canvas.drawCircle(c, r, Paint()..color = emptyColor);

    final sep = Paint()
      ..color = innerColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = compact ? 0.5 : 1.5;

    Event? moving;
    for (final e in events) {
      if (e.id == movingId) {
        moving = e;
        continue;
      }
      _drawSector(canvas, rect, e.startMinute, e.endMinute, e.color, sep);
    }

    if (moving != null && movingStart != null) {
      // 元の位置は薄く表示
      _drawSector(canvas, rect, moving.startMinute, moving.endMinute, moving.color.withValues(alpha: 0.25), null);
      final color = movingOutside ? moving.color.withValues(alpha: 0.35) : moving.color;
      _drawSector(canvas, rect, movingStart!, movingStart! + moving.duration, color, sep);
      if (!movingOutside) {
        final hl = Paint()
          ..color = tickColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5;
        _drawSector(canvas, rect, movingStart!, movingStart! + moving.duration, null, hl);
      }
    }

    // 履歴チップのドロップ先
    if (dropHoverMinute != null) {
      final p = Paint()
        ..color = tickColor
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;
      final a = minuteToAngle(dropHoverMinute!);
      canvas.drawLine(c, c + Offset(math.cos(a), math.sin(a)) * r, p);
    }

    if (!compact) {
      // 予定名
      for (final e in events) {
        final start = e.id == movingId ? movingStart ?? e.startMinute : e.startMinute;
        _drawLabel(canvas, e, start);
      }
      _drawTicks(canvas);
      // 中心の穴
      canvas.drawCircle(c, geometry.innerRadius, Paint()..color = innerColor);
    }

    if (now != null) _drawHand(canvas);
  }

  void _drawSector(Canvas canvas, Rect rect, int start, int end, Color? color, Paint? stroke) {
    final a0 = minuteToAngle(start);
    final sweep = (end - start) / kMinutesPerDay * _twoPi;
    if (color != null) canvas.drawArc(rect, a0, sweep, true, Paint()..color = color);
    if (stroke != null) canvas.drawArc(rect, a0, sweep, true, stroke);
  }

  void _drawLabel(Canvas canvas, Event e, int start) {
    final dur = e.duration;
    if (dur < 40) return; // 扇形が十分に大きいときだけ
    final c = geometry.center;
    final r = geometry.radius;
    final inner = geometry.innerRadius;
    final mid = minuteToAngle(start + dur / 2);
    final labelR = (r + inner) / 2 + 4;
    final arc = dur / kMinutesPerDay * _twoPi * labelR; // 中心付近の弧の長さ
    final maxWidth = math.min(arc * 0.9, (r - inner) * 1.1).clamp(24.0, 120.0);

    final tp = TextPainter(
      text: TextSpan(
        text: e.title,
        style: TextStyle(color: onColor(e.color), fontSize: r < 120 ? 9 : 11, fontWeight: FontWeight.w600),
      ),
      textDirection: TextDirection.ltr,
      maxLines: dur >= 120 ? 2 : 1,
      ellipsis: '…',
      textAlign: TextAlign.center,
    )..layout(maxWidth: maxWidth);

    final pos = c + Offset(math.cos(mid), math.sin(mid)) * labelR;
    tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
  }

  void _drawTicks(Canvas canvas) {
    final c = geometry.center;
    final r = geometry.radius;
    final tick = Paint()
      ..color = tickColor.withValues(alpha: 0.6)
      ..strokeWidth = 1;
    final major = Paint()
      ..color = tickColor
      ..strokeWidth = 2;
    for (var h = 0; h < 24; h++) {
      final a = minuteToAngle(h * 60);
      final dir = Offset(math.cos(a), math.sin(a));
      final isMajor = h % 3 == 0;
      canvas.drawLine(c + dir * (r + 2), c + dir * (r + (isMajor ? 8 : 5)), isMajor ? major : tick);
      if (isMajor) {
        final tp = TextPainter(
          text: TextSpan(
            text: '$h',
            style: TextStyle(color: tickColor, fontSize: 12, fontWeight: FontWeight.w600),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final p = c + dir * (r + 17);
        tp.paint(canvas, p - Offset(tp.width / 2, tp.height / 2));
      }
    }
  }

  void _drawHand(Canvas canvas) {
    final c = geometry.center;
    final r = geometry.radius;
    final a = minuteToAngle(now!);
    final dir = Offset(math.cos(a), math.sin(a));
    final p = Paint()
      ..color = handColor
      ..strokeWidth = compact ? 1.2 : 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(c + dir * geometry.innerRadius, c + dir * (r + (compact ? 0 : 4)), p);
    canvas.drawCircle(c + dir * (r + (compact ? 0 : 4)), compact ? 1.5 : 4, Paint()..color = handColor);
  }

  @override
  bool shouldRepaint(covariant _ClockPainter old) =>
      old.events != events ||
      old.now != now ||
      old.movingId != movingId ||
      old.movingStart != movingStart ||
      old.movingOutside != movingOutside ||
      old.dropHoverMinute != dropHoverMinute ||
      old.emptyColor != emptyColor ||
      old.geometry.size != geometry.size;
}
