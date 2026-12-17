import 'dart:ui';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

enum CaptureAngle {
  front,
  left,
  right,
  up,
  down;

  String get label => switch (this) {
        CaptureAngle.front => 'Wajah Depan',
        CaptureAngle.left => 'Tengok Kiri',
        CaptureAngle.right => 'Tengok Kanan',
        CaptureAngle.up => 'Angkat Dagu (Atas)',
        CaptureAngle.down => 'Tunduk Dagu (Bawah)',
      };

  String get instruction => switch (this) {
        CaptureAngle.front => 'Posisikan wajah lurus di dalam oval',
        CaptureAngle.left => 'Tengok perlahan ke arah kiri',
        CaptureAngle.right => 'Tengok perlahan ke arah kanan',
        CaptureAngle.up => 'Angkat dagu sedikit ke atas',
        CaptureAngle.down => 'Tundukkan dagu sedikit ke bawah',
      };
}

class FacePoseResult {
  const FacePoseResult({
    required this.isFaceDetected,
    required this.isCentered,
    required this.isAngleMatched,
    required this.feedback,
    required this.yaw,
    required this.pitch,
    required this.roll,
  });

  final bool isFaceDetected;
  final bool isCentered;
  final bool isAngleMatched;
  final String feedback;
  final double yaw;
  final double pitch;
  final double roll;

  bool get isReadyToCapture => isFaceDetected && isCentered && isAngleMatched;
}

class FacePoseEvaluator {
  static InputImage? convertCameraImage({
    required CameraImage image,
    required CameraDescription camera,
  }) {
    final sensorOrientation = camera.sensorOrientation;
    final rotation = InputImageRotationValue.fromRawValue(sensorOrientation) ?? InputImageRotation.rotation0deg;

    final format = InputImageFormatValue.fromRawValue(image.format.raw) ?? InputImageFormat.nv21;

    final allBytes = WriteBuffer();
    for (final plane in image.planes) {
      allBytes.putUint8List(plane.bytes);
    }
    final bytes = allBytes.done().buffer.asUint8List();

    return InputImage.fromBytes(
      bytes: bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: image.planes.first.bytesPerRow,
      ),
    );
  }

  static FacePoseResult evaluate({
    required Face? face,
    required CaptureAngle expectedAngle,
    required Size imageSize,
  }) {
    if (face == null) {
      return const FacePoseResult(
        isFaceDetected: false,
        isCentered: false,
        isAngleMatched: false,
        feedback: 'Arahkan wajah ke dalam oval',
        yaw: 0,
        pitch: 0,
        roll: 0,
      );
    }

    final yaw = face.headEulerAngleY ?? 0.0;
    final pitch = face.headEulerAngleX ?? 0.0;
    final roll = face.headEulerAngleZ ?? 0.0;

    final box = face.boundingBox;
    final faceWidthRatio = box.width / imageSize.width;
    final faceHeightRatio = box.height / imageSize.height;

    // Face too small / far
    if (faceWidthRatio < 0.20 && faceHeightRatio < 0.20) {
      return FacePoseResult(
        isFaceDetected: true,
        isCentered: false,
        isAngleMatched: false,
        feedback: 'Dekatkan wajah ke kamera',
        yaw: yaw,
        pitch: pitch,
        roll: roll,
      );
    }

    // Face too close
    if (faceWidthRatio > 0.88 || faceHeightRatio > 0.88) {
      return FacePoseResult(
        isFaceDetected: true,
        isCentered: false,
        isAngleMatched: false,
        feedback: 'Mundurkan wajah sedikit',
        yaw: yaw,
        pitch: pitch,
        roll: roll,
      );
    }

    // Severe tilt
    if (roll.abs() > 20.0) {
      return FacePoseResult(
        isFaceDetected: true,
        isCentered: true,
        isAngleMatched: false,
        feedback: 'Tegakkan kepala (jangan miring)',
        yaw: yaw,
        pitch: pitch,
        roll: roll,
      );
    }

    bool angleMatched = false;
    String feedback = '';

    switch (expectedAngle) {
      case CaptureAngle.front:
        if (yaw.abs() <= 12.0 && pitch.abs() <= 12.0) {
          final leftEye = face.leftEyeOpenProbability ?? 1.0;
          final rightEye = face.rightEyeOpenProbability ?? 1.0;
          if (leftEye < 0.35 && rightEye < 0.35) {
            feedback = 'Buka kedua mata Anda';
          } else {
            angleMatched = true;
            feedback = 'Posisi pas! Tahan sebentar...';
          }
        } else if (yaw.abs() > 12.0) {
          feedback = 'Hadapkan wajah lurus ke depan';
        } else {
          feedback = pitch > 12.0 ? 'Turunkan sedikit dagu' : 'Angkat sedikit dagu';
        }
        break;

      case CaptureAngle.left:
        // When turning to left, yaw magnitude increases
        if (yaw.abs() >= 14.0 && pitch.abs() <= 18.0) {
          angleMatched = true;
          feedback = 'Posisi pas! Tahan sebentar...';
        } else {
          feedback = 'Tengok lebih ke kiri';
        }
        break;

      case CaptureAngle.right:
        // When turning to right, yaw magnitude increases
        if (yaw.abs() >= 14.0 && pitch.abs() <= 18.0) {
          angleMatched = true;
          feedback = 'Posisi pas! Tahan sebentar...';
        } else {
          feedback = 'Tengok lebih ke kanan';
        }
        break;

      case CaptureAngle.up:
        if (pitch >= 12.0 && yaw.abs() <= 18.0) {
          angleMatched = true;
          feedback = 'Posisi pas! Tahan sebentar...';
        } else {
          feedback = 'Angkat dagu sedikit ke atas';
        }
        break;

      case CaptureAngle.down:
        if (pitch <= -10.0 && yaw.abs() <= 18.0) {
          angleMatched = true;
          feedback = 'Posisi pas! Tahan sebentar...';
        } else {
          feedback = 'Tundukkan dagu sedikit ke bawah';
        }
        break;
    }

    return FacePoseResult(
      isFaceDetected: true,
      isCentered: true,
      isAngleMatched: angleMatched,
      feedback: feedback,
      yaw: yaw,
      pitch: pitch,
      roll: roll,
    );
  }
}
