import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import 'door_sign.dart';

/// Draws a festive door sign.
///
/// The app preview and the home screen widget use this one painter, so both
/// show exactly the same picture. Native code never draws the sign.
class DoorSignPainter extends CustomPainter {
  const DoorSignPainter(this.sign);

  final DoorSign sign;

  /// Side of the board's square design in logical pixels. The painter scales
  /// it to the shorter side of the canvas and keeps it centered; the sky, snow
  /// and garland stretch to fill the rest, so any widget shape works.
  static const designSize = 300.0;

  static const _snow = Color(0xFFF4F8FF);
  static const _bulbColors = [
    Color(0xFFFF4D4D),
    Color(0xFFFFC93C),
    Color(0xFF4ADE80),
    Color(0xFF60A5FA),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / designSize;
    // The whole canvas in design coordinates, centered on the board.
    final sky = Rect.fromCenter(
      center: const Offset(designSize / 2, designSize / 2),
      width: size.width / scale,
      height: size.height / scale,
    );
    canvas
      ..save()
      ..scale(scale)
      ..translate(-sky.left, -sky.top);
    _paintNight(canvas, sky);
    _paintGarland(canvas, sky);
    _paintBoard(canvas);
    _paintText(canvas);
    canvas.restore();
  }

  void _paintNight(Canvas canvas, Rect sky) {
    canvas.drawRect(
      sky,
      Paint()
        ..shader = ui.Gradient.linear(sky.topCenter, sky.bottomCenter, const [
          Color(0xFF0B1F3A),
          Color(0xFF24466F),
        ]),
    );

    // A fixed seed keeps the snowflakes in place between redraws.
    final random = math.Random(2027);
    final flake = Paint();
    final flakes = (45 * sky.width * sky.height / (designSize * designSize))
        .round();
    for (var i = 0; i < flakes; i++) {
      flake.color = _snow.withValues(alpha: 0.35 + random.nextDouble() * 0.5);
      canvas.drawCircle(
        Offset(
          sky.left + random.nextDouble() * sky.width,
          sky.top + random.nextDouble() * (sky.height - 10),
        ),
        0.8 + random.nextDouble() * 1.8,
        flake,
      );
    }

    final x = sky.left, w = sky.width, bottom = sky.bottom;
    final drift = Path()
      ..moveTo(x, bottom - 16)
      ..quadraticBezierTo(x + w * 0.27, bottom - 30, x + w * 0.5, bottom - 18)
      ..quadraticBezierTo(x + w * 0.77, bottom - 6, sky.right, bottom - 24)
      ..lineTo(sky.right, bottom)
      ..lineTo(x, bottom)
      ..close();
    canvas.drawPath(drift, Paint()..color = _snow);
  }

  void _paintGarland(Canvas canvas, Rect sky) {
    final start = Offset(sky.left - 10, sky.top + 14);
    final control = Offset(sky.center.dx, sky.top + 62);
    final end = Offset(sky.right + 10, sky.top + 14);
    final bulbs = (12 * sky.width / designSize).round();
    canvas.drawPath(
      Path()
        ..moveTo(start.dx, start.dy)
        ..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy),
      Paint()
        ..color = const Color(0xFF1B2B1F)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    for (var i = 0; i < bulbs; i++) {
      final t = 0.06 + i * 0.88 / (bulbs - 1);
      final u = 1 - t;
      final at = start * (u * u) + control * (2 * u * t) + end * (t * t);
      final color = _bulbColors[i % _bulbColors.length];
      canvas
        ..drawCircle(
          at + const Offset(0, 7),
          10,
          Paint()
            ..color = color.withValues(alpha: 0.45)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
        )
        ..drawRect(
          Rect.fromCenter(center: at + const Offset(0, 1), width: 5, height: 5),
          Paint()..color = const Color(0xFF3A4A3E),
        )
        ..drawOval(
          Rect.fromCenter(
            center: at + const Offset(0, 8),
            width: 9,
            height: 12,
          ),
          Paint()..color = color,
        );
    }
  }

  void _paintBoard(Canvas canvas) {
    const nail = Offset(150, 66);
    final rope = Paint()
      ..color = const Color(0xFFE2CFA6)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(nail, const Offset(72, 112), rope)
      ..drawLine(nail, const Offset(228, 112), rope)
      ..drawCircle(nail, 4.5, Paint()..color = const Color(0xFFB8C0CC));

    final board = RRect.fromLTRBR(26, 106, 274, 262, const Radius.circular(24));
    canvas
      ..drawRRect(
        board.shift(const Offset(0, 6)),
        Paint()
          ..color = const Color(0x55000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      )
      ..drawRRect(board, Paint()..color = sign.board)
      ..drawRRect(
        board.deflate(7),
        Paint()
          ..color = _snow.withValues(alpha: 0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );

    // Snow lying on the top edge of the board.
    final cap = Paint()..color = _snow;
    const radii = [
      10.0,
      12.0,
      9.0,
      13.0,
      11.0,
      9.0,
      12.0,
      10.0,
      11.0,
      9.0,
      10.0,
    ];
    for (var i = 0; i < radii.length; i++) {
      canvas.drawCircle(Offset(44.0 + i * 21, 107), radii[i], cap);
    }
  }

  void _paintText(Canvas canvas) {
    final emoji = TextPainter(
      text: TextSpan(text: sign.emoji, style: const TextStyle(fontSize: 44)),
      textDirection: TextDirection.ltr,
    )..layout();
    emoji.paint(canvas, Offset(150 - emoji.width / 2, 124));

    final title = TextPainter(
      text: TextSpan(
        text: sign.title,
        style: const TextStyle(
          color: _snow,
          fontSize: 23,
          fontWeight: FontWeight.w800,
          height: 1.15,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: 212);
    title.paint(canvas, Offset(150 - title.width / 2, 222 - title.height / 2));

    emoji.dispose();
    title.dispose();
  }

  @override
  bool shouldRepaint(DoorSignPainter oldDelegate) => oldDelegate.sign != sign;
}

/// The picture shapes the widgets choose from, in design units.
///
/// iOS: small and large use [square], medium and extra large use [wide].
/// Android picks by the size the user resized the widget to.
enum DoorSignShape {
  square(Size(300, 300)),
  wide(Size(600, 300)),
  tall(Size(300, 600));

  const DoorSignShape(this.size);

  final Size size;
}

/// Renders [sign] in [shape] to PNG bytes for the home screen widget.
///
/// 3x of the design size keeps the picture sharp in the widget. The widgets
/// still downsample it to their own size: WidgetKit refuses images that are
/// much larger than the widget.
Future<Uint8List> renderDoorSignPng(
  DoorSign sign,
  DoorSignShape shape, {
  double pixelRatio = 3,
}) async {
  final size = shape.size * pixelRatio;
  final recorder = ui.PictureRecorder();
  DoorSignPainter(sign).paint(Canvas(recorder), size);
  final picture = recorder.endRecording();
  final image = await picture.toImage(size.width.round(), size.height.round());
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return bytes!.buffer.asUint8List();
  } finally {
    image.dispose();
    picture.dispose();
  }
}
