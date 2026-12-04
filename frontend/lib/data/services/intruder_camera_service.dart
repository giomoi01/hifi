import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';

/// Abstraction for capturing a silent front-camera photo on failed unlock.
abstract interface class IntruderCameraPort {
  /// Captures a single photo from the front camera, or returns `null` on failure.
  Future<Uint8List?> captureFrontPhoto();
}

/// Default [IntruderCameraPort] implementation backed by `package:camera`.
class CameraIntruderPort implements IntruderCameraPort {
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

      final photo = await controller.takePicture();
      final bytes = await photo.readAsBytes();
      await _deleteTempFile(photo.path);
      return bytes.isEmpty ? null : bytes;
    } on Object {
      return null;
    } finally {
      await _disposeQuietly(controller);
    }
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
