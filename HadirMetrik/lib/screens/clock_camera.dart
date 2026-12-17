import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../api.dart';
import '../device.dart';
import '../face/face_pose_guide.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

class ClockCameraScreen extends StatefulWidget {
  const ClockCameraScreen({super.key, this.isClockOut = false});
  final bool isClockOut;

  @override
  State<ClockCameraScreen> createState() => _ClockCameraScreenState();
}

class _ClockCameraScreenState extends State<ClockCameraScreen> with SingleTickerProviderStateMixin {
  CameraController? _cameraController;
  CameraDescription? _cameraDescription;
  bool _cameraInitialized = false;

  late final FaceDetector _faceDetector = FaceDetector(
    options: FaceDetectorOptions(
      enableClassification: true,
      performanceMode: FaceDetectorMode.fast,
      minFaceSize: 0.15,
    ),
  );

  bool _isStreaming = false;
  bool _isProcessingFrame = false;
  bool _isVerifying = false;
  String _feedback = 'Posisikan wajah lurus di dalam oval';
  bool _isFaceReady = false;
  double _stabilityProgress = 0.0;
  DateTime? _stableSince;
  late final AnimationController _scanner;

  @override
  void initState() {
    super.initState();
    _scanner = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat(reverse: true);
    _initCamera();
  }

  @override
  void dispose() {
    _scanner.dispose();
    _stopStreamDetection();
    _cameraController?.dispose();
    _faceDetector.close();
    super.dispose();
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) return;
      final front = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      _cameraDescription = front;
      final controller = CameraController(
        front,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.nv21,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _cameraController = controller;
        _cameraInitialized = true;
      });
      _startStreamDetection();
    } catch (e) {
      debugPrint('Clock camera init error: $e');
    }
  }

  void _startStreamDetection() {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized || _isStreaming) return;
    _isStreaming = true;
    controller.startImageStream((image) {
      if (_isProcessingFrame || _isVerifying) return;
      _processFrame(image);
    }).catchError((e) {
      debugPrint('Clock stream error: $e');
      _isStreaming = false;
    });
  }

  Future<void> _stopStreamDetection() async {
    if (!_isStreaming) return;
    _isStreaming = false;
    try {
      await _cameraController?.stopImageStream();
    } catch (_) {}
  }

  Future<void> _processFrame(CameraImage image) async {
    if (_isProcessingFrame || _cameraDescription == null) return;
    _isProcessingFrame = true;

    try {
      final inputImage = FacePoseEvaluator.convertCameraImage(
        image: image,
        camera: _cameraDescription!,
      );
      if (inputImage == null) return;

      final faces = await _faceDetector.processImage(inputImage);
      final face = faces.isNotEmpty ? faces.first : null;

      final result = FacePoseEvaluator.evaluate(
        face: face,
        expectedAngle: CaptureAngle.front,
        imageSize: Size(image.width.toDouble(), image.height.toDouble()),
      );

      if (!mounted) return;

      // Liveness check: verify eye open probability
      final eyesOpen = face != null &&
          (face.leftEyeOpenProbability == null || face.leftEyeOpenProbability! > 0.45) &&
          (face.rightEyeOpenProbability == null || face.rightEyeOpenProbability! > 0.45);

      if (result.isReadyToCapture && eyesOpen) {
        final now = DateTime.now();
        _stableSince ??= now;
        final elapsed = now.difference(_stableSince!).inMilliseconds;
        final prog = (elapsed / 700.0).clamp(0.0, 1.0);

        setState(() {
          _feedback = 'Tahan posisi, memverifikasi...';
          _isFaceReady = true;
          _stabilityProgress = prog;
        });

        if (prog >= 1.0 && !_isVerifying) {
          _captureAndVerify();
        }
      } else {
        _stableSince = null;
        setState(() {
          _feedback = !eyesOpen && result.isReadyToCapture ? 'Buka mata lebar-lebar' : result.feedback;
          _isFaceReady = false;
          _stabilityProgress = 0.0;
        });
      }
    } catch (e) {
      debugPrint('Face frame error: $e');
    } finally {
      _isProcessingFrame = false;
    }
  }

  Future<Position?> _getRealLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return null;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        return null;
      }
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 6),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _captureAndVerify() async {
    if (_isVerifying) return;
    setState(() => _isVerifying = true);
    await _stopStreamDetection();

    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) {
      setState(() => _isVerifying = false);
      _startStreamDetection();
      return;
    }

    try {
      final file = await controller.takePicture();
      final bytes = await file.readAsBytes();
      final pos = await _getRealLocation();
      String? deviceId;
      try {
        deviceId = await DeviceIdentity.get();
      } catch (_) {}

      if (!mounted) return;

      // Call state recordClock with real GPS + deviceId (falls back to offline outbox on network failure)
      await app.recordClock(
        photoBytes: bytes,
        photoFilename: 'presensi_${DateTime.now().millisecondsSinceEpoch}.jpg',
        latitude: pos?.latitude,
        longitude: pos?.longitude,
        accuracyM: pos?.accuracy,
        deviceId: deviceId,
      );

      if (!mounted) return;

      final isOfflineSaved = app.clockNotice != null && app.clockNotice!.contains('Tersimpan di perangkat');
      final gpsLabel = pos != null
          ? 'GPS valid (${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)} · ±${pos.accuracy.round()}m)'
          : 'Biometrik valid · Wajah terverifikasi cocok';

      // Show success modal
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Row(children: [
            Icon(isOfflineSaved ? LucideIcons.wifiOff : LucideIcons.circleCheck, color: isOfflineSaved ? C.warning : C.accent, size: 28),
            gap12,
            Expanded(
              child: Text(
                isOfflineSaved
                    ? 'Tersimpan Offline'
                    : (widget.isClockOut ? 'Clock-Out Berhasil' : 'Clock-In Berhasil'),
                style: T.h2,
              ),
            ),
          ]),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              isOfflineSaved
                  ? 'Koneksi tidak tersedia. Presensi disimpan di perangkat dan akan disinkronkan otomatis saat online.'
                  : (widget.isClockOut
                      ? 'Presensi pulang tercatat. Selamat beristirahat!'
                      : 'Wajah terverifikasi cocok dengan data biometrik. Selamat bekerja!'),
              style: T.body,
            ),
            gap12,
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: C.sageSoft, borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Icon(isOfflineSaved ? LucideIcons.cloudOff : LucideIcons.shieldCheck, size: 20, color: isOfflineSaved ? C.warning : C.accent),
                gap8,
                Expanded(child: Text(isOfflineSaved ? 'Menunggu sinkronisasi ke server' : gpsLabel, style: T.caption.copyWith(fontWeight: FontWeight.w600))),
              ]),
            ),
          ]),
          actions: [
            Btn('Selesai', expand: false, onTap: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).pop(true);
            }),
          ],
        ),
      );
    } on ApiError catch (e) {
      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Row(children: [
            const Icon(LucideIcons.circleX, color: C.danger, size: 28),
            gap12,
            const Text('Verifikasi Ditolak', style: T.h2),
          ]),
          content: Text(
            e.message.isNotEmpty
                ? e.message
                : 'Wajah tidak cocok dengan template biometrik terdaftar. Pastikan wajah Anda menghadap lurus ke kamera.',
            style: T.body,
          ),
          actions: [
            Btn('Coba Lagi', expand: false, kind: BtnKind.soft, onTap: () => Navigator.of(ctx).pop()),
          ],
        ),
      );
      if (mounted) {
        setState(() {
          _isVerifying = false;
          _isFaceReady = false;
          _stabilityProgress = 0.0;
        });
        _startStreamDetection();
      }
    } catch (e) {
      if (!mounted) return;
      toast(context, 'Terjadi kendala: $e', icon: LucideIcons.triangleAlert, aboveNav: true);
      setState(() {
        _isVerifying = false;
        _isFaceReady = false;
        _stabilityProgress = 0.0;
      });
      _startStreamDetection();
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.isClockOut ? 'Absen Keluar (Clock-Out)' : 'Absen Masuk (Clock-In)';

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(children: [
          // Camera Preview
          if (_cameraInitialized && _cameraController != null)
            Center(
              child: AspectRatio(
                aspectRatio: 1 / _cameraController!.value.aspectRatio,
                child: CameraPreview(_cameraController!),
              ),
            )
          else
            const Center(child: CircularProgressIndicator(color: Colors.white)),

          // Oval Cutout & Guide
          Positioned.fill(
            child: CustomPaint(
              painter: _ClockFaceOverlayPainter(
                isReady: _isFaceReady,
                scannerProgress: _scanner.value,
                stabilityProgress: _stabilityProgress,
              ),
            ),
          ),

          // Top Bar
          Positioned(
            top: 12,
            left: 16,
            right: 16,
            child: Row(children: [
              CircleBtn(
                LucideIcons.x,
                bg: Colors.black45,
                fg: Colors.white,
                onTap: () => Navigator.of(context).pop(),
              ),
              gap12,
              Expanded(
                child: Text(
                  title,
                  style: T.title.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  const Icon(LucideIcons.mapPin, size: 14, color: Colors.white),
                  gap4,
                  Text('Kantor', style: T.caption.copyWith(color: Colors.white)),
                ]),
              ),
            ]),
          ),

          // Bottom Controls & Feedback
          Positioned(
            bottom: 24,
            left: 20,
            right: 20,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              // Feedback pill
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                decoration: BoxDecoration(
                  color: _isFaceReady ? C.primary : Colors.black87,
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: _isFaceReady ? C.accent : Colors.white24, width: 1.5),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(
                    _isFaceReady ? LucideIcons.scanFace : LucideIcons.info,
                    size: 18,
                    color: _isFaceReady ? C.ring : Colors.white70,
                  ),
                  gap8,
                  Flexible(
                    child: Text(
                      _isVerifying ? 'Memverifikasi data wajah...' : _feedback,
                      style: T.body.copyWith(
                        color: Colors.white,
                        fontWeight: _isFaceReady ? FontWeight.w700 : FontWeight.w500,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ]),
              ),
              gap20,

              // Manual Capture Button
              if (_isVerifying)
                const SizedBox(
                  height: 56,
                  child: Center(child: CircularProgressIndicator(color: Colors.white)),
                )
              else
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Btn(
                    'Ambil Foto Presensi',
                    icon: LucideIcons.camera,
                    kind: _isFaceReady ? BtnKind.primary : BtnKind.soft,
                    height: 52,
                    expand: false,
                    onTap: _captureAndVerify,
                  ),
                ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _ClockFaceOverlayPainter extends CustomPainter {
  _ClockFaceOverlayPainter({
    required this.isReady,
    required this.scannerProgress,
    required this.stabilityProgress,
  });

  final bool isReady;
  final double scannerProgress;
  final double stabilityProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = Colors.black.withValues(alpha: .55);

    final ovalWidth = size.width * 0.72;
    final ovalHeight = size.height * 0.46;
    final center = Offset(size.width / 2, size.height * 0.40);
    final ovalRect = Rect.fromCenter(center: center, width: ovalWidth, height: ovalHeight);

    // Dim cutout
    final bgPath = Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final ovalPath = Path()..addOval(ovalRect);
    final cutout = Path.combine(PathOperation.difference, bgPath, ovalPath);
    canvas.drawPath(cutout, bgPaint);

    // Oval outline
    final borderPaint = Paint()
      ..color = isReady ? const Color(0xFF6B8E23) : Colors.white60
      ..style = PaintingStyle.stroke
      ..strokeWidth = isReady ? 3.5 : 2.0;
    canvas.drawOval(ovalRect, borderPaint);

    // Stability progress ring around oval
    if (stabilityProgress > 0) {
      final progPaint = Paint()
        ..color = const Color(0xFF4CAF50)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.0
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(ovalRect.inflate(3), -1.5708, 6.283185 * stabilityProgress, false, progPaint);
    }

    // Scanning horizontal beam
    if (isReady) {
      final beamY = ovalRect.top + (ovalRect.height * scannerProgress);
      final beamPaint = Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.transparent,
            const Color(0xFF76A035).withValues(alpha: .8),
            Colors.transparent,
          ],
        ).createShader(Rect.fromLTWH(ovalRect.left, beamY, ovalRect.width, 2.5));
      canvas.drawLine(Offset(ovalRect.left + 15, beamY), Offset(ovalRect.right - 15, beamY), beamPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _ClockFaceOverlayPainter oldDelegate) =>
      oldDelegate.isReady != isReady ||
      oldDelegate.scannerProgress != scannerProgress ||
      oldDelegate.stabilityProgress != stabilityProgress;
}
