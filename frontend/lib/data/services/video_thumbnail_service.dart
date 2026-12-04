import 'package:flutter/services.dart';

/// Port for extracting JPEG thumbnail bytes from a local video file.
abstract class VideoThumbnailPort {
  /// Extracts a scaled JPEG thumbnail from [videoPath], or `null` on failure.
  Future<Uint8List?> extractThumbnail(
    String videoPath, {
    int maxSize = 480,
    int quality = 75,
  });
}

/// [VideoThumbnailPort] backed by the `com.vn.hifi/media` platform channel.
class MethodChannelVideoThumbnailService implements VideoThumbnailPort {
  static const MethodChannel _defaultChannel =
      MethodChannel('com.vn.hifi/media');

  final MethodChannel _channel;

  const MethodChannelVideoThumbnailService([MethodChannel? channel])
      : _channel = channel ?? _defaultChannel;

  @override
  Future<Uint8List?> extractThumbnail(
    String videoPath, {
    int maxSize = 480,
    int quality = 75,
  }) async {
    if (videoPath.isEmpty) return null;
    try {
      final bytes = await _channel.invokeMethod<Uint8List>(
        'extractVideoThumbnail',
        <String, dynamic>{
          'path': videoPath,
          'maxSize': maxSize,
          'quality': quality,
        },
      );
      if (bytes == null || bytes.isEmpty) return null;
      return bytes;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
