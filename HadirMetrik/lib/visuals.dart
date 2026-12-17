import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import 'theme.dart';

class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 48});
  final double size;
  @override
  Widget build(BuildContext context) => Image.asset('assets/images/logo.png', width: size, height: size, filterQuality: FilterQuality.medium);
}

// ---------------------------------------------------------------- bars

class Bars extends StatelessWidget {
  const Bars(this.values, this.labels, {super.key, this.highlight, this.height = 140, this.color = const Color(0xFFA9C3BD), this.hiColor = C.warning, this.valueLabels, this.onTap, this.selected, this.colors});
  final List<double> values;
  final List<String> labels;
  final int? highlight, selected;
  final double height;
  final Color color, hiColor;
  final List<String>? valueLabels;
  final List<Color>? colors;
  final ValueChanged<int>? onTap;

  @override
  Widget build(BuildContext context) {
    if (values.isEmpty || labels.isEmpty) return const SizedBox.shrink();
    final rawMax = values.fold<double>(0.0, (m, v) => math.max(m, v.isFinite ? v : 0.0));
    final max = rawMax <= 0 ? 1.0 : rawMax;
    final count = math.min(values.length, labels.length);

    return SizedBox(
      height: height + 24 + (valueLabels == null ? 0 : 18),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
        builder: (context, t, _) {
          final animT = t.isFinite ? t : 1.0;
          return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < count; i++)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTap == null ? null : () => onTap!(i),
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    if (valueLabels != null && i < valueLabels!.length)
                      Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(valueLabels![i], style: T.small.copyWith(color: C.text, fontWeight: FontWeight.w600), maxLines: 1)),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      height: math.max(4.0, rawMax <= 0 ? 6.0 : (height * animT * ((i < values.length && values[i].isFinite && values[i] > 0) ? values[i] : 0.0) / max)),
                      decoration: BoxDecoration(
                        color: colors != null && i < colors!.length ? colors![i] : (i == highlight ? hiColor : color),
                        borderRadius: BorderRadius.circular(6),
                        border: selected == i ? Border.all(color: C.text, width: 1.5) : null,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(labels[i], style: T.small, maxLines: 1),
                  ]),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

/// Horizontal stacked bar (salary composition).
class StackBar extends StatelessWidget {
  const StackBar(this.parts, {super.key, this.height = 8});
  final List<(double, Color)> parts;
  final double height;
  @override
  Widget build(BuildContext context) {
    final valid = parts.where((p) => p.$1 > 0).toList();
    if (valid.isEmpty) {
      return Container(
        height: height,
        decoration: BoxDecoration(color: const Color(0xFFE5E7EB), borderRadius: BorderRadius.circular(height)),
      );
    }
    return Row(children: [
      for (var i = 0; i < valid.length; i++) ...[
        if (i > 0) const SizedBox(width: 3),
        Expanded(
          flex: math.max(1, (valid[i].$1 * 1000).round()),
          child: Container(height: height, decoration: BoxDecoration(color: valid[i].$2, borderRadius: BorderRadius.circular(height))),
        ),
      ],
    ]);
  }
}

// ---------------------------------------------------------------- lines

class Series {
  const Series(this.values, this.color, {this.dashed = false, this.start = 0, this.dot = true});
  final List<double> values;
  final Color color;
  final bool dashed, dot;
  final int start;
}

class LineChart extends StatelessWidget {
  const LineChart({super.key, required this.series, required this.count, required this.labels, this.min = 0, required this.max, this.height = 150, this.band, this.marker, this.yTicks = const [], this.markerLabel});
  final List<Series> series;
  final int count;
  final List<String> labels;
  final double min, max, height;
  final (List<double>, List<double>, int)? band;
  final int? marker;
  final String? markerLabel;
  final List<double> yTicks;

  @override
  Widget build(BuildContext context) => Column(children: [
        SizedBox(
          height: height,
          width: double.infinity,
          child: RepaintBoundary(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (_, t, _) => CustomPaint(painter: _LinePainter(this, t)),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: EdgeInsets.only(left: yTicks.isEmpty ? 0 : 24),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [for (final l in labels) Text(l, style: T.small)]),
        ),
      ]);
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.c, this.t);
  final LineChart c;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final left = c.yTicks.isEmpty ? 0.0 : 24.0;
    final w = size.width - left - 6, h = size.height - 8;
    final span = (c.max - c.min) <= 0 ? 1.0 : (c.max - c.min);
    Offset p(int i, double v) => Offset(left + 3 + (c.count > 1 ? w * i / (c.count - 1) : 0.0), 4 + h * (1 - (v - c.min) / span));

    final grid = Paint()
      ..color = C.border
      ..strokeWidth = 1;
    for (final y in c.yTicks) {
      final o = p(0, y);
      _dash(canvas, Path()..moveTo(left, o.dy)..lineTo(size.width, o.dy), grid, 3, 4);
      final tp = TextPainter(text: TextSpan(text: y.toStringAsFixed(0), style: T.small), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, Offset(0, o.dy - tp.height / 2));
    }

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, left + 6 + w * t, size.height));

    if (c.band != null) {
      final (lo, hi, s) = c.band!;
      final path = Path()..moveTo(p(s, hi[0]).dx, p(s, hi[0]).dy);
      for (var i = 1; i < hi.length; i++) {
        path.lineTo(p(s + i, hi[i]).dx, p(s + i, hi[i]).dy);
      }
      for (var i = lo.length - 1; i >= 0; i--) {
        path.lineTo(p(s + i, lo[i]).dx, p(s + i, lo[i]).dy);
      }
      canvas.drawPath(path..close(), Paint()..color = C.warning.withValues(alpha: .16));
    }

    if (c.marker != null) {
      final x = p(c.marker!, c.min).dx;
      _dash(canvas, Path()..moveTo(x, 0)..lineTo(x, size.height), Paint()..color = C.text3..strokeWidth = 1, 3, 3);
      if (c.markerLabel != null) {
        final tp = TextPainter(text: TextSpan(text: c.markerLabel, style: T.small.copyWith(color: C.text)), textDirection: TextDirection.ltr)..layout();
        tp.paint(canvas, Offset(x - tp.width - 4, 0));
      }
    }

    for (final s in c.series) {
      final path = Path();
      for (var i = 0; i < s.values.length; i++) {
        final o = p(s.start + i, s.values[i]);
        i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      final paint = Paint()
        ..color = s.color
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;
      s.dashed ? _dash(canvas, path, paint, 5, 4) : canvas.drawPath(path, paint);
      if (s.dot) {
        final last = p(s.start + s.values.length - 1, s.values.last);
        canvas.drawCircle(last, 5, Paint()..color = Colors.white);
        canvas.drawCircle(last, 5, Paint()..color = s.color..style = PaintingStyle.stroke..strokeWidth = 2);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.t != t || old.c != c;
}

void _dash(Canvas canvas, Path path, Paint paint, double on, double off) {
  final stroke = Paint()
    ..color = paint.color
    ..strokeWidth = paint.strokeWidth
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  for (final m in path.computeMetrics()) {
    for (double d = 0; d < m.length; d += on + off) {
      canvas.drawPath(m.extractPath(d, math.min(d + on, m.length)), stroke);
    }
  }
}

// ---------------------------------------------------------------- ring

class Ring extends StatelessWidget {
  const Ring(this.value, {super.key, this.size = 120, this.stroke = 12, this.color = C.primary, this.bg = C.bg, this.child});
  final double value, size, stroke;
  final Color color, bg;
  final Widget? child;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: value),
          duration: const Duration(milliseconds: 800),
          curve: Curves.easeOutCubic,
          builder: (_, v, child) => CustomPaint(painter: _RingPainter(v, stroke, color, bg), child: Center(child: child)),
          child: child,
        ),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.stroke, this.color, this.bg);
  final double v, stroke;
  final Color color, bg;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, math.pi * 2, false, p..color = bg);
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * v, false, p..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.color != color;
}

// ---------------------------------------------------------------- map

class MapPin {
  const MapPin(this.at, this.color, {this.size = 12});
  final Alignment at;
  final Color color;
  final double size;
}

class GeoPin {
  const GeoPin(this.lat, this.lng, this.color, {this.label, this.size = 14});
  final double lat;
  final double lng;
  final Color color;
  final String? label;
  final double size;
}

/// Real interactive OpenStreetMap GPS map with geofence circle (in meters)
/// and real GPS markers.
class MapBox extends StatelessWidget {
  const MapBox({
    super.key,
    this.height = 160,
    this.radius = 16,
    this.fence = true,
    this.fenceSize = .34,
    this.pins = const [],
    this.dashedFence = false,
    this.center = Alignment.center,
    this.latitude,
    this.longitude,
    this.fenceRadiusM = 100,
    this.geoPins = const [],
    this.zoom = 16.0,
    this.interactive = true,
  });

  final double height, radius, fenceSize;
  final bool fence, dashedFence;
  final List<MapPin> pins;
  final Alignment center;
  final double? latitude;
  final double? longitude;
  final double fenceRadiusM;
  final List<GeoPin> geoPins;
  final double zoom;
  final bool interactive;

  static const _defaultLat = -7.7956;
  static const _defaultLng = 110.3695;

  @override
  Widget build(BuildContext context) {
    final centerLat = latitude ?? (geoPins.isNotEmpty ? geoPins.first.lat : _defaultLat);
    final centerLng = longitude ?? (geoPins.isNotEmpty ? geoPins.first.lng : _defaultLng);
    final centerPt = LatLng(centerLat, centerLng);

    final markers = <Marker>[
      if (fence)
        Marker(
          point: centerPt,
          width: 24,
          height: 24,
          child: Container(
            decoration: BoxDecoration(
              color: C.text,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
            ),
          ),
        ),
      for (final p in geoPins)
        Marker(
          point: LatLng(p.lat, p.lng),
          width: p.label != null ? 44 : p.size + 10,
          height: p.label != null ? 36 : p.size + 10,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: p.size,
                height: p.size,
                decoration: BoxDecoration(
                  color: p.color,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2.5),
                  boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
                ),
              ),
              if (p.label != null && p.label!.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 2),
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(4),
                    boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 2)],
                  ),
                  child: Text(
                    p.label!,
                    style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: C.text),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
        ),
    ];

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: ColoredBox(
          color: const Color(0xFFE6EAE3),
          child: FlutterMap(
            key: ValueKey('$centerLat,$centerLng,$fenceRadiusM,${geoPins.length}'),
            options: MapOptions(
              initialCenter: centerPt,
              initialZoom: zoom,
              interactionOptions: InteractionOptions(
                flags: interactive ? InteractiveFlag.all : InteractiveFlag.none,
              ),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.hadirmetrik.app',
              ),
              if (fence && fenceRadiusM > 0)
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: centerPt,
                      radius: fenceRadiusM,
                      useRadiusInMeter: true,
                      color: C.accent.withValues(alpha: 0.16),
                      borderColor: C.accent,
                      borderStrokeWidth: 2,
                    ),
                  ],
                ),
              MarkerLayer(markers: markers),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- face

/// Futuristic Biometric Face Preview (Apple Face ID style).
class FaceArt extends StatelessWidget {
  const FaceArt({
    super.key,
    this.blur = false,
    this.angle = 0,
    this.scanProgress = 0.5,
    this.isOverlay = false,
  });
  final bool blur;
  final int angle; // 0: Depan, 1: Kiri, 2: Kanan, 3: Atas, 4: Bawah
  final double scanProgress;
  final bool isOverlay;

  @override
  Widget build(BuildContext context) {
    final art = CustomPaint(
      painter: _FacePainter(angle: angle, scanProgress: scanProgress, isOverlay: isOverlay),
      size: Size.infinite,
    );
    return blur ? ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6), child: art) : art;
  }
}

class _FacePainter extends CustomPainter {
  _FacePainter({this.angle = 0, this.scanProgress = 0.5, this.isOverlay = false});
  final int angle;
  final double scanProgress;
  final bool isOverlay;

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;

    if (!isOverlay) {
      // 1. Deep space biometric gradient background
      final bgRect = Offset.zero & s;
      final bgPaint = Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFF1E321C), Color(0xFF0F1A0E), Color(0xFF070D06)],
          radius: 0.9,
        ).createShader(bgRect);
      canvas.drawRect(bgRect, bgPaint);
    }

    // Dynamic head tilt offsets based on current angle (iPhone Face ID simulation)
    // 0: Depan, 1: Kiri, 2: Kanan, 3: Atas, 4: Bawah
    final double offsetX = angle == 1 ? -w * 0.16 : (angle == 2 ? w * 0.16 : 0.0);
    final double offsetY = angle == 3 ? -h * 0.12 : (angle == 4 ? h * 0.12 : 0.0);
    final double rotZ = angle == 1 ? -0.06 : (angle == 2 ? 0.06 : 0.0);

    canvas.save();
    canvas.translate(w / 2 + offsetX, h * 0.48 + offsetY);
    canvas.rotate(rotZ);

    // 2. Head contour silhouette (glowing Apple-style mesh)
    final headRect = Rect.fromCenter(center: Offset.zero, width: w * 0.58, height: h * 0.54);
    final headPath = Path()..addOval(headRect);

    if (!isOverlay) {
      // Subtle head fill
      final headFill = Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF354E30).withValues(alpha: 0.4),
            const Color(0xFF1C2D1A).withValues(alpha: 0.8),
          ],
        ).createShader(headRect);
      canvas.drawPath(headPath, headFill);
    }

    // Biometric contour outline
    final headStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = isOverlay ? 2.5 : 2.0
      ..color = const Color(0xFF30D158).withValues(alpha: isOverlay ? 0.85 : 0.6);
    canvas.drawPath(headPath, headStroke);

    // 3. Biometric landmark matrix (Face ID tracking nodes)
    final eyeOffsetX = angle == 1 ? -6.0 : (angle == 2 ? 6.0 : 0.0);
    final points = <Offset>[
      // Eyebrows
      Offset(-w * 0.16 + eyeOffsetX, -h * 0.11),
      Offset(-w * 0.07 + eyeOffsetX, -h * 0.13),
      Offset(w * 0.07 + eyeOffsetX, -h * 0.13),
      Offset(w * 0.16 + eyeOffsetX, -h * 0.11),
      // Eyes
      Offset(-w * 0.12 + eyeOffsetX, -h * 0.07),
      Offset(w * 0.12 + eyeOffsetX, -h * 0.07),
      // Nose bridge and tip
      Offset(eyeOffsetX * 1.5, -h * 0.04),
      Offset(eyeOffsetX * 1.8, h * 0.02),
      // Cheekbones
      Offset(-w * 0.20 + eyeOffsetX * 0.5, h * 0.02),
      Offset(w * 0.20 + eyeOffsetX * 0.5, h * 0.02),
      // Mouth
      Offset(-w * 0.08 + eyeOffsetX * 1.2, h * 0.11),
      Offset(eyeOffsetX * 1.5, h * 0.10),
      Offset(w * 0.08 + eyeOffsetX * 1.2, h * 0.11),
      Offset(eyeOffsetX * 1.5, h * 0.14),
      // Chin
      Offset(eyeOffsetX * 1.8, h * 0.22),
    ];

    final meshPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = isOverlay ? 1.5 : 1.0
      ..color = const Color(0xFF2DD4BF).withValues(alpha: isOverlay ? 0.65 : 0.35);

    void line(int a, int b) {
      if (a < points.length && b < points.length) {
        canvas.drawLine(points[a], points[b], meshPaint);
      }
    }

    line(0, 1); line(1, 2); line(2, 3);
    line(0, 4); line(1, 6); line(2, 6); line(3, 5);
    line(4, 6); line(5, 6);
    line(6, 7);
    line(4, 8); line(5, 9);
    line(8, 10); line(9, 12);
    line(7, 10); line(7, 11); line(7, 12);
    line(10, 11); line(11, 12); line(10, 13); line(12, 13);
    line(10, 14); line(12, 14); line(13, 14);

    final dotPaint = Paint()..color = const Color(0xFF34C759);
    final dotGlow = Paint()..color = const Color(0xFF2DD4BF).withValues(alpha: isOverlay ? 0.8 : 0.5);
    for (final pt in points) {
      canvas.drawCircle(pt, 3.5, dotGlow);
      canvas.drawCircle(pt, 1.8, dotPaint);
    }

    canvas.restore();

    // 4. Sweeping biometric scanning laser beam
    final beamY = h * (0.15 + 0.70 * scanProgress);
    final beamRect = Rect.fromLTWH(w * 0.15, beamY - 14, w * 0.7, 28);
    final beamPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFF30D158).withValues(alpha: 0.0),
          const Color(0xFF34C759).withValues(alpha: isOverlay ? 0.75 : 0.55),
          const Color(0xFF30D158).withValues(alpha: 0.0),
        ],
      ).createShader(beamRect);
    canvas.drawRect(beamRect, beamPaint);

    final linePaint = Paint()
      ..color = const Color(0xFF2DD4BF)
      ..strokeWidth = isOverlay ? 2.5 : 2.0;
    canvas.drawLine(Offset(w * 0.16, beamY), Offset(w * 0.84, beamY), linePaint);
  }

  @override
  bool shouldRepaint(_FacePainter o) =>
      o.angle != angle || o.scanProgress != scanProgress || o.isOverlay != isOverlay;
}

enum OvalState { searching, valid, failed }

/// Camera-style oval: face art inside, dashed/solid border, optional
/// segmented progress ring (face enrollment).
class FaceOval extends StatelessWidget {
  const FaceOval({
    super.key,
    this.width = 250,
    this.state = OvalState.searching,
    this.segments = 0,
    this.done = 0,
    this.active,
    this.blur = false,
    this.angle = 0,
    this.scanProgress = 0.5,
    this.cameraWidget,
    this.child,
  });
  final double width;
  final OvalState state;
  final int segments, done;
  final int? active;
  final bool blur;
  final int angle;
  final double scanProgress;
  final Widget? cameraWidget;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final h = width * 1.3;
    final hasCamera = cameraWidget != null;
    return SizedBox(
      width: width + 28,
      height: h + 28,
      child: Stack(alignment: Alignment.center, children: [
        ClipOval(
          child: SizedBox(
            width: width,
            height: h,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (hasCamera)
                  cameraWidget!
                else
                  FaceArt(blur: blur, angle: angle, scanProgress: scanProgress),
                if (hasCamera)
                  FaceArt(blur: blur, angle: angle, scanProgress: scanProgress, isOverlay: true),
              ],
            ),
          ),
        ),
        Positioned.fill(child: CustomPaint(painter: _OvalPainter(state, segments, done, active))),
        ?child,
      ]),
    );
  }
}

class _OvalPainter extends CustomPainter {
  _OvalPainter(this.state, this.segments, this.done, this.active);
  final OvalState state;
  final int segments, done;
  final int? active;

  @override
  void paint(Canvas canvas, Size s) {
    final cx = s.width / 2;
    final cy = s.height / 2;
    final rx = (s.width - 28) / 2;
    final ry = (s.height - 28) / 2;

    if (segments > 0) {
      // Apple Face ID Radial Ticks: 40 ticks radiating outward around the circle/oval
      const totalTicks = 40;
      final ticksPerSegment = (totalTicks / segments).round(); // 8 ticks per angle (5 angles total)
      final completedTicks = (done * ticksPerSegment).clamp(0, totalTicks);

      for (var i = 0; i < totalTicks; i++) {
        final double theta = (i * 2 * math.pi / totalTicks) - (math.pi / 2);
        final cosT = math.cos(theta);
        final sinT = math.sin(theta);

        // Radial tick line extending outward from oval perimeter
        final innerPt = Offset(cx + (rx + 4) * cosT, cy + (ry + 4) * sinT);
        final outerPt = Offset(cx + (rx + 15) * cosT, cy + (ry + 15) * sinT);

        final isDone = i < completedTicks;
        final isActive = active != null && (i >= completedTicks && i < completedTicks + ticksPerSegment);

        final paint = Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = isDone ? 4.0 : (isActive ? 3.5 : 2.5)
          ..color = isDone
              ? const Color(0xFF34C759) // Apple Face ID Neon Green
              : (isActive ? Colors.white : Colors.white.withValues(alpha: 0.22));

        canvas.drawLine(innerPt, outerPt, paint);
      }

      // If all angles completed, draw glowing outer completion ring
      if (done >= segments) {
        final ringPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5
          ..color = const Color(0xFF30D158);
        canvas.drawOval(Rect.fromCenter(center: Offset(cx, cy), width: (rx + 17) * 2, height: (ry + 17) * 2), ringPaint);
      }
      return;
    }

    final inner = Rect.fromLTWH(14, 14, s.width - 28, s.height - 28);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = switch (state) {
        OvalState.searching => Colors.white,
        OvalState.valid => const Color(0xFF2DD4BF),
        OvalState.failed => C.danger,
      };
    final path = Path()..addOval(inner.inflate(2));
    state == OvalState.searching ? _dash(canvas, path, paint, 9, 7) : canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_OvalPainter o) => o.state != state || o.done != done || o.active != active;
}

// ---------------------------------------------------------------- calendar

class MonthGrid extends StatelessWidget {
  const MonthGrid({super.key, required this.year, required this.month, this.today, this.dots = const {}, this.onTap, this.selected});
  final int year, month;
  final int? today, selected;
  final Map<int, Color> dots;
  final ValueChanged<int>? onTap;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(year, month, 1);
    final days = DateTime(year, month + 1, 0).day;
    final lead = first.weekday - 1;
    final cells = lead + days;
    return Column(children: [
      Row(children: [for (final d in const ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min']) Expanded(child: Center(child: Text(d, style: T.small)))]),
      const SizedBox(height: 8),
      for (var r = 0; r < (cells / 7).ceil(); r++)
        Row(children: [
          for (var c = 0; c < 7; c++)
            Expanded(
              child: Builder(builder: (context) {
                final day = r * 7 + c - lead + 1;
                if (day < 1 || day > days) return const SizedBox(height: 46);
                final isToday = day == today;
                final sel = day == selected;
                final weekend = c >= 5;
                final filled = sel || (isToday && selected == null);
                final fg = filled ? Colors.white : (weekend ? C.danger : C.text);
                return SizedBox(
                  height: 46,
                  child: Center(
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: onTap == null ? null : () => onTap!(day),
                        borderRadius: BorderRadius.circular(12),
                        hoverColor: C.accent.withValues(alpha: .12),
                        splashColor: C.accent.withValues(alpha: .2),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: sel ? C.accent : (filled ? C.primary : null),
                            borderRadius: BorderRadius.circular(12),
                            border: isToday && !filled ? Border.all(color: C.primary, width: 1.5) : null,
                          ),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Text('$day', style: T.bodyM.copyWith(fontWeight: FontWeight.w600, color: fg)),
                            const SizedBox(height: 3),
                            Container(width: 5, height: 5, decoration: BoxDecoration(shape: BoxShape.circle, color: filled ? Colors.white : dots[day] ?? Colors.transparent)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
        ]),
    ]);
  }
}

class Legend extends StatelessWidget {
  const Legend(this.items, {super.key});
  final List<(String, Color)> items;
  @override
  Widget build(BuildContext context) => Wrap(spacing: 14, runSpacing: 6, children: [
        for (final (l, c) in items)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Text(l, style: T.small),
          ]),
      ]);
}
