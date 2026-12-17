import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';

/// Abstraction for capturing a silent front-camera photo on failed unlock.
abstract interface class IntruderCameraPort {
  /// Captures a single photo from the front camera, or returns `null` on failure.
  Future<Uint8List?> captureFrontPhoto();
}

/// Default [IntruderCameraPort] implementation backed by `package:camera`.
class CameraIntruderPort implements IntruderCameraPort {
  static const Duration _aeWarmUpDelay = Duration(milliseconds: 450);

  @override
  Future<Uint8List?> captureFrontPhoto() async {
    CameraController? controller;
    try {
      final frontCamera = await _findFrontCamera();
      if (frontCamera == null) return null;

      controller = CameraController(
        frontCamera,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller.initialize();
      await _configureAndWarmUp(controller);

      final photo = await controller.takePicture();
      final bytes = await photo.readAsBytes();
      await _deleteTempFile(photo.path);
      return bytes.isEmpty ? null : bytes;
    } on Object catch (e) {
      debugPrint('Intruder camera capture failed: $e');
      return null;
    } finally {
      await _disposeQuietly(controller);
    }
  }

  Future<void> _configureAndWarmUp(CameraController controller) async {
    try {
      await controller.setFlashMode(FlashMode.off);
    } on Object {
      // Ignore devices whose front camera does not expose flash controls.
    }
    try {
      await controller.setExposureMode(ExposureMode.auto);
    } on Object {
      // Ignore devices where exposure mode cannot be configured explicitly.
    }
    await Future<void>.delayed(_aeWarmUpDelay);
  }

  Future<CameraDescription?> _findFrontCamera() async {
    final cameras = await availableCameras();
    for (final camera in cameras) {
      if (camera.lensDirection == CameraLensDirection.front) {
        return camera;
      }
    }
    return null;
  }

  Future<void> _deleteTempFile(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } on Object {
      // Ignore temp cleanup errors so capture result is still returned.
    }
  }

  Future<void> _disposeQuietly(CameraController? controller) async {
    if (controller == null) return;
    try {
      await controller.dispose();
    } on Object {
      // Ignore disposal errors when camera initialization failed.
    }
  }
}
